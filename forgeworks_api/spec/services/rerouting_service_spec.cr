require "../spec_helper"

describe ReroutingService do
  it "reroutes only dependent instances when stock changes or expires and notifies via SSE (Criterion #4)" do
    workshop = Workshop::SaveOperation.create!(
      name: "Taller Reroute #{Random.rand(10000)}",
      id_gov: "GOV-RR-#{Random.rand(100000)}",
      location: "Quito",
      category: "flores"
    )
    client_dep = User::SaveOperation.create!(name: "Cliente", last_name: "Dep", phone: "0990000003", email: "dep_#{Random.rand(100000)}@test.com", encrypted_password: "hash", role: User::Role::Client)
    client_ind = User::SaveOperation.create!(name: "Cliente", last_name: "Ind", phone: "0990000004", email: "ind_#{Random.rand(100000)}@test.com", encrypted_password: "hash", role: User::Role::Client)

    res_a = SaveResource.create!(
      workshop_id: workshop.id, name: "Tulipanes", internal_name: "tulipanes",
      resource_type: "perecedero", unit: "tallo", cost_cents: 200_i64, is_active: true
    )
    SaveResourceLot.create!(
      resource_id: res_a.id, lot_number: "T-1", quantity: 20.0,
      received_at: Time.utc - 2.days, expires_at: Time.utc + 2.hours, status: "active"
    )

    res_b = SaveResource.create!(
      workshop_id: workshop.id, name: "Cinta Satinada", internal_name: "cinta",
      resource_type: "consumible", unit: "metro", cost_cents: 100_i64, is_active: true
    )
    SaveResourceLot.create!(
      resource_id: res_b.id, lot_number: "C-1", quantity: 50.0,
      received_at: Time.utc - 1.day, status: "active"
    )

    # Producto A depende de tulipanes
    prod_a = SaveProduct.create!(workshop_id: workshop.id, name: "Ramo Tulipanes", code: "RT-#{Random.rand(10000)}", category: "flores", base_price_cents: 3000_i64, is_active: true)
    ver_a = ProductVersionQuery.new.product_id(prod_a.id).first
    dec_a = SaveProductDecision.create!(
      product_version_id: ver_a.id, key: "tamano", label: "Tamaño", decision_type: "opciones",
      options_json: JSON.parse([{"clave" => "grande", "etiqueta" => "Grande"}, {"clave" => "chico", "etiqueta" => "Chico"}].to_json),
      required: true, sort_order: 1
    )
    SaveProductResourceConsumption.create!(product_version_id: ver_a.id, resource_id: res_a.id, expression: "10")
    rule_a = SaveRule.create!(
      workshop_id: workshop.id,
      product_version_id: ver_a.id, name: "Bloquear grande sin tulipanes",
      condition_json: JSON.parse({
        "type"     => "comparison",
        "left"     => {"type" => "ref", "namespace" => "r", "key" => "tulipanes", "property" => "disponible"},
        "operator" => "<",
        "right"    => {"type" => "literal", "value" => 10},
      }.to_json),
      priority: 1, is_active: true
    )
    SaveRuleAction.create!(
      rule_id: rule_a.id, action_type: "bloquear_opcion",
      params_json: JSON.parse({"decision_key" => "tamano", "option_key" => "grande", "reason" => "Sin tulipanes suficientes"}.to_json),
      sort_order: 1
    )
    SaveCostModel.create!(
      product_version_id: ver_a.id,
      components_json: JSON.parse(%({"fixed_cost_cents": 500, "labor_rate_cents_per_hour": 1000, "indirect_cost_bp": 0})),
      margin_min_bp: 1000, margin_target_bp: 2000, craft_premium_cents: 0_i64,
      range_band_bp: 500, rounding_step_cents: 100_i64, breakdown_visibility: "summary"
    )
    na0 = SaveGraphNode.create!(product_version_id: ver_a.id, node_type: "inicio", title: "Inicio")
    na1 = SaveGraphNode.create!(product_version_id: ver_a.id, node_type: "paso", title: "Elegir tamaño", decision_ids_json: JSON.parse("[#{dec_a.id}]"))
    na2 = SaveGraphNode.create!(product_version_id: ver_a.id, node_type: "cotizacion", title: "Cotización")
    na3 = SaveGraphNode.create!(product_version_id: ver_a.id, node_type: "fin", title: "Fin")
    SaveGraphEdge.create!(product_version_id: ver_a.id, source_node_id: na0.id, target_node_id: na1.id, priority: 1)
    SaveGraphEdge.create!(product_version_id: ver_a.id, source_node_id: na1.id, target_node_id: na2.id, priority: 1)
    SaveGraphEdge.create!(product_version_id: ver_a.id, source_node_id: na2.id, target_node_id: na3.id, priority: 1)
    VersionPublisher.publish(ver_a.id).published.should be_true

    # Producto B depende solo de cinta (NO depende de tulipanes)
    prod_b = SaveProduct.create!(workshop_id: workshop.id, name: "Moño Decorativo", code: "MD-#{Random.rand(10000)}", category: "accesorios", base_price_cents: 1000_i64, is_active: true)
    ver_b = ProductVersionQuery.new.product_id(prod_b.id).first
    dec_b = SaveProductDecision.create!(product_version_id: ver_b.id, key: "metros", label: "Metros", decision_type: "numero", unit: "m", required: true, sort_order: 1)
    SaveProductResourceConsumption.create!(product_version_id: ver_b.id, resource_id: res_b.id, expression: "d.metros")
    SaveCostModel.create!(
      product_version_id: ver_b.id,
      components_json: JSON.parse(%({"fixed_cost_cents": 200, "labor_rate_cents_per_hour": 1000, "indirect_cost_bp": 0})),
      margin_min_bp: 1000, margin_target_bp: 2000, craft_premium_cents: 0_i64,
      range_band_bp: 500, rounding_step_cents: 100_i64, breakdown_visibility: "summary"
    )
    nb0 = SaveGraphNode.create!(product_version_id: ver_b.id, node_type: "inicio", title: "Inicio")
    nb1 = SaveGraphNode.create!(product_version_id: ver_b.id, node_type: "paso", title: "Metros", decision_ids_json: JSON.parse("[#{dec_b.id}]"))
    nb2 = SaveGraphNode.create!(product_version_id: ver_b.id, node_type: "fin", title: "Fin")
    SaveGraphEdge.create!(product_version_id: ver_b.id, source_node_id: nb0.id, target_node_id: nb1.id, priority: 1)
    SaveGraphEdge.create!(product_version_id: ver_b.id, source_node_id: nb1.id, target_node_id: nb2.id, priority: 1)
    VersionPublisher.publish(ver_b.id).published.should be_true

    step_a = FlowEngineService.start(prod_a.id, client_dep)
    FlowEngineService.advance(step_a.instance_id, {"tamano" => JSON::Any.new("grande")}, client_dep)
    step_b = FlowEngineService.start(prod_b.id, client_ind)

    ch_a = SseBroker.subscribe(step_a.instance_id)
    ch_b = SseBroker.subscribe(step_b.instance_id)

    begin
      expired_count = LotExpirationJob.run(Time.utc + 3.hours)
      expired_count.should eq(1)

      msg_a = ch_a.receive
      msg_a.event.should eq("reencaminado")

      InstanceEventQuery.new.instance_id(step_a.instance_id).event_type("reencaminado").select_count.should eq(1)
      InstanceEventQuery.new.instance_id(step_b.instance_id).event_type("reencaminado").select_count.should eq(0)
    ensure
      SseBroker.unsubscribe(step_a.instance_id, ch_a)
      SseBroker.unsubscribe(step_b.instance_id, ch_b)
    end
  end

  it "warns automatically on insufficient stock in simulator and flow, and returns to paso node on failed accept or adjust" do
    workshop = Workshop::SaveOperation.create!(
      name: "Taller Roble Stock #{Random.rand(10000)}",
      id_gov: "GOV-ST-#{Random.rand(100000)}",
      location: "Quito",
      category: "carpinteria"
    )
    client = User::SaveOperation.create!(
      name: "Cliente", last_name: "Roble", phone: "0990000019",
      email: "roble_#{Random.rand(100000)}@test.com", encrypted_password: "hash", role: User::Role::Client
    )

    roble = SaveResource.create!(
      workshop_id: workshop.id, name: "Madera de Roble", internal_name: "roble",
      resource_type: "consumible", unit: "m2", cost_cents: 4500_i64, is_active: true
    )
    SaveResourceLot.create!(
      resource_id: roble.id, lot_number: "L-R-LOW", quantity: 2.0,
      received_at: Time.utc - 1.day, status: "active"
    )

    prod = SaveProduct.create!(
      workshop_id: workshop.id, name: "Mesa Gigante", code: "MG-#{Random.rand(10000)}",
      category: "muebles", base_price_cents: 10000_i64, is_active: true
    )
    ver = ProductVersionQuery.new.product_id(prod.id).first
    dec_m2 = SaveProductDecision.create!(
      product_version_id: ver.id, key: "metros", label: "Metros cuadrados", decision_type: "numero",
      unit: "m2", required: true, sort_order: 1
    )
    SaveProductResourceConsumption.create!(product_version_id: ver.id, resource_id: roble.id, expression: "d.metros")
    SaveCostModel.create!(
      product_version_id: ver.id,
      components_json: JSON.parse(%({"fixed_cost_cents": 1000, "labor_rate_cents_per_hour": 1500, "indirect_cost_bp": 0})),
      margin_min_bp: 1000, margin_target_bp: 2000, craft_premium_cents: 0_i64,
      range_band_bp: 500, rounding_step_cents: 100_i64, breakdown_visibility: "detailed"
    )
    n0 = SaveGraphNode.create!(product_version_id: ver.id, node_type: "inicio", title: "Inicio")
    n1 = SaveGraphNode.create!(product_version_id: ver.id, node_type: "paso", title: "Medidas", decision_ids_json: JSON.parse("[#{dec_m2.id}]"))
    n2 = SaveGraphNode.create!(product_version_id: ver.id, node_type: "cotizacion", title: "Cotización")
    n3 = SaveGraphNode.create!(product_version_id: ver.id, node_type: "produccion", title: "Producción")
    n4 = SaveGraphNode.create!(product_version_id: ver.id, node_type: "fin", title: "Fin")
    SaveGraphEdge.create!(product_version_id: ver.id, source_node_id: n0.id, target_node_id: n1.id, is_default: true)
    SaveGraphEdge.create!(product_version_id: ver.id, source_node_id: n1.id, target_node_id: n2.id, is_default: true)
    SaveGraphEdge.create!(product_version_id: ver.id, source_node_id: n2.id, target_node_id: n3.id, is_default: true)
    SaveGraphEdge.create!(product_version_id: ver.id, source_node_id: n3.id, target_node_id: n4.id, is_default: true)
    VersionPublisher.publish(ver.id).published.should be_true

    # 1. Simulador avisa automáticamente cuando se piden 10 m2 con solo 2 m2 disponibles
    sim = SimulatorService.run(ver.id, {"metros" => JSON::Any.new(10.0)})
    sim.warnings.any? { |w| w.includes?("Stock insuficiente de Madera de Roble") && w.includes?("10.0") && w.includes?("2.0") }.should be_true

    # 2. Flujo cliente avisa al avanzar hacia cotización
    started = FlowEngineService.start(prod.id, client)
    quoted = FlowEngineService.advance(started.instance_id, {"metros" => JSON::Any.new(10.0)}, client)
    quoted.status.should eq("cotizado")
    quoted.warnings.any? { |w| w.includes?("Stock insuficiente de Madera de Roble") }.should be_true

    # 3. Intentar aceptar bloquea la reserva y regresa al nodo 'paso' (no se queda en cotización)
    after_accept = FlowEngineService.respond_quote(started.instance_id, client, "accept")
    after_accept.status.should eq("en_curso")
    after_accept.current_node.not_nil!.node_type.should eq("paso")
    after_accept.current_node.not_nil!.id.should eq(n1.id)
    ReservationQuery.new.instance_id(started.instance_id).select_count.should eq(0)

    # 4. Ajustar con stock válido (1.5 m2) y pedir ajuste también vuelve al nodo 'paso'
    quoted_ok = FlowEngineService.advance(started.instance_id, {"metros" => JSON::Any.new(1.5)}, client)
    quoted_ok.status.should eq("cotizado")
    quoted_ok.warnings.any? { |w| w.includes?("Stock insuficiente") }.should be_false

    adjusted = FlowEngineService.respond_quote(started.instance_id, client, "adjust")
    adjusted.status.should eq("en_curso")
    adjusted.current_node.not_nil!.node_type.should eq("paso")
    adjusted.current_node.not_nil!.id.should eq(n1.id)
  end
end
