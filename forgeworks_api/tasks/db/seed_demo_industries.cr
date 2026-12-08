class Db::SeedDemoIndustries < LuckyTask::Task
  summary "Pobla 2 talleres de demostración (Carpintería y Arreglos Florales) + cuentas listas para sustentación"

  def call
    demo_password_hash = Authentic.generate_encrypted_password("ForgeWorks2026!")

    # =========================================================================
    # TALLER 1: CARPINTERÍA — Taller Roble & Sierra
    # =========================================================================
    workshop1 = WorkshopQuery.new.name("Taller Roble & Sierra").first? || SaveWorkshop.create!(
      name: "Taller Roble & Sierra",
      id_gov: "1710034065",
      location: "Quito",
      category: "Carpintería"
    )

    ensure_user(
      email: "carpinteria@forgeworks.demo",
      name: "Mateo",
      last_name: "Cárdenas",
      phone: "0991112201",
      role: User::Role::Admin,
      workshop_id: workshop1.id,
      encrypted_password: demo_password_hash
    )

    roble = ResourceQuery.new.workshop_id(workshop1.id).internal_name("roble").first? || SaveResource.create!(
      workshop_id: workshop1.id, name: "Madera de Roble", internal_name: "roble",
      resource_type: "consumible", unit: "m2", cost_cents: 4500_i64
    )
    if ResourceLotQuery.new.resource_id(roble.id).none?
      SaveResourceLot.create!(resource_id: roble.id, lot_number: "L-ROBLE-01", quantity: 50.0, received_at: Time.utc)
    end

    barniz = ResourceQuery.new.workshop_id(workshop1.id).internal_name("barniz_mate").first? || SaveResource.create!(
      workshop_id: workshop1.id, name: "Barniz Mate", internal_name: "barniz_mate",
      resource_type: "consumible", unit: "L", cost_cents: 2000_i64
    )
    if ResourceLotQuery.new.resource_id(barniz.id).none?
      SaveResourceLot.create!(resource_id: barniz.id, lot_number: "L-BARNIZ-01", quantity: 20.0, received_at: Time.utc)
    end

    cap_carp = ResourceQuery.new.workshop_id(workshop1.id).internal_name("horas_carpinteria").first? || SaveResource.create!(
      workshop_id: workshop1.id, name: "Horas de Carpintería", internal_name: "horas_carpinteria",
      resource_type: "capacidad", unit: "h", cost_cents: 1800_i64, capacity_per_week: 40.0
    )

    unless ProductQuery.new.workshop_id(workshop1.id).code("MESA-COM-01").any?
      mesa = SaveProduct.create!(
        workshop_id: workshop1.id, name: "Mesa de comedor a medida", code: "MESA-COM-01",
        category: "Muebles", description: "Mesa sólida de roble configurada a tus dimensiones exactas.",
        base_price_cents: 15000_i64
      )
      v1 = ProductVersionQuery.new.product_id(mesa.id).first
      d_largo = SaveProductDecision.create!(product_version_id: v1.id, key: "largo_m", label: "Largo de la mesa", decision_type: "numero", unit: "m", required: true, sort_order: 0, validation_rules: JSON.parse(%({"min": 1.2, "max": 4.0})))
      d_ancho = SaveProductDecision.create!(product_version_id: v1.id, key: "ancho_m", label: "Ancho de la mesa", decision_type: "numero", unit: "m", required: true, sort_order: 1, validation_rules: JSON.parse(%({"min": 0.8, "max": 1.5})))
      d_acabado = SaveProductDecision.create!(product_version_id: v1.id, key: "acabado", label: "Tipo de acabado", decision_type: "opciones", required: true, sort_order: 2, options_json: JSON.parse(%([{"clave":"barniz","etiqueta":"Barniz estándar","etiquetas":["clasico"]},{"clave":"manual","etiqueta":"Acabado manual artesanal","etiquetas":["artesanal"]}])))

      SaveProductVariable.create!(product_version_id: v1.id, key: "area_m2", expression: "d.largo_m * d.ancho_m", eval_order: 0)
      SaveProductVariable.create!(product_version_id: v1.id, key: "area_con_merma", expression: "v.area_m2 * 1.15", eval_order: 1)
      SaveProductVariable.create!(product_version_id: v1.id, key: "horas_taller", expression: "ceil(v.area_m2 * 3) + 2", eval_order: 2)

      SaveProductResourceConsumption.create!(product_version_id: v1.id, resource_id: roble.id, expression: "v.area_con_merma")
      SaveProductResourceConsumption.create!(product_version_id: v1.id, resource_id: barniz.id, expression: "round(v.area_m2 * 0.35, 2)")
      SaveProductResourceConsumption.create!(product_version_id: v1.id, resource_id: cap_carp.id, expression: "v.horas_taller")

      # Regla Nivel 3 compuesta: acabado artesanal en mesa grande agrega plazo y aviso
      r_carp = SaveRule.create!(
        workshop_id: workshop1.id,
        product_version_id: v1.id,
        name: "Acabado artesanal en mesa grande",
        priority: 1,
        is_active: true,
        condition_json: JSON.parse({
          "type"     => "group",
          "operator" => "y",
          "children" => [
            {
              "type"     => "comparison",
              "left"     => {"type" => "ref", "namespace" => "d", "key" => "acabado"},
              "operator" => "=",
              "right"    => {"type" => "literal", "value" => "manual"},
            },
            {
              "type"     => "comparison",
              "left"     => {"type" => "ref", "namespace" => "d", "key" => "largo_m"},
              "operator" => ">=",
              "right"    => {"type" => "literal", "value" => 2.5},
            },
          ],
        }.to_json)
      )
      SaveRuleAction.create!(rule_id: r_carp.id, action_type: "ajustar_precio", params_json: JSON.parse({"mode" => "fixed_cents", "amount" => 4500, "label" => "Trabajo artesanal en tablero extendido"}.to_json), sort_order: 0)
      SaveRuleAction.create!(rule_id: r_carp.id, action_type: "agregar_tiempo", params_json: JSON.parse({"unit" => "days", "amount" => 2, "reason" => "Curado extra de acabado manual"}.to_json), sort_order: 1)
      SaveRuleAction.create!(rule_id: r_carp.id, action_type: "aviso", params_json: JSON.parse({"severity" => "warning", "message" => "El acabado manual en mesas de 2.5m o más requiere 2 días adicionales de curado."}.to_json), sort_order: 2)

      SaveCostModel.create!(product_version_id: v1.id, components_json: JSON.parse(%({"fixed_cost_cents":2500,"labor_rate_cents_per_hour":1800,"indirect_cost_bp":500})), margin_min_bp: 1500, margin_target_bp: 3000, craft_premium_cents: 3000_i64, breakdown_visibility: "detailed")
      st1 = SaveProductionStage.create!(product_version_id: v1.id, capacity_resource_id: cap_carp.id, name: "Corte y dimensionado", hours_expr: "v.horas_taller * 0.4", wait_hours_expr: "0", sort_order: 0)
      SaveProductionStage.create!(product_version_id: v1.id, capacity_resource_id: cap_carp.id, name: "Ensamble y lijado", hours_expr: "v.horas_taller * 0.4", wait_hours_expr: "12", sort_order: 1)
      SaveProductionStage.create!(product_version_id: v1.id, capacity_resource_id: cap_carp.id, name: "Acabado y secado", hours_expr: "v.horas_taller * 0.2", wait_hours_expr: "24", sort_order: 2)

      n1 = SaveGraphNode.create!(product_version_id: v1.id, node_type: "inicio", title: "Inicio", pos_x: 40.0, pos_y: 80.0)
      n2 = SaveGraphNode.create!(product_version_id: v1.id, node_type: "paso", title: "Medidas y Acabado", decision_ids_json: JSON.parse([d_largo.id, d_ancho.id, d_acabado.id].to_json), pos_x: 240.0, pos_y: 80.0)
      n3 = SaveGraphNode.create!(product_version_id: v1.id, node_type: "cotizacion", title: "Cotización", pos_x: 440.0, pos_y: 80.0)
      n4 = SaveGraphNode.create!(product_version_id: v1.id, node_type: "produccion", title: "Producción", stage_id: st1.id, pos_x: 640.0, pos_y: 80.0)
      n5 = SaveGraphNode.create!(product_version_id: v1.id, node_type: "fin", title: "Entrega", pos_x: 840.0, pos_y: 80.0)
      SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n1.id, target_node_id: n2.id, is_default: true)
      SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n2.id, target_node_id: n3.id, is_default: true)
      SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n3.id, target_node_id: n4.id, is_default: true)
      SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n4.id, target_node_id: n5.id, is_default: true)
      pub1 = VersionPublisher.publish(v1.id)
      raise "No se pudo publicar MESA-COM-01: #{pub1.validation.errors.inspect}" unless pub1.published
    end

    # =========================================================================
    # TALLER 2: ARREGLOS FLORALES — Florería Petalia (insumos perecederos FEFO)
    # =========================================================================
    workshop2 = WorkshopQuery.new.name("Florería Petalia").first? || SaveWorkshop.create!(
      name: "Florería Petalia",
      id_gov: "1710034065001",
      location: "Cuenca",
      category: "Arreglos Florales"
    )

    ensure_user(
      email: "floreria@forgeworks.demo",
      name: "Camila",
      last_name: "Naranjo",
      phone: "0991112202",
      role: User::Role::Admin,
      workshop_id: workshop2.id,
      encrypted_password: demo_password_hash
    )

    rosas = ResourceQuery.new.workshop_id(workshop2.id).internal_name("rosas_rojas").first? || SaveResource.create!(
      workshop_id: workshop2.id, name: "Rosas Rojas Frescas", internal_name: "rosas_rojas",
      resource_type: "perecedero", unit: "tallo", cost_cents: 150_i64
    )
    if ResourceLotQuery.new.resource_id(rosas.id).none?
      SaveResourceLot.create!(
        resource_id: rosas.id, lot_number: "L-ROSA-01", quantity: 60.0,
        received_at: Time.utc - 1.day, expires_at: Time.utc + 4.days, status: "active"
      )
    end

    tulipanes = ResourceQuery.new.workshop_id(workshop2.id).internal_name("tulipanes").first? || SaveResource.create!(
      workshop_id: workshop2.id, name: "Tulipanes Importados", internal_name: "tulipanes",
      resource_type: "perecedero", unit: "tallo", cost_cents: 280_i64
    )
    if ResourceLotQuery.new.resource_id(tulipanes.id).none?
      SaveResourceLot.create!(
        resource_id: tulipanes.id, lot_number: "L-TULIP-01", quantity: 24.0,
        received_at: Time.utc - 1.day, expires_at: Time.utc + 2.days, status: "active"
      )
    end

    cinta = ResourceQuery.new.workshop_id(workshop2.id).internal_name("cinta_satinada").first? || SaveResource.create!(
      workshop_id: workshop2.id, name: "Cinta Satinada", internal_name: "cinta_satinada",
      resource_type: "consumible", unit: "m", cost_cents: 120_i64
    )
    if ResourceLotQuery.new.resource_id(cinta.id).none?
      SaveResourceLot.create!(resource_id: cinta.id, lot_number: "L-CINTA-01", quantity: 100.0, received_at: Time.utc)
    end

    cap_flor = ResourceQuery.new.workshop_id(workshop2.id).internal_name("horas_floristeria").first? || SaveResource.create!(
      workshop_id: workshop2.id, name: "Horas de Floristería", internal_name: "horas_floristeria",
      resource_type: "capacidad", unit: "h", cost_cents: 1400_i64, capacity_per_week: 35.0
    )

    unless ProductQuery.new.workshop_id(workshop2.id).code("RAMO-AUT-01").any?
      ramo = SaveProduct.create!(
        workshop_id: workshop2.id, name: "Ramo de Autor Personalizado", code: "RAMO-AUT-01",
        category: "Flores", description: "Ramo fresco armado bajo pedido con control de lotes perecederos FEFO.",
        base_price_cents: 3500_i64
      )
      vf1 = ProductVersionQuery.new.product_id(ramo.id).first
      df_flor = SaveProductDecision.create!(
        product_version_id: vf1.id, key: "flor_principal", label: "Flor principal", decision_type: "opciones",
        required: true, sort_order: 0,
        options_json: JSON.parse(%([{"clave":"rosas","etiqueta":"Rosas Rojas Frescas","etiquetas":["clasico"]},{"clave":"tulipanes","etiqueta":"Tulipanes Importados","etiquetas":["temporada"]}]))
      )
      df_tallos = SaveProductDecision.create!(
        product_version_id: vf1.id, key: "tallos", label: "Cantidad de tallos", decision_type: "numero",
        unit: "tallos", required: true, sort_order: 1, validation_rules: JSON.parse(%({"min": 6, "max": 36}))
      )
      df_env = SaveProductDecision.create!(
        product_version_id: vf1.id, key: "envoltura", label: "Presentación", decision_type: "opciones",
        required: true, sort_order: 2,
        options_json: JSON.parse(%([{"clave":"kraft","etiqueta":"Papel Kraft Botánico","etiquetas":["eco"]},{"clave":"caja","etiqueta":"Caja Rígida de Lujo","etiquetas":["premium"]}]))
      )

      SaveProductVariable.create!(product_version_id: vf1.id, key: "horas_armado", expression: "round(d.tallos / 12 + 0.5, 2)", eval_order: 0)
      SaveProductResourceConsumption.create!(product_version_id: vf1.id, resource_id: rosas.id, expression: "d.tallos")
      SaveProductResourceConsumption.create!(product_version_id: vf1.id, resource_id: cinta.id, expression: "2")
      SaveProductResourceConsumption.create!(product_version_id: vf1.id, resource_id: cap_flor.id, expression: "v.horas_armado")

      # Regla dependiente de stock perecedero (bloquea tulipanes si hay menos de 12 tallos vigentes)
      r_tulip = SaveRule.create!(
        workshop_id: workshop2.id,
        product_version_id: vf1.id,
        name: "Bloquear tulipanes sin stock fresco",
        priority: 1,
        is_active: true,
        condition_json: JSON.parse({
          "type"     => "comparison",
          "left"     => {"type" => "ref", "namespace" => "r", "key" => "tulipanes", "property" => "disponible"},
          "operator" => "<",
          "right"    => {"type" => "literal", "value" => 12},
        }.to_json)
      )
      SaveRuleAction.create!(
        rule_id: r_tulip.id, action_type: "bloquear_opcion",
        params_json: JSON.parse({"decision_key" => "flor_principal", "option_key" => "tulipanes", "reason" => "Lote de tulipanes frescos insuficiente o caducado"}.to_json),
        sort_order: 0
      )

      SaveCostModel.create!(product_version_id: vf1.id, components_json: JSON.parse(%({"fixed_cost_cents":800,"labor_rate_cents_per_hour":1400,"indirect_cost_bp":500})), margin_min_bp: 1500, margin_target_bp: 3500, craft_premium_cents: 1000_i64, breakdown_visibility: "detailed")
      stf1 = SaveProductionStage.create!(product_version_id: vf1.id, capacity_resource_id: cap_flor.id, name: "Selección e hidratación", hours_expr: "v.horas_armado * 0.5", wait_hours_expr: "2", sort_order: 0)
      SaveProductionStage.create!(product_version_id: vf1.id, capacity_resource_id: cap_flor.id, name: "Armado y envoltura", hours_expr: "v.horas_armado * 0.5", wait_hours_expr: "0", sort_order: 1)

      nf1 = SaveGraphNode.create!(product_version_id: vf1.id, node_type: "inicio", title: "Inicio", pos_x: 40.0, pos_y: 80.0)
      nf2 = SaveGraphNode.create!(product_version_id: vf1.id, node_type: "paso", title: "Flores y Cantidad", decision_ids_json: JSON.parse([df_flor.id, df_tallos.id].to_json), pos_x: 240.0, pos_y: 80.0)
      nf3 = SaveGraphNode.create!(product_version_id: vf1.id, node_type: "paso", title: "Presentación", decision_ids_json: JSON.parse([df_env.id].to_json), pos_x: 440.0, pos_y: 80.0)
      nf4 = SaveGraphNode.create!(product_version_id: vf1.id, node_type: "cotizacion", title: "Cotización", pos_x: 640.0, pos_y: 80.0)
      nf5 = SaveGraphNode.create!(product_version_id: vf1.id, node_type: "produccion", title: "Producción", stage_id: stf1.id, pos_x: 840.0, pos_y: 80.0)
      nf6 = SaveGraphNode.create!(product_version_id: vf1.id, node_type: "fin", title: "Entrega", pos_x: 1040.0, pos_y: 80.0)
      SaveGraphEdge.create!(product_version_id: vf1.id, source_node_id: nf1.id, target_node_id: nf2.id, is_default: true)
      SaveGraphEdge.create!(product_version_id: vf1.id, source_node_id: nf2.id, target_node_id: nf3.id, is_default: true)
      SaveGraphEdge.create!(product_version_id: vf1.id, source_node_id: nf3.id, target_node_id: nf4.id, is_default: true)
      SaveGraphEdge.create!(product_version_id: vf1.id, source_node_id: nf4.id, target_node_id: nf5.id, is_default: true)
      SaveGraphEdge.create!(product_version_id: vf1.id, source_node_id: nf5.id, target_node_id: nf6.id, is_default: true)
      pub2 = VersionPublisher.publish(vf1.id)
      raise "No se pudo publicar RAMO-AUT-01: #{pub2.validation.errors.inspect}" unless pub2.published
    end

    # =========================================================================
    # CLIENTES DE DEMOSTRACIÓN
    # =========================================================================
    ensure_user(
      email: "cliente1@forgeworks.demo",
      name: "Ana",
      last_name: "Martínez",
      phone: "0992223301",
      role: User::Role::Client,
      workshop_id: nil,
      encrypted_password: demo_password_hash
    )
    ensure_user(
      email: "cliente2@forgeworks.demo",
      name: "Carlos",
      last_name: "Vera",
      phone: "0992223302",
      role: User::Role::Client,
      workshop_id: nil,
      encrypted_password: demo_password_hash
    )

    puts "Seed de 2 rubros de demostración (Carpintería + Arreglos Florales) y 4 cuentas completado."
  end

  private def ensure_user(
    email : String,
    name : String,
    last_name : String,
    phone : String,
    role : User::Role,
    workshop_id : Int64?,
    encrypted_password : String,
  ) : User
    if existing = UserQuery.new.email(email).first?
      if existing.workshop_id != workshop_id || existing.role != role
        AssignUserWorkshop.update!(existing, workshop_id: workshop_id, role: role)
      else
        existing
      end
    else
      User::SaveOperation.create!(
        email: email,
        name: name,
        last_name: last_name,
        phone: phone,
        role: role,
        workshop_id: workshop_id,
        encrypted_password: encrypted_password
      )
    end
  end
end
