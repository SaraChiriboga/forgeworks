require "../spec_helper"

describe "Configuración, Simulación y Publicación Inmutable (2 Rubros)" do
  it "calcula costos en Int64, plazos, diagnósticos BFS, simulación, barrido, publicación SHA-256 y clonación en Carpintería (Mesa de comedor) y Flores (Ramo)" do
    # 1. Crear usuario y Taller 1 (Carpintería)
    user = UserFactory.create &.email("carpintero_s4@forgeworks.test")
    workshop1 = SaveWorkshop.create!(
      name: "Taller Roble & Sierra",
      id_gov: "1710034065",
      location: "Quito",
      category: "Carpintería"
    )

    roble = SaveResource.create!(
      workshop_id: workshop1.id,
      name: "Madera de Roble",
      internal_name: "roble",
      resource_type: "consumible",
      unit: "m2",
      cost_cents: 4500_i64
    )
    SaveResourceLot.create!(
      resource_id: roble.id,
      lot_number: "L-ROBLE-01",
      quantity: 50.0,
      received_at: Time.utc
    )

    barniz = SaveResource.create!(
      workshop_id: workshop1.id,
      name: "Barniz Mate",
      internal_name: "barniz_mate",
      resource_type: "consumible",
      unit: "L",
      cost_cents: 2000_i64
    )
    SaveResourceLot.create!(
      resource_id: barniz.id,
      lot_number: "L-BARNIZ-01",
      quantity: 20.0,
      received_at: Time.utc
    )

    cap_carp = SaveResource.create!(
      workshop_id: workshop1.id,
      name: "Horas de Carpintería",
      internal_name: "horas_carpinteria",
      resource_type: "capacidad",
      unit: "h",
      cost_cents: 1800_i64,
      capacity_per_week: 40.0
    )

    mesa = SaveProduct.create!(
      workshop_id: workshop1.id,
      name: "Mesa de comedor a medida",
      code: "MESA-COM-01",
      category: "Muebles",
      base_price_cents: 15000_i64
    )
    v1 = ProductVersionQuery.new.product_id(mesa.id).first

    # Decisiones
    d_largo = SaveProductDecision.create!(
      product_version_id: v1.id, key: "largo_m", label: "Largo de la mesa",
      decision_type: "numero", unit: "m", required: true, sort_order: 0,
      validation_rules: JSON.parse(%({"min": 1.2, "max": 4.0}))
    )
    d_ancho = SaveProductDecision.create!(
      product_version_id: v1.id, key: "ancho_m", label: "Ancho de la mesa",
      decision_type: "numero", unit: "m", required: true, sort_order: 1,
      validation_rules: JSON.parse(%({"min": 0.8, "max": 1.5}))
    )
    d_acabado = SaveProductDecision.create!(
      product_version_id: v1.id, key: "acabado", label: "Tipo de acabado",
      decision_type: "opciones", required: true, sort_order: 2,
      options_json: JSON.parse(%([
        {"clave": "barniz", "etiqueta": "Barniz estándar", "etiquetas": ["clasico"]},
        {"clave": "manual", "etiqueta": "Acabado manual artesanal", "etiquetas": ["artesanal"]}
      ]))
    )

    # Variables derivadas (orden topológico)
    SaveProductVariable.create!(product_version_id: v1.id, key: "area_m2", expression: "d.largo_m * d.ancho_m", eval_order: 0)
    SaveProductVariable.create!(product_version_id: v1.id, key: "area_con_merma", expression: "v.area_m2 * 1.15", eval_order: 1)
    SaveProductVariable.create!(product_version_id: v1.id, key: "horas_taller", expression: "ceil(v.area_m2 * 3) + 2", eval_order: 2)

    # Consumos
    SaveProductResourceConsumption.create!(product_version_id: v1.id, resource_id: roble.id, expression: "v.area_con_merma")
    SaveProductResourceConsumption.create!(product_version_id: v1.id, resource_id: barniz.id, expression: "round(v.area_m2 * 0.35, 2)")
    SaveProductResourceConsumption.create!(product_version_id: v1.id, resource_id: cap_carp.id, expression: "v.horas_taller")

    # Validación debe fallar antes de configurar CostModel y Grafo
    pre_val = PublicationValidator.validate(v1.id)
    pre_val.valid.should be_false
    pre_val.errors.any? { |e| e.code == "MISSING_COST_MODEL" }.should be_true
    pre_val.errors.any? { |e| e.code == "MISSING_START" }.should be_true

    # Publicación rechazada si hay errores
    failed_pub = VersionPublisher.publish(v1.id)
    failed_pub.published.should be_false
    failed_pub.sha_hash.should be_nil

    # Configurar CostModel y Etapas de Producción
    SaveCostModel.create!(
      product_version_id: v1.id,
      components_json: JSON.parse(%({"fixed_cost_cents": 2500, "labor_rate_cents_per_hour": 1800, "indirect_cost_bp": 500})),
      margin_min_bp: 1500,
      margin_target_bp: 3000,
      craft_premium_cents: 3000_i64,
      range_band_bp: 1000,
      rounding_step_cents: 100_i64,
      breakdown_visibility: "detailed"
    )

    stage_carp = SaveProductionStage.create!(
      product_version_id: v1.id,
      capacity_resource_id: cap_carp.id,
      name: "Corte, ensamble y acabado",
      hours_expr: "v.horas_taller",
      wait_hours_expr: "24",
      sort_order: 0
    )

    # Regla: si acabado == "manual" => ajustar_precio +5000 cents y agregar_tiempo +2 dias
    rule_manual = SaveRule.create!(
      workshop_id: workshop1.id,
      product_version_id: v1.id,
      name: "Recargo acabado manual",
      priority: 1,
      is_active: true,
      condition_json: JSON.parse(%({"type": "comparison", "operator": "=", "left": {"type": "ref", "namespace": "d", "key": "acabado"}, "right": {"type": "literal", "value": "manual"}}))
    )
    SaveRuleAction.create!(rule_id: rule_manual.id, action_type: "ajustar_precio", params_json: JSON.parse(%({"mode": "fixed_cents", "amount": 5000, "label": "Acabado manual"})), sort_order: 0)
    SaveRuleAction.create!(rule_id: rule_manual.id, action_type: "agregar_tiempo", params_json: JSON.parse(%({"unit": "days", "amount": 2, "label": "Tiempo manual"})), sort_order: 1)

    # Grafo completo: Inicio -> Paso Medidas -> Bifurcacion -> Cotizacion -> Produccion -> Fin
    n_inicio = SaveGraphNode.create!(product_version_id: v1.id, node_type: "inicio", title: "Inicio", pos_x: 50.0, pos_y: 100.0)
    n_paso = SaveGraphNode.create!(
      product_version_id: v1.id, node_type: "paso", title: "Medidas y Acabado",
      decision_ids_json: JSON.parse([d_largo.id, d_ancho.id, d_acabado.id].to_json),
      pos_x: 250.0, pos_y: 100.0
    )
    n_cot = SaveGraphNode.create!(product_version_id: v1.id, node_type: "cotizacion", title: "Cotización", pos_x: 450.0, pos_y: 100.0)
    n_prod = SaveGraphNode.create!(product_version_id: v1.id, node_type: "produccion", title: "Producción", stage_id: stage_carp.id, pos_x: 650.0, pos_y: 100.0)
    n_fin = SaveGraphNode.create!(product_version_id: v1.id, node_type: "fin", title: "Entrega", pos_x: 850.0, pos_y: 100.0)

    SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n_inicio.id, target_node_id: n_paso.id, is_default: true)
    SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n_paso.id, target_node_id: n_cot.id, is_default: true)
    SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n_cot.id, target_node_id: n_prod.id, is_default: true)
    SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n_prod.id, target_node_id: n_fin.id, is_default: true)

    # Simulación con Mesa 2m x 1m acabado manual
    sim = SimulatorService.run(v1.id, {
      "largo_m" => JSON::Any.new(2.0),
      "ancho_m" => JSON::Any.new(1.0),
      "acabado" => JSON::Any.new("manual"),
    })
    sim.errors.should be_empty
    sim.evaluated_variables["area_m2"].should eq(2.0)
    sim.evaluated_variables["area_con_merma"].should eq(2.3)
    sim.evaluated_variables["horas_taller"].should eq(8.0)
    sim.visited_path.size.should eq(5)
    sim.cost.adjustments_cents.should eq(5000_i64)
    sim.cost.objetivo_cents.should be > sim.cost.piso_cents
    sim.lead_time.rule_extra_days.should eq(2.0)
    sim.lead_time.estimated_days.should eq(4) # 8h/8h (1d) + 24h espera (1d) + 2d regla = 4d

    # Barrido automático de combinaciones
    sweep = CombinationSweepService.run(v1.id)
    sweep.total_combinations.should eq(2)
    sweep.reached_end_count.should eq(2)
    sweep.error_cases_count.should eq(0)

    # Publicación exitosa con SHA-256
    pub = VersionPublisher.publish(v1.id)
    pub.published.should be_true
    pub.sha_hash.not_nil!.size.should eq(64)

    # Inmutabilidad: intentar editar CostModel en v1 publicada debe fallar
    cm = CostModelQuery.new.product_version_id(v1.id).first
    SaveCostModel.update(cm, margin_target_bp: 4000) do |op, _|
      op.saved?.should be_false
    end

    # Clonación v1 -> v2 draft
    v2 = VersionPublisher.clone_to_draft(mesa.id, v1.id)
    v2.version_number.should eq(2)
    v2.draft?.should be_true
    GraphNodeQuery.new.product_version_id(v2.id).select_count.should eq(5)
    GraphEdgeQuery.new.product_version_id(v2.id).select_count.should eq(4)

    # 2. Rubro 2: Arreglos Florales — Ramo con override de stock en caliente que cambia la ruta
    workshop2 = SaveWorkshop.create!(
      name: "Florería Botánica",
      id_gov: "1710034065001",
      location: "Quito",
      category: "Arreglos Florales"
    )
    rosas = SaveResource.create!(
      workshop_id: workshop2.id,
      name: "Rosas Rojas",
      internal_name: "rosas_rojas",
      resource_type: "perecedero",
      unit: "tallo",
      cost_cents: 150_i64
    )
    SaveResourceLot.create!(resource_id: rosas.id, lot_number: "L-ROSAS", quantity: 50.0, received_at: Time.utc, expires_at: Time.utc + 10.days)

    ramo = SaveProduct.create!(
      workshop_id: workshop2.id,
      name: "Ramo Personalizado",
      code: "RAMO-01",
      category: "Flores",
      base_price_cents: 2500_i64
    )
    rv1 = ProductVersionQuery.new.product_id(ramo.id).first
    SaveCostModel.create!(product_version_id: rv1.id)

    fn_ini = SaveGraphNode.create!(product_version_id: rv1.id, node_type: "inicio", title: "Inicio")
    fn_bif = SaveGraphNode.create!(product_version_id: rv1.id, node_type: "bifurcacion", title: "¿Hay stock de rosas?")
    fn_normal = SaveGraphNode.create!(product_version_id: rv1.id, node_type: "fin", title: "Armado con Rosas")
    fn_sust = SaveGraphNode.create!(product_version_id: rv1.id, node_type: "fin", title: "Armado con Sustituto")

    SaveGraphEdge.create!(product_version_id: rv1.id, source_node_id: fn_ini.id, target_node_id: fn_bif.id, is_default: true)
    SaveGraphEdge.create!(
      product_version_id: rv1.id,
      source_node_id: fn_bif.id,
      target_node_id: fn_normal.id,
      label: "Con stock",
      priority: 1,
      condition_json: JSON.parse(%({"type": "comparison", "operator": ">=", "left": {"type": "ref", "namespace": "r", "key": "rosas_rojas"}, "right": {"type": "literal", "value": 12}}))
    )
    SaveGraphEdge.create!(
      product_version_id: rv1.id,
      source_node_id: fn_bif.id,
      target_node_id: fn_sust.id,
      label: "Sin stock",
      is_default: true
    )

    sim_con_stock = SimulatorService.run(rv1.id, {} of String => JSON::Any)
    sim_con_stock.visited_path.last.title.should eq("Armado con Rosas")

    # Override en caliente: simular 0 rosas disponibles sin tocar BD
    sim_sin_stock = SimulatorService.run(rv1.id, {} of String => JSON::Any, {"rosas_rojas" => 0.0})
    sim_sin_stock.visited_path.last.title.should eq("Armado con Sustituto")

    pub_ramo = VersionPublisher.publish(rv1.id)
    pub_ramo.published.should be_true
  end
end
