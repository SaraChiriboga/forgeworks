require "../spec_helper"

describe "Core MVC Master Acceptance Suite (6 Demonstration Criteria across 2 Sectors)" do
  it "validates all 6 Core MVC criteria across Carpintería and Arreglos Florales" do
    # =========================================================================
    # SETUP SECTOR 1 (CARPINTERÍA) Y SECTOR 2 (ARREGLOS FLORALES)
    # =========================================================================
    carp_ws = Workshop::SaveOperation.create!(
      name: "Carpintería Master #{Random.rand(10000)}",
      id_gov: "GOV-CM-#{Random.rand(100000)}",
      location: "Quito",
      category: "Carpintería"
    )
    flor_ws = Workshop::SaveOperation.create!(
      name: "Florería Master #{Random.rand(10000)}",
      id_gov: "GOV-FM-#{Random.rand(100000)}",
      location: "Cuenca",
      category: "Arreglos Florales"
    )

    client1 = User::SaveOperation.create!(
      name: "Ana", last_name: "Uno", phone: "0993000001",
      email: "mcli1_#{Random.rand(100000)}@test.com",
      encrypted_password: "hash", role: User::Role::Client
    )
    client2 = User::SaveOperation.create!(
      name: "Carlos", last_name: "Dos", phone: "0993000002",
      email: "mcli2_#{Random.rand(100000)}@test.com",
      encrypted_password: "hash", role: User::Role::Client
    )

    # Recursos Carpintería
    roble = SaveResource.create!(workshop_id: carp_ws.id, name: "Roble", internal_name: "roble", resource_type: "consumible", unit: "m2", cost_cents: 4500_i64)
    SaveResourceLot.create!(resource_id: roble.id, lot_number: "R-1", quantity: 40.0, received_at: Time.utc - 1.day)
    cap_carp = SaveResource.create!(workshop_id: carp_ws.id, name: "Carpintería", internal_name: "horas_carp", resource_type: "capacidad", unit: "h", cost_cents: 1800_i64, capacity_per_week: 40.0)

    # Recursos Florería (perecedero + consumible)
    tulipanes = SaveResource.create!(workshop_id: flor_ws.id, name: "Tulipanes", internal_name: "tulipanes", resource_type: "perecedero", unit: "tallo", cost_cents: 250_i64)
    SaveResourceLot.create!(resource_id: tulipanes.id, lot_number: "T-1", quantity: 20.0, received_at: Time.utc - 1.day, expires_at: Time.utc + 1.hour, status: "active")
    cinta = SaveResource.create!(workshop_id: flor_ws.id, name: "Cinta", internal_name: "cinta", resource_type: "consumible", unit: "m", cost_cents: 100_i64)
    SaveResourceLot.create!(resource_id: cinta.id, lot_number: "C-1", quantity: 100.0, received_at: Time.utc - 1.day)

    # Producto Carpintería (Mesa) con Variables Nivel 4 + Regla Nivel 3 + Invalidación
    mesa = SaveProduct.create!(workshop_id: carp_ws.id, name: "Mesa Roble", code: "MR-#{Random.rand(10000)}", category: "Muebles", base_price_cents: 15000_i64)
    v_mesa = ProductVersionQuery.new.product_id(mesa.id).first
    d_largo = SaveProductDecision.create!(product_version_id: v_mesa.id, key: "largo", label: "Largo", decision_type: "numero", unit: "m", required: true, sort_order: 0)
    d_ancho = SaveProductDecision.create!(product_version_id: v_mesa.id, key: "ancho", label: "Ancho", decision_type: "numero", unit: "m", required: true, sort_order: 1)
    d_acabado = SaveProductDecision.create!(
      product_version_id: v_mesa.id, key: "acabado", label: "Acabado", decision_type: "opciones", required: true, sort_order: 2,
      options_json: JSON.parse(%([{"clave":"estandar","etiqueta":"Estándar"},{"clave":"artesanal","etiqueta":"Artesanal"}]))
    )
    SaveProductVariable.create!(product_version_id: v_mesa.id, key: "area", expression: "d.largo * d.ancho", eval_order: 0)
    SaveProductVariable.create!(product_version_id: v_mesa.id, key: "horas", expression: "ceil(v.area * 3) + 2", eval_order: 1)
    SaveProductResourceConsumption.create!(product_version_id: v_mesa.id, resource_id: roble.id, expression: "v.area * 1.15")

    # Criterio #1: Condición Nivel 3 compuesta (group Y)
    cond_l3_json = JSON.parse({
      "type"     => "group",
      "operator" => "y",
      "children" => [
        {"type" => "comparison", "left" => {"type" => "ref", "namespace" => "d", "key" => "largo"}, "operator" => ">=", "right" => {"type" => "literal", "value" => 3.0}},
        {"type" => "comparison", "left" => {"type" => "ref", "namespace" => "d", "key" => "ancho"}, "operator" => ">=", "right" => {"type" => "literal", "value" => 1.0}},
      ],
    }.to_json)

    r_l3 = SaveRule.create!(workshop_id: carp_ws.id, product_version_id: v_mesa.id, name: "Restricción mesa extra larga", priority: 1, is_active: true, condition_json: cond_l3_json)
    SaveRuleAction.create!(rule_id: r_l3.id, action_type: "bloquear_opcion", params_json: JSON.parse({"decision_key" => "acabado", "option_key" => "artesanal", "reason" => "No disponible para mesas >= 3m x 1m"}.to_json), sort_order: 0)
    SaveRuleAction.create!(rule_id: r_l3.id, action_type: "agregar_dias", params_json: JSON.parse({"days" => 3, "reason" => "Formato XL"}.to_json), sort_order: 1)

    SaveCostModel.create!(product_version_id: v_mesa.id, components_json: JSON.parse(%({"fixed_cost_cents":2000,"labor_rate_cents_per_hour":1800,"indirect_cost_bp":500})), margin_min_bp: 1500, margin_target_bp: 3000, craft_premium_cents: 1000_i64, breakdown_visibility: "detailed")
    SaveProductionStage.create!(product_version_id: v_mesa.id, capacity_resource_id: cap_carp.id, name: "Fabricación", hours_expr: "v.horas", wait_hours_expr: "12", sort_order: 0)

    # Criterio #6 (parte A): Publicar falla cuando falta el grafo válido
    bad_pub = VersionPublisher.publish(v_mesa.id)
    bad_pub.published.should be_false

    # Completar grafo válido de 2 pasos (para Criterio #5 invalidación de paso 2 al editar paso 1)
    nm0 = SaveGraphNode.create!(product_version_id: v_mesa.id, node_type: "inicio", title: "Inicio")
    nm1 = SaveGraphNode.create!(product_version_id: v_mesa.id, node_type: "paso", title: "Dimensiones", decision_ids_json: JSON.parse([d_largo.id, d_ancho.id].to_json))
    nm2 = SaveGraphNode.create!(product_version_id: v_mesa.id, node_type: "paso", title: "Acabado", decision_ids_json: JSON.parse([d_acabado.id].to_json))
    nm3 = SaveGraphNode.create!(product_version_id: v_mesa.id, node_type: "cotizacion", title: "Cotización")
    nm4 = SaveGraphNode.create!(product_version_id: v_mesa.id, node_type: "produccion", title: "Producción")
    nm5 = SaveGraphNode.create!(product_version_id: v_mesa.id, node_type: "fin", title: "Fin")
    SaveGraphEdge.create!(product_version_id: v_mesa.id, source_node_id: nm0.id, target_node_id: nm1.id, is_default: true)
    SaveGraphEdge.create!(product_version_id: v_mesa.id, source_node_id: nm1.id, target_node_id: nm2.id, is_default: true)
    SaveGraphEdge.create!(product_version_id: v_mesa.id, source_node_id: nm2.id, target_node_id: nm3.id, is_default: true)
    SaveGraphEdge.create!(product_version_id: v_mesa.id, source_node_id: nm3.id, target_node_id: nm4.id, is_default: true)
    SaveGraphEdge.create!(product_version_id: v_mesa.id, source_node_id: nm4.id, target_node_id: nm5.id, is_default: true)

    pub_mesa = VersionPublisher.publish(v_mesa.id)
    pub_mesa.published.should be_true

    # CRITERIO #1 + #2: Probador evalúa condición Nivel 3 con traza legible + variables Nivel 4
    sim = SimulatorService.run(v_mesa.id, {"largo" => JSON::Any.new(3.0), "ancho" => JSON::Any.new(1.2), "acabado" => JSON::Any.new("estandar")})
    sim.evaluated_variables["area"].should eq(3.6)
    sim.evaluated_variables["horas"].should eq(13.0)
    sim.rule_report.results.any? { |rt| rt.matched && !rt.trace.description.empty? }.should be_true

    # CRITERIO #3: Dos clientes del mismo producto ven bloqueos, precio y plazo distintos
    s1 = FlowEngineService.start(mesa.id, client1)
    s1_p2 = FlowEngineService.advance(s1.instance_id, {"largo" => JSON::Any.new(1.5), "ancho" => JSON::Any.new(0.9)}, client1)
    s1_p2.decisions.first.options.find { |o| o.clave == "artesanal" }.not_nil!.blocked.should be_false
    s1_q = FlowEngineService.advance(s1.instance_id, {"acabado" => JSON::Any.new("artesanal")}, client1)

    s2 = FlowEngineService.start(mesa.id, client2)
    s2_p2 = FlowEngineService.advance(s2.instance_id, {"largo" => JSON::Any.new(3.2), "ancho" => JSON::Any.new(1.2)}, client2)
    s2_p2.decisions.first.options.find { |o| o.clave == "artesanal" }.not_nil!.blocked.should be_true
    s2_q = FlowEngineService.advance(s2.instance_id, {"acabado" => JSON::Any.new("estandar")}, client2)

    s2_q.estimate.objetivo_cents.should be > s1_q.estimate.objetivo_cents
    s2_q.estimate.estimated_days.should be > s1_q.estimate.estimated_days

    # CRITERIO #5: Cambiar respuesta previa en Cliente 1 invalida su paso 2 ('artesanal' ahora bloqueado)
    s1_inv = FlowEngineService.advance(s1.instance_id, {"largo" => JSON::Any.new(3.2), "ancho" => JSON::Any.new(1.1)}, client1, step_node_id: nm1.id)
    s1_inv.invalidated_steps.size.should eq(1)
    s1_inv.current_node.not_nil!.id.should eq(nm2.id)

    # CRITERIO #4: Sector 2 (Florería) — caducidad de lote reencamina solo instancia dependiente vía SSE
    ramo = SaveProduct.create!(workshop_id: flor_ws.id, name: "Ramo Tulipanes", code: "RF-#{Random.rand(10000)}", category: "Flores", base_price_cents: 3000_i64)
    v_ramo = ProductVersionQuery.new.product_id(ramo.id).first
    df_tipo = SaveProductDecision.create!(
      product_version_id: v_ramo.id, key: "tipo", label: "Tipo", decision_type: "opciones", required: true, sort_order: 0,
      options_json: JSON.parse(%([{"clave":"tulipanes","etiqueta":"Tulipanes"},{"clave":"basico","etiqueta":"Básico"}]))
    )
    SaveProductResourceConsumption.create!(product_version_id: v_ramo.id, resource_id: tulipanes.id, expression: "10")
    r_fl = SaveRule.create!(
      workshop_id: flor_ws.id, product_version_id: v_ramo.id, name: "Sin tulipanes", priority: 1, is_active: true,
      condition_json: JSON.parse({"type" => "comparison", "left" => {"type" => "ref", "namespace" => "r", "key" => "tulipanes", "property" => "disponible"}, "operator" => "<", "right" => {"type" => "literal", "value" => 10}}.to_json)
    )
    SaveRuleAction.create!(rule_id: r_fl.id, action_type: "bloquear_opcion", params_json: JSON.parse({"decision_key" => "tipo", "option_key" => "tulipanes", "reason" => "Lote caducado"}.to_json), sort_order: 0)
    SaveCostModel.create!(product_version_id: v_ramo.id, components_json: JSON.parse(%({"fixed_cost_cents":500,"labor_rate_cents_per_hour":1000,"indirect_cost_bp":0})), margin_min_bp: 1000, margin_target_bp: 2000, craft_premium_cents: 0_i64, breakdown_visibility: "summary")
    nf0 = SaveGraphNode.create!(product_version_id: v_ramo.id, node_type: "inicio", title: "Inicio")
    nf1 = SaveGraphNode.create!(product_version_id: v_ramo.id, node_type: "paso", title: "Tipo", decision_ids_json: JSON.parse([df_tipo.id].to_json))
    nf2 = SaveGraphNode.create!(product_version_id: v_ramo.id, node_type: "cotizacion", title: "Cotización")
    nf3 = SaveGraphNode.create!(product_version_id: v_ramo.id, node_type: "fin", title: "Fin")
    SaveGraphEdge.create!(product_version_id: v_ramo.id, source_node_id: nf0.id, target_node_id: nf1.id, is_default: true)
    SaveGraphEdge.create!(product_version_id: v_ramo.id, source_node_id: nf1.id, target_node_id: nf2.id, is_default: true)
    SaveGraphEdge.create!(product_version_id: v_ramo.id, source_node_id: nf2.id, target_node_id: nf3.id, is_default: true)
    VersionPublisher.publish(v_ramo.id).published.should be_true

    sf = FlowEngineService.start(ramo.id, client1)
    FlowEngineService.advance(sf.instance_id, {"tipo" => JSON::Any.new("tulipanes")}, client1)

    ch_flor = SseBroker.subscribe(sf.instance_id)
    begin
      LotExpirationJob.run(Time.utc + 2.hours).should eq(1)
      ch_flor.receive.event.should eq("reencaminado")
      # Instancia de carpintería (s2) no depende de tulipanes -> no fue reencaminada
      InstanceEventQuery.new.instance_id(s2.instance_id).event_type("reencaminado").select_count.should eq(0)
    ensure
      SseBroker.unsubscribe(sf.instance_id, ch_flor)
    end

    # CRITERIO #6 (parte B): Instancia en curso conserva su versión inmutable anclada v1
    inst_s2 = InstanceQuery.new.id(s2.instance_id).preload_product_version.first
    inst_s2.product_version_id.should eq(v_mesa.id)
    inst_s2.product_version.schema_snapshot.should_not be_nil
    inst_s2.product_version.published?.should be_true
  end
end
