require "../spec_helper"

describe "Dos clientes diferenciados e invalidación no monótona (Criterios #3 y #5)" do
  it "diferencia caminos, bloqueos, precios, plazos y trazas entre 2 clientes y ejecuta invalidación Caso A y Caso B al editar pasos previos" do
    workshop = SaveWorkshop.create!(
      name: "Taller Maestro Ebanista",
      id_gov: "1710034065",
      category: "Carpintería",
      location: "Quito"
    )
    client_1 = UserFactory.create &.email("cli_criterio3_1@test.com").role(User::Role::Client)
    client_2 = UserFactory.create &.email("cli_criterio3_2@test.com").role(User::Role::Client)

    roble = SaveResource.create!(
      workshop_id: workshop.id, name: "Roble", internal_name: "roble",
      resource_type: "consumible", unit: "m2", cost_cents: 5000_i64
    )
    SaveResourceLot.create!(resource_id: roble.id, lot_number: "L1", quantity: 100.0, received_at: Time.utc)

    cap = SaveResource.create!(
      workshop_id: workshop.id, name: "Carpintería", internal_name: "carpinteria",
      resource_type: "capacidad", unit: "h", cost_cents: 2000_i64, capacity_per_week: 40.0
    )

    prod = SaveProduct.create!(
      workshop_id: workshop.id, name: "Mesa Personalizada Pro", code: "MESA-PRO",
      category: "Muebles", base_price_cents: 20000_i64
    )
    v1 = ProductVersionQuery.new.product_id(prod.id).first

    # Paso 1: línea (estandar | premium) y largo
    d_linea = SaveProductDecision.create!(
      product_version_id: v1.id, key: "linea", label: "Línea de diseño",
      decision_type: "opciones", required: true, sort_order: 0,
      options_json: JSON.parse(%([
        {"clave": "estandar", "etiqueta": "Estándar", "etiquetas": ["basica"]},
        {"clave": "premium", "etiqueta": "Premium artesanal", "etiquetas": ["lujo"]}
      ]))
    )
    d_largo = SaveProductDecision.create!(
      product_version_id: v1.id, key: "largo", label: "Largo",
      decision_type: "numero", unit: "m", required: true, sort_order: 1,
      validation_rules: JSON.parse(%({"min": 1.2, "max": 4.0}))
    )
    # Paso 2A (solo para premium): detalle de tallado
    d_tallado = SaveProductDecision.create!(
      product_version_id: v1.id, key: "tallado", label: "Estilo de tallado",
      decision_type: "opciones", required: true, sort_order: 2,
      options_json: JSON.parse(%([
        {"clave": "floral", "etiqueta": "Floral a mano", "etiquetas": ["artesanal"]},
        {"clave": "geometrico", "etiqueta": "Geométrico", "etiquetas": ["moderno"]}
      ]))
    )
    # Paso 3 (común): tipo de acabado
    d_acabado = SaveProductDecision.create!(
      product_version_id: v1.id, key: "acabado", label: "Acabado",
      decision_type: "opciones", required: true, sort_order: 3,
      options_json: JSON.parse(%([
        {"clave": "barniz", "etiqueta": "Barniz estándar", "etiquetas": ["rapido"]},
        {"clave": "laca_oro", "etiqueta": "Laca con pan de oro", "etiquetas": ["lujo"]}
      ]))
    )

    SaveProductVariable.create!(product_version_id: v1.id, key: "area", expression: "d.largo * 1.0", eval_order: 0)
    SaveProductVariable.create!(product_version_id: v1.id, key: "horas", expression: "ceil(v.area * 3) + 2", eval_order: 1)
    SaveProductResourceConsumption.create!(product_version_id: v1.id, resource_id: roble.id, expression: "v.area * 1.1")

    # Regla 1: Si linea = estandar -> bloquear acabado = laca_oro
    r_block = SaveRule.create!(
      workshop_id: workshop.id, product_version_id: v1.id, name: "Laca oro solo en Premium",
      priority: 1, is_active: true,
      condition_json: JSON.parse(%({"type": "comparison", "left": {"type": "ref", "namespace": "d", "key": "linea"}, "operator": "=", "right": {"type": "literal", "value": "estandar"}}))
    )
    SaveRuleAction.create!(
      rule_id: r_block.id, action_type: "bloquear_opcion",
      params_json: JSON.parse(%({"decision_key": "acabado", "option_key": "laca_oro", "reason": "La laca con pan de oro requiere línea Premium"})),
      sort_order: 0
    )

    # Regla 2: Si linea = premium -> +$80 y +3 días
    r_prem = SaveRule.create!(
      workshop_id: workshop.id, product_version_id: v1.id, name: "Recargo Premium",
      priority: 2, is_active: true,
      condition_json: JSON.parse(%({"type": "comparison", "left": {"type": "ref", "namespace": "d", "key": "linea"}, "operator": "=", "right": {"type": "literal", "value": "premium"}}))
    )
    SaveRuleAction.create!(
      rule_id: r_prem.id, action_type: "ajustar_precio",
      params_json: JSON.parse(%({"mode": "fixed_cents", "amount": 8000, "label": "Línea Premium"})),
      sort_order: 0
    )
    SaveRuleAction.create!(
      rule_id: r_prem.id, action_type: "agregar_tiempo",
      params_json: JSON.parse(%({"unit": "days", "amount": 3, "label": "Tallado Premium"})),
      sort_order: 1
    )

    SaveCostModel.create!(
      product_version_id: v1.id,
      components_json: JSON.parse(%({"fixed_cost_cents": 2500, "labor_rate_cents_per_hour": 2000, "indirect_cost_bp": 500})),
      margin_min_bp: 1500, margin_target_bp: 3000, craft_premium_cents: 2000_i64,
      range_band_bp: 1000, rounding_step_cents: 100_i64, breakdown_visibility: "detailed"
    )
    SaveProductionStage.create!(
      product_version_id: v1.id, capacity_resource_id: cap.id, name: "Fabricación",
      hours_expr: "v.horas", wait_hours_expr: "0", sort_order: 0
    )

    # Grafo: inicio -> paso1 -> bif_linea -> (premium -> paso_tallado -> paso_acabado) / (estandar -> paso_acabado) -> cotizacion -> fin
    n_inicio = SaveGraphNode.create!(product_version_id: v1.id, node_type: "inicio", title: "Inicio")
    n_p1 = SaveGraphNode.create!(product_version_id: v1.id, node_type: "paso", title: "Línea y largo", decision_ids_json: JSON.parse("[#{d_linea.id}, #{d_largo.id}]"))
    n_bif = SaveGraphNode.create!(product_version_id: v1.id, node_type: "bifurcacion", title: "Rama por línea")
    n_tallado = SaveGraphNode.create!(product_version_id: v1.id, node_type: "paso", title: "Tallado artesanal", decision_ids_json: JSON.parse("[#{d_tallado.id}]"))
    n_acabado = SaveGraphNode.create!(product_version_id: v1.id, node_type: "paso", title: "Acabado final", decision_ids_json: JSON.parse("[#{d_acabado.id}]"))
    n_cot = SaveGraphNode.create!(product_version_id: v1.id, node_type: "cotizacion", title: "Cotización")
    n_fin = SaveGraphNode.create!(product_version_id: v1.id, node_type: "fin", title: "Fin")

    SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n_inicio.id, target_node_id: n_p1.id, is_default: true)
    SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n_p1.id, target_node_id: n_bif.id, is_default: true)
    SaveGraphEdge.create!(
      product_version_id: v1.id, source_node_id: n_bif.id, target_node_id: n_tallado.id,
      label: "Premium", priority: 1, is_default: false,
      condition_json: JSON.parse(%({"type": "comparison", "left": {"type": "ref", "namespace": "d", "key": "linea"}, "operator": "=", "right": {"type": "literal", "value": "premium"}}))
    )
    SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n_bif.id, target_node_id: n_acabado.id, label: "Estándar", priority: 2, is_default: true)
    SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n_tallado.id, target_node_id: n_acabado.id, is_default: true)
    SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n_acabado.id, target_node_id: n_cot.id, is_default: true)
    SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n_cot.id, target_node_id: n_fin.id, is_default: true)

    VersionPublisher.publish(v1.id).published.should be_true

    # === CRITERIO DE DEMOSTRACIÓN #3: Dos clientes recorren el mismo producto ===
    c1_s0 = FlowEngineService.start(prod.id, client_1)
    c2_s0 = FlowEngineService.start(prod.id, client_2)

    # Cliente 1 elige Estándar (1.5m) -> va directo a 'Acabado final' con 'laca_oro' bloqueada
    c1_s1 = FlowEngineService.advance(
      c1_s0.instance_id,
      {"linea" => JSON::Any.new("estandar"), "largo" => JSON::Any.new(1.5)},
      client_1
    )
    c1_s1.current_node.not_nil!.title.should eq("Acabado final")
    c1_laca = c1_s1.decisions.first.options.find! { |o| o.clave == "laca_oro" }
    c1_laca.blocked.should be_true

    # Cliente 2 elige Premium (2.5m) -> va a 'Tallado artesanal'
    c2_s1 = FlowEngineService.advance(
      c2_s0.instance_id,
      {"linea" => JSON::Any.new("premium"), "largo" => JSON::Any.new(2.5)},
      client_2
    )
    c2_s1.current_node.not_nil!.title.should eq("Tallado artesanal")
    c2_s1.estimate.objetivo_cents.should be > c1_s1.estimate.objetivo_cents
    c2_s1.estimate.estimated_days.should be > c1_s1.estimate.estimated_days

    # Cliente 2 completa Tallado artesanal -> llega a Acabado final (donde 'laca_oro' SÍ está disponible)
    c2_s2 = FlowEngineService.advance(
      c2_s0.instance_id,
      {"tallado" => JSON::Any.new("floral")},
      client_2
    )
    c2_s2.current_node.not_nil!.title.should eq("Acabado final")
    c2_laca = c2_s2.decisions.first.options.find! { |o| o.clave == "laca_oro" }
    c2_laca.blocked.should be_false

    # Cliente 2 elige 'laca_oro' y llega a 'Cotización'
    c2_s3 = FlowEngineService.advance(
      c2_s0.instance_id,
      {"acabado" => JSON::Any.new("laca_oro")},
      client_2
    )
    c2_s3.current_node.not_nil!.title.should eq("Cotización")
    c2_s3.status.should eq("cotizado")

    # === CRITERIO DE DEMOSTRACIÓN #5: Cliente 2 vuelve al Paso 1 y cambia 'premium' -> 'estandar' ===
    # Debe provocar simultáneamente:
    # - Caso A: 'Tallado artesanal' deja de ser alcanzable -> se descarta y se borra 'tallado' del contexto
    # - Caso B: 'Acabado final' sigue alcanzable pero 'laca_oro' quedó bloqueada -> se invalida y el motor
    #           posiciona current_node en 'Acabado final' para que el cliente corrija!
    c2_edited = FlowEngineService.advance(
      c2_s0.instance_id,
      {"linea" => JSON::Any.new("estandar"), "largo" => JSON::Any.new(2.5)},
      client_2,
      step_node_id: n_p1.id
    )

    c2_edited.answers.has_key?("tallado").should be_false
    c2_edited.discarded_steps.any? { |d| d.title == "Tallado artesanal" }.should be_true
    c2_edited.invalidated_steps.any? { |i| i.title == "Acabado final" && i.decision_key == "acabado" }.should be_true
    c2_edited.current_node.not_nil!.title.should eq("Acabado final")
    c2_edited.status.should eq("en_curso")

    # Verificar eventos append-only 'paso_invalidado' registrados
    c2_events = InstanceEventQuery.new.instance_id(c2_s0.instance_id).created_at.asc_order.results
    inv_events = c2_events.select { |e| e.event_type == "paso_invalidado" }
    inv_events.size.should eq(2) # 1 por invalidated (Acabado final) + 1 por discarded (Tallado artesanal)

    # Cliente 2 corrige eligiendo 'barniz' y vuelve a llegar limpiamente a 'Cotización'
    c2_fixed = FlowEngineService.advance(
      c2_s0.instance_id,
      {"acabado" => JSON::Any.new("barniz")},
      client_2
    )
    c2_fixed.current_node.not_nil!.title.should eq("Cotización")
    c2_fixed.invalidated_steps.should be_empty
    c2_fixed.status.should eq("cotizado")
  end
end
