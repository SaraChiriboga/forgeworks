require "../../spec_helper"

describe "Api::Flows y Catálogo de Taller" do
  it "expone solo productos publicados en el catálogo, ancla la instancia al snapshot v1 aunque se publique v2, crea evento append-only iniciado y aísla clientes" do
    workshop = SaveWorkshop.create!(
      name: "Taller Roble Norte",
      id_gov: "1710034065",
      category: "Carpintería",
      location: "Quito"
    )
    client_a = UserFactory.create &.email("cliente_a_flows@test.com").role(User::Role::Client)
    client_b = UserFactory.create &.email("cliente_b_flows@test.com").role(User::Role::Client)

    madera = SaveResource.create!(
      workshop_id: workshop.id,
      name: "Madera Roble",
      internal_name: "roble",
      resource_type: "consumible",
      unit: "m2",
      cost_cents: 4000_i64
    )
    SaveResourceLot.create!(resource_id: madera.id, lot_number: "L1", quantity: 50.0, received_at: Time.utc)

    cap = SaveResource.create!(
      workshop_id: workshop.id,
      name: "Horas Carpintería",
      internal_name: "carpinteria",
      resource_type: "capacidad",
      unit: "h",
      cost_cents: 1500_i64,
      capacity_per_week: 40.0
    )

    # Producto en borrador (NO debe aparecer en el catálogo)
    SaveProduct.create!(
      workshop_id: workshop.id,
      name: "Silla Borrador",
      code: "SILLA-DRAFT",
      category: "Muebles",
      base_price_cents: 8000_i64
    )

    # Producto que se publicará
    mesa = SaveProduct.create!(
      workshop_id: workshop.id,
      name: "Mesa Comedor Clásica",
      code: "MESA-CL",
      category: "Muebles",
      description: "Mesa a medida de madera sólida",
      base_price_cents: 12000_i64
    )
    v1 = ProductVersionQuery.new.product_id(mesa.id).first

    d_largo = SaveProductDecision.create!(
      product_version_id: v1.id, key: "largo", label: "Largo",
      decision_type: "numero", unit: "m", required: true, sort_order: 0,
      validation_rules: JSON.parse(%({"min": 1.2, "max": 3.5}))
    )
    d_acabado = SaveProductDecision.create!(
      product_version_id: v1.id, key: "acabado", label: "Acabado",
      decision_type: "opciones", required: true, sort_order: 1,
      options_json: JSON.parse(%([
        {"clave": "mate", "etiqueta": "Barniz mate", "etiquetas": ["estandar"]},
        {"clave": "artesanal", "etiqueta": "Tallado artesanal", "etiquetas": ["premium"]}
      ]))
    )

    SaveProductVariable.create!(product_version_id: v1.id, key: "horas", expression: "d.largo * 4", eval_order: 0)
    SaveProductResourceConsumption.create!(product_version_id: v1.id, resource_id: madera.id, expression: "d.largo * 1.2")

    SaveCostModel.create!(
      product_version_id: v1.id,
      components_json: JSON.parse(%({"fixed_cost_cents": 2000, "labor_rate_cents_per_hour": 1500, "indirect_cost_bp": 500})),
      margin_min_bp: 1500,
      margin_target_bp: 3000,
      craft_premium_cents: 2500_i64,
      range_band_bp: 1000,
      rounding_step_cents: 100_i64,
      breakdown_visibility: "detailed"
    )
    SaveProductionStage.create!(
      product_version_id: v1.id,
      capacity_resource_id: cap.id,
      name: "Armado",
      hours_expr: "v.horas",
      wait_hours_expr: "12",
      sort_order: 0
    )

    n_inicio = SaveGraphNode.create!(product_version_id: v1.id, node_type: "inicio", title: "Inicio")
    n_paso1 = SaveGraphNode.create!(
      product_version_id: v1.id, node_type: "paso", title: "Medidas y acabado",
      decision_ids_json: JSON.parse("[#{d_largo.id}, #{d_acabado.id}]")
    )
    n_cot = SaveGraphNode.create!(product_version_id: v1.id, node_type: "cotizacion", title: "Cotización")
    n_fin = SaveGraphNode.create!(product_version_id: v1.id, node_type: "fin", title: "Fin")

    SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n_inicio.id, target_node_id: n_paso1.id, priority: 0, is_default: true)
    SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n_paso1.id, target_node_id: n_cot.id, priority: 0, is_default: true)
    SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n_cot.id, target_node_id: n_fin.id, priority: 0, is_default: true)

    VersionPublisher.publish(v1.id).published.should be_true

    # 1. Catálogo del taller solo expone el producto publicado
    cat_res = ApiClient.auth(client_a).exec(Api::Workshops::Catalog.with(workshop.id))
    cat_res.status_code.should eq(200)
    cat_json = JSON.parse(cat_res.body)
    cat_json["products"].as_a.size.should eq(1)
    cat_json["products"][0]["name"].as_s.should eq("Mesa Comedor Clásica")
    cat_json["products"][0]["from_price_cents"].as_i64.should be > 0_i64
    cat_json["products"][0]["estimated_days"].as_i.should be >= 1

    # 2. Cliente A inicia encargo (anclado a v1)
    start_res = ApiClient.auth(client_a).exec(Api::Flows::Create, product_id: mesa.id)
    start_res.status_code.should eq(201)
    step_json = JSON.parse(start_res.body)
    instance_id = step_json["instance_id"].as_i64
    step_json["version_number"].as_i.should eq(1)
    step_json["current_node"]["title"].as_s.should eq("Medidas y acabado")
    step_json["decisions"].as_a.size.should eq(2)
    step_json["events_count"].as_i64.should eq(1_i64)

    # Verificar evento append-only 'iniciado' y bloqueo de modificación
    ev = InstanceEventQuery.new.instance_id(instance_id).first
    ev.event_type.should eq("iniciado")
    CreateInstanceEvent.update(ev, event_type: "avanzado") do |op, _|
      op.valid?.should be_false
    end

    # 3. El taller clona v1 -> v2, agrega nueva decisión y publica v2
    v2 = VersionPublisher.clone_to_draft(mesa.id, v1.id)
    d_extra = SaveProductDecision.create!(
      product_version_id: v2.id, key: "grabado", label: "Grabado especial",
      decision_type: "texto", required: false, sort_order: 2
    )
    v2_paso = GraphNodeQuery.new.product_version_id(v2.id).node_type("paso").first
    new_ids = (v2_paso.decision_ids + [d_extra.id]).map { |id| JSON::Any.new(id) }
    SaveGraphNode.update!(v2_paso, decision_ids_json: JSON::Any.new(new_ids))
    VersionPublisher.publish(v2.id).published.should be_true

    # La instancia de Cliente A sigue congelada en v1 (2 decisiones, NO 3)
    show_a = ApiClient.auth(client_a).exec(Api::Flows::Show.with(instance_id))
    show_a.status_code.should eq(200)
    show_json = JSON.parse(show_a.body)
    show_json["version_number"].as_i.should eq(1)
    show_json["decisions"].as_a.size.should eq(2)

    # 4. Aislamiento entre clientes: Cliente B recibe 403 al consultar o avanzar la instancia de Cliente A
    show_b = ApiClient.auth(client_b).exec(Api::Flows::Show.with(instance_id))
    show_b.status_code.should eq(403)

    adv_b = ApiClient.auth(client_b).exec(
      Api::Flows::Advance.with(instance_id),
      answers: {largo: 2.0, acabado: "mate"}
    )
    adv_b.status_code.should eq(403)

    # 5. GET /api/flows muestra la instancia solo al Cliente A
    list_a = ApiClient.auth(client_a).exec(Api::Flows::Index)
    JSON.parse(list_a.body)["flows"].as_a.size.should eq(1)
    list_b = ApiClient.auth(client_b).exec(Api::Flows::Index)
    JSON.parse(list_b.body)["flows"].as_a.size.should eq(0)
  end
end
