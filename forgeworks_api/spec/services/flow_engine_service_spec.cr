require "../spec_helper"

describe FlowEngineService do
  it "rechaza opciones bloqueadas con ValidationError (422), encadena múltiples bifurcaciones, sincroniza instance_resource_deps y guarda traza append-only" do
    workshop = SaveWorkshop.create!(
      name: "Taller Precisión",
      id_gov: "1710034065",
      category: "Carpintería",
      location: "Cuenca"
    )
    client = UserFactory.create &.email("cliente_engine@test.com").role(User::Role::Client)

    # Recurso sin stock para disparar bloqueo de opción
    nogal = SaveResource.create!(
      workshop_id: workshop.id,
      name: "Madera Nogal",
      internal_name: "nogal",
      resource_type: "consumible",
      unit: "m2",
      cost_cents: 6500_i64
    )
    roble = SaveResource.create!(
      workshop_id: workshop.id,
      name: "Madera Roble",
      internal_name: "roble",
      resource_type: "consumible",
      unit: "m2",
      cost_cents: 4500_i64
    )
    SaveResourceLot.create!(resource_id: roble.id, lot_number: "L-R1", quantity: 30.0, received_at: Time.utc)

    prod = SaveProduct.create!(
      workshop_id: workshop.id,
      name: "Escritorio Modular",
      code: "ESC-MOD",
      category: "Oficina",
      base_price_cents: 15000_i64
    )
    v1 = ProductVersionQuery.new.product_id(prod.id).first

    d_madera = SaveProductDecision.create!(
      product_version_id: v1.id, key: "madera", label: "Madera",
      decision_type: "opciones", required: true, sort_order: 0,
      options_json: JSON.parse(%([
        {"clave": "roble", "etiqueta": "Roble", "etiquetas": ["dura"]},
        {"clave": "nogal", "etiqueta": "Nogal", "etiquetas": ["exotica"]}
      ]))
    )
    d_largo = SaveProductDecision.create!(
      product_version_id: v1.id, key: "largo", label: "Largo",
      decision_type: "numero", unit: "m", required: true, sort_order: 1,
      validation_rules: JSON.parse(%({"min": 1.0, "max": 3.0}))
    )
    d_soporte = SaveProductDecision.create!(
      product_version_id: v1.id, key: "soporte_extra", label: "Soporte reforzado",
      decision_type: "opciones", required: true, sort_order: 2,
      options_json: JSON.parse(%([
        {"clave": "acero", "etiqueta": "Viga de acero", "etiquetas": ["reforzado"]},
        {"clave": "doble_pata", "etiqueta": "Doble pata", "etiquetas": ["clasico"]}
      ]))
    )

    SaveProductVariable.create!(product_version_id: v1.id, key: "area", expression: "d.largo * 0.8", eval_order: 0)
    SaveProductResourceConsumption.create!(product_version_id: v1.id, resource_id: roble.id, expression: "v.area")

    # Regla: si disponible(r.nogal) < 1 -> bloquear opción nogal
    rule_block = SaveRule.create!(
      workshop_id: workshop.id,
      product_version_id: v1.id,
      name: "Sin stock Nogal",
      priority: 1,
      is_active: true,
      condition_json: JSON.parse(%({
        "type": "comparison",
        "left": {"type": "ref", "namespace": "r", "key": "nogal", "property": "disponible"},
        "operator": "<",
        "right": {"type": "literal", "value": 1}
      }))
    )
    SaveRuleAction.create!(
      rule_id: rule_block.id,
      action_type: "bloquear_opcion",
      params_json: JSON.parse(%({"decision_key": "madera", "option_key": "nogal", "reason": "Se agotó el stock de Nogal"})),
      sort_order: 0
    )

    SaveCostModel.create!(
      product_version_id: v1.id,
      components_json: JSON.parse(%({"fixed_cost_cents": 2000, "labor_rate_cents_per_hour": 1500, "indirect_cost_bp": 500})),
      margin_min_bp: 1500, margin_target_bp: 3000, craft_premium_cents: 1000_i64,
      range_band_bp: 1000, rounding_step_cents: 100_i64, breakdown_visibility: "detailed"
    )
    SaveProductionStage.create!(product_version_id: v1.id, name: "Carpintería", hours_expr: "4", wait_hours_expr: "0", sort_order: 0)

    # Grafo con 2 bifurcaciones encadenadas:
    # inicio -> paso1 (madera, largo) -> bif1 (largo > 2.0) -> bif2 (madera = roble) -> paso_refuerzo -> cotizacion -> fin
    n_inicio = SaveGraphNode.create!(product_version_id: v1.id, node_type: "inicio", title: "Inicio")
    n_paso1 = SaveGraphNode.create!(product_version_id: v1.id, node_type: "paso", title: "Base y medidas", decision_ids_json: JSON.parse("[#{d_madera.id}, #{d_largo.id}]"))
    n_bif1 = SaveGraphNode.create!(product_version_id: v1.id, node_type: "bifurcacion", title: "¿Es largo?")
    n_bif2 = SaveGraphNode.create!(product_version_id: v1.id, node_type: "bifurcacion", title: "¿Es roble?")
    n_refuerzo = SaveGraphNode.create!(product_version_id: v1.id, node_type: "paso", title: "Refuerzo estructural", decision_ids_json: JSON.parse("[#{d_soporte.id}]"))
    n_cot = SaveGraphNode.create!(product_version_id: v1.id, node_type: "cotizacion", title: "Cotización")
    n_fin = SaveGraphNode.create!(product_version_id: v1.id, node_type: "fin", title: "Fin")

    SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n_inicio.id, target_node_id: n_paso1.id, is_default: true)
    SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n_paso1.id, target_node_id: n_bif1.id, is_default: true)
    SaveGraphEdge.create!(
      product_version_id: v1.id, source_node_id: n_bif1.id, target_node_id: n_bif2.id,
      label: "Largo > 2m", priority: 1, is_default: false,
      condition_json: JSON.parse(%({"type": "comparison", "left": {"type": "ref", "namespace": "d", "key": "largo"}, "operator": ">", "right": {"type": "literal", "value": 2}}))
    )
    SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n_bif1.id, target_node_id: n_cot.id, label: "Estándar", priority: 2, is_default: true)
    SaveGraphEdge.create!(
      product_version_id: v1.id, source_node_id: n_bif2.id, target_node_id: n_refuerzo.id,
      label: "Roble largo", priority: 1, is_default: false,
      condition_json: JSON.parse(%({"type": "comparison", "left": {"type": "ref", "namespace": "d", "key": "madera"}, "operator": "=", "right": {"type": "literal", "value": "roble"}}))
    )
    SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n_bif2.id, target_node_id: n_cot.id, label: "Otra madera", priority: 2, is_default: true)
    SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n_refuerzo.id, target_node_id: n_cot.id, is_default: true)
    SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n_cot.id, target_node_id: n_fin.id, is_default: true)

    VersionPublisher.publish(v1.id).published.should be_true

    # 1. Al iniciar, opción 'nogal' debe venir marcada como blocked: true con su motivo
    step0 = FlowEngineService.start(prod.id, client)
    madera_dec = step0.decisions.find! { |d| d.key == "madera" }
    nogal_opt = madera_dec.options.find! { |o| o.clave == "nogal" }
    nogal_opt.blocked.should be_true
    nogal_opt.block_reason.should eq("Se agotó el stock de Nogal")

    # 2. Intentar enviar la opción bloqueada vía HTTP debe devolver 422
    blocked_res = ApiClient.auth(client).exec(
      Api::Flows::Advance.with(step0.instance_id),
      answers: {madera: "nogal", largo: 2.5}
    )
    blocked_res.status_code.should eq(422)
    JSON.parse(blocked_res.body)["errors"][0]["code"].as_s.should eq("OPTION_BLOCKED")

    # 3. Enviar 'roble' + largo 2.5 debe encadenar bif1 -> bif2 -> llegar directamente a 'Refuerzo estructural'
    step1 = FlowEngineService.advance(
      instance_id: step0.instance_id,
      submitted_answers: {"madera" => JSON::Any.new("roble"), "largo" => JSON::Any.new(2.5)},
      actor: client
    )
    step1.current_node.not_nil!.title.should eq("Refuerzo estructural")

    # 4. Verificar instance_resource_deps sincronizado (roble por consumo + nogal por regla)
    deps = InstanceResourceDepQuery.new.instance_id(step0.instance_id).results.map(&.resource_id).sort
    deps.should eq([nogal.id, roble.id].sort)

    # 5. Verificar eventos append-only con traza completa de reglas y aristas
    events = InstanceEventQuery.new.instance_id(step0.instance_id).created_at.asc_order.results
    events.map(&.event_type).should eq(["iniciado", "avanzado"])
    events.last.trace_json["edges"].as_a.size.should be >= 3
    events.last.trace_json["rules"].as_a.size.should eq(1)
  end
end
