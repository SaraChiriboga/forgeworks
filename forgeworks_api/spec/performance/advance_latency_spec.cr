require "../spec_helper"

describe "Benchmark de latencia de avance (RNF-03: p95 < 300ms en grafo de 30 nodos)" do
  it "ejecuta 50 transiciones consecutivas sobre un grafo publicado de 30 nodos con reglas anidadas por debajo de 300ms p95" do
    workshop = SaveWorkshop.create!(
      name: "Taller Benchmark 30N",
      id_gov: "1710034065",
      category: "Industrial",
      location: "Quito"
    )
    client = UserFactory.create &.email("bench_30n@test.com").role(User::Role::Client)

    res1 = SaveResource.create!(
      workshop_id: workshop.id, name: "Acero", internal_name: "acero",
      resource_type: "consumible", unit: "kg", cost_cents: 1200_i64
    )
    SaveResourceLot.create!(resource_id: res1.id, lot_number: "L-B1", quantity: 500.0, received_at: Time.utc)

    cap = SaveResource.create!(
      workshop_id: workshop.id, name: "CNC", internal_name: "cnc",
      resource_type: "capacidad", unit: "h", cost_cents: 2500_i64, capacity_per_week: 40.0
    )

    prod = SaveProduct.create!(
      workshop_id: workshop.id, name: "Estructura Modular 30N", code: "MOD-30N",
      category: "Estructuras", base_price_cents: 10000_i64
    )
    v1 = ProductVersionQuery.new.product_id(prod.id).first

    # Crear 20 pasos + 7 bifurcaciones + inicio + cotizacion + fin = 30 nodos exactos
    decisions = [] of ProductDecision
    20.times do |i|
      decisions << SaveProductDecision.create!(
        product_version_id: v1.id,
        key: "param_#{i}",
        label: "Parámetro #{i}",
        decision_type: "numero",
        unit: "u",
        required: true,
        sort_order: i,
        validation_rules: JSON.parse(%({"min": 1, "max": 100}))
      )
    end

    SaveProductVariable.create!(product_version_id: v1.id, key: "total_u", expression: "d.param_0 + d.param_1 + 2", eval_order: 0)
    SaveProductResourceConsumption.create!(product_version_id: v1.id, resource_id: res1.id, expression: "v.total_u * 1.5")

    # Reglas anidadas (AND/OR/comparación/función de recurso)
    5.times do |idx|
      r = SaveRule.create!(
        workshop_id: workshop.id,
        product_version_id: v1.id,
        name: "Regla Anidada #{idx}",
        priority: idx + 1,
        is_active: true,
        condition_json: JSON.parse(%({
          "type": "group",
          "operator": "y",
          "children": [
            {"type": "comparison", "left": {"type": "ref", "namespace": "d", "key": "param_0"}, "operator": ">=", "right": {"type": "literal", "value": #{idx + 1}}},
            {
              "type": "group",
              "operator": "o",
              "children": [
                {"type": "comparison", "left": {"type": "ref", "namespace": "r", "key": "acero", "property": "disponible"}, "operator": ">", "right": {"type": "literal", "value": 10}},
                {"type": "comparison", "left": {"type": "ref", "namespace": "v", "key": "total_u"}, "operator": ">", "right": {"type": "literal", "value": 5}}
              ]
            }
          ]
        }))
      )
      SaveRuleAction.create!(
        rule_id: r.id,
        action_type: "ajustar_precio",
        params_json: JSON.parse(%({"mode": "fixed_cents", "amount": 500, "label": "Ajuste #{idx}"})),
        sort_order: 0
      )
    end

    SaveCostModel.create!(
      product_version_id: v1.id,
      components_json: JSON.parse(%({"fixed_cost_cents": 1500, "labor_rate_cents_per_hour": 2000, "indirect_cost_bp": 500})),
      margin_min_bp: 1500, margin_target_bp: 3000, craft_premium_cents: 1000_i64,
      range_band_bp: 1000, rounding_step_cents: 100_i64, breakdown_visibility: "detailed"
    )
    SaveProductionStage.create!(
      product_version_id: v1.id, capacity_resource_id: cap.id, name: "Mecanizado",
      hours_expr: "v.total_u", wait_hours_expr: "0", sort_order: 0
    )

    n_inicio = SaveGraphNode.create!(product_version_id: v1.id, node_type: "inicio", title: "Inicio")
    paso_nodes = decisions.map_with_index do |d, idx|
      SaveGraphNode.create!(
        product_version_id: v1.id,
        node_type: "paso",
        title: "Paso #{idx + 1}",
        decision_ids_json: JSON.parse("[#{d.id}]")
      )
    end
    bif_nodes = (0...7).map do |b|
      SaveGraphNode.create!(product_version_id: v1.id, node_type: "bifurcacion", title: "Bif #{b + 1}")
    end
    n_cot = SaveGraphNode.create!(product_version_id: v1.id, node_type: "cotizacion", title: "Cotización")
    n_fin = SaveGraphNode.create!(product_version_id: v1.id, node_type: "fin", title: "Fin")

    GraphNodeQuery.new.product_version_id(v1.id).select_count.should eq(30_i64)

    # Conectar en cadena: inicio -> paso0 -> bif0 -> paso1 -> ... -> paso19 -> cot -> fin
    chain = [] of GraphNode
    chain << n_inicio
    20.times do |i|
      chain << paso_nodes[i]
      chain << bif_nodes[i] if i < 7
    end
    chain << n_cot
    chain << n_fin

    (0...(chain.size - 1)).each do |i|
      src = chain[i]
      tgt = chain[i + 1]
      if src.node_type == "bifurcacion"
        SaveGraphEdge.create!(
          product_version_id: v1.id, source_node_id: src.id, target_node_id: tgt.id,
          label: "Condición", priority: 1, is_default: false,
          condition_json: JSON.parse(%({"type": "comparison", "left": {"type": "ref", "namespace": "d", "key": "param_0"}, "operator": ">=", "right": {"type": "literal", "value": 1}}))
        )
        SaveGraphEdge.create!(
          product_version_id: v1.id, source_node_id: src.id, target_node_id: tgt.id,
          label: "Default", priority: 2, is_default: true
        )
      else
        SaveGraphEdge.create!(
          product_version_id: v1.id, source_node_id: src.id, target_node_id: tgt.id,
          priority: 0, is_default: true
        )
      end
    end

    VersionPublisher.publish(v1.id).published.should be_true

    latencies_ms = [] of Float64
    transitions = 0

    while transitions < 50
      step = FlowEngineService.start(prod.id, client)
      20.times do |i|
        break if transitions >= 50
        t0 = Time.instant
        step = FlowEngineService.advance(
          instance_id: step.instance_id,
          submitted_answers: {"param_#{i}" => JSON::Any.new((i + 5).to_i64)},
          actor: client
        )
        elapsed_ms = (Time.instant - t0).total_milliseconds
        latencies_ms << elapsed_ms
        transitions += 1
      end
    end

    latencies_ms.size.should eq(50)
    sorted = latencies_ms.sort
    p95_idx = ((sorted.size * 0.95).ceil.to_i - 1).clamp(0, sorted.size - 1)
    p95_ms = sorted[p95_idx]

    p95_ms.should be < 300.0
  end
end
