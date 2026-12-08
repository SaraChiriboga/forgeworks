class Db::SeedDemoIndustries < LuckyTask::Task
  summary "Pobla 2 talleres de demostración (Carpintería: Mesa de comedor y Florería: Ramo personalizado)"

  def call
    workshop1 = WorkshopQuery.new.id_gov("1710034065").first? || SaveWorkshop.create!(
      name: "Taller Roble & Sierra",
      id_gov: "1710034065",
      location: "Quito",
      category: "Carpintería"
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
        category: "Muebles", base_price_cents: 15000_i64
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
      SaveCostModel.create!(product_version_id: v1.id, components_json: JSON.parse(%({"fixed_cost_cents":2500,"labor_rate_cents_per_hour":1800,"indirect_cost_bp":500})), margin_min_bp: 1500, margin_target_bp: 3000, craft_premium_cents: 3000_i64)
      st = SaveProductionStage.create!(product_version_id: v1.id, capacity_resource_id: cap_carp.id, name: "Corte, ensamble y acabado", hours_expr: "v.horas_taller", wait_hours_expr: "24", sort_order: 0)
      n1 = SaveGraphNode.create!(product_version_id: v1.id, node_type: "inicio", title: "Inicio", pos_x: 40.0, pos_y: 80.0)
      n2 = SaveGraphNode.create!(product_version_id: v1.id, node_type: "paso", title: "Medidas y Acabado", decision_ids_json: JSON.parse([d_largo.id, d_ancho.id, d_acabado.id].to_json), pos_x: 240.0, pos_y: 80.0)
      n3 = SaveGraphNode.create!(product_version_id: v1.id, node_type: "cotizacion", title: "Cotización", pos_x: 440.0, pos_y: 80.0)
      n4 = SaveGraphNode.create!(product_version_id: v1.id, node_type: "produccion", title: "Producción", stage_id: st.id, pos_x: 640.0, pos_y: 80.0)
      n5 = SaveGraphNode.create!(product_version_id: v1.id, node_type: "fin", title: "Entrega", pos_x: 840.0, pos_y: 80.0)
      SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n1.id, target_node_id: n2.id, is_default: true)
      SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n2.id, target_node_id: n3.id, is_default: true)
      SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n3.id, target_node_id: n4.id, is_default: true)
      SaveGraphEdge.create!(product_version_id: v1.id, source_node_id: n4.id, target_node_id: n5.id, is_default: true)
      VersionPublisher.publish(v1.id)
    end

    puts "Seed de rubros de demostración completado."
  end
end
