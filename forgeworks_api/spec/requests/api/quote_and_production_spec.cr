require "../../spec_helper"

describe "Quote response and production tracking endpoints" do
  it "handles adjust, accept with firm reservation, and production stage completion" do
    workshop = Workshop::SaveOperation.create!(
      name: "Taller Prod #{Random.rand(10000)}",
      id_gov: "GOV-PR-#{Random.rand(100000)}",
      location: "Quito",
      category: "carpinteria"
    )
    artisan = User::SaveOperation.create!(
      name: "Artesano", last_name: "Demo", phone: "0990000005",
      email: "art_#{Random.rand(100000)}@test.com",
      encrypted_password: "hash", role: User::Role::Admin, workshop_id: workshop.id
    )
    client = User::SaveOperation.create!(
      name: "Cliente", last_name: "Final", phone: "0990000006",
      email: "cf_#{Random.rand(100000)}@test.com",
      encrypted_password: "hash", role: User::Role::Client
    )

    res = SaveResource.create!(
      workshop_id: workshop.id, name: "Madera Pino", internal_name: "pino",
      resource_type: "consumible", unit: "m2", cost_cents: 1500_i64, is_active: true
    )
    SaveResourceLot.create!(resource_id: res.id, lot_number: "P-1", quantity: 50.0, received_at: Time.utc - 1.day, status: "active")

    product = SaveProduct.create!(workshop_id: workshop.id, name: "Estantería", code: "EST-#{Random.rand(10000)}", category: "muebles", base_price_cents: 8000_i64, is_active: true)
    version = ProductVersionQuery.new.product_id(product.id).first
    dec = SaveProductDecision.create!(product_version_id: version.id, key: "ancho", label: "Ancho", decision_type: "numero", unit: "m", required: true, sort_order: 1)
    SaveProductResourceConsumption.create!(product_version_id: version.id, resource_id: res.id, expression: "d.ancho")
    SaveCostModel.create!(
      product_version_id: version.id,
      components_json: JSON.parse(%({"fixed_cost_cents": 1000, "labor_rate_cents_per_hour": 2000, "indirect_cost_bp": 500})),
      margin_min_bp: 1500, margin_target_bp: 3000, craft_premium_cents: 0_i64,
      range_band_bp: 1000, rounding_step_cents: 100_i64, breakdown_visibility: "detailed"
    )
    SaveProductionStage.create!(product_version_id: version.id, name: "Corte y armado", hours_expr: "4", wait_hours_expr: "0", sort_order: 1)

    n0 = SaveGraphNode.create!(product_version_id: version.id, node_type: "inicio", title: "Inicio")
    n1 = SaveGraphNode.create!(product_version_id: version.id, node_type: "paso", title: "Medidas", decision_ids_json: JSON.parse("[#{dec.id}]"))
    n2 = SaveGraphNode.create!(product_version_id: version.id, node_type: "cotizacion", title: "Cotización")
    n3 = SaveGraphNode.create!(product_version_id: version.id, node_type: "produccion", title: "Producción")
    n4 = SaveGraphNode.create!(product_version_id: version.id, node_type: "fin", title: "Entrega")
    SaveGraphEdge.create!(product_version_id: version.id, source_node_id: n0.id, target_node_id: n1.id, priority: 1)
    SaveGraphEdge.create!(product_version_id: version.id, source_node_id: n1.id, target_node_id: n2.id, priority: 1)
    SaveGraphEdge.create!(product_version_id: version.id, source_node_id: n2.id, target_node_id: n3.id, priority: 1)
    SaveGraphEdge.create!(product_version_id: version.id, source_node_id: n3.id, target_node_id: n4.id, priority: 1)
    VersionPublisher.publish(version.id).published.should be_true

    started = FlowEngineService.start(product.id, client)
    quoted = FlowEngineService.advance(started.instance_id, {"ancho" => JSON::Any.new(2_i64)}, client)
    quoted.status.should eq("cotizado")

    adj_resp = ApiClient.auth(client).exec(
      Api::Flows::RespondQuote.with(instance_id: started.instance_id.to_s),
      response: "adjust"
    )
    adj_resp.status_code.should eq(200)
    JSON.parse(adj_resp.body)["status"].as_s.should eq("en_curso")

    FlowEngineService.advance(started.instance_id, {"ancho" => JSON::Any.new(3_i64)}, client)
    acc_resp = ApiClient.auth(client).exec(
      Api::Flows::RespondQuote.with(instance_id: started.instance_id.to_s),
      response: "accept"
    )
    acc_resp.status_code.should eq(200)
    JSON.parse(acc_resp.body)["status"].as_s.should eq("en_produccion")

    list_resp = ApiClient.auth(artisan).exec(Api::Instances::Index)
    list_resp.status_code.should eq(200)
    JSON.parse(list_resp.body)["instances"].as_a.size.should eq(1)

    prod_resp = ApiClient.auth(artisan).exec(
      Api::Instances::RecordProductionEvent.with(instance_id: started.instance_id.to_s),
      stage_name: "Corte y armado",
      stage_status: "completada",
      notes: "Listo para entrega"
    )
    prod_resp.status_code.should eq(201)
    JSON.parse(prod_resp.body)["instance_status"].as_s.should eq("completado")

    ReservationQuery.new.instance_id(started.instance_id).status("consumida").select_count.should eq(1)

    # 5. Flujo de rechazo: exige motivo y registra 'cotizacion_rechazada' -> cancelado si no hay rama de recuperación
    s_rej = FlowEngineService.start(product.id, client)
    FlowEngineService.advance(s_rej.instance_id, {"ancho" => JSON::Any.new(2_i64)}, client)

    bad_rej = ApiClient.auth(client).exec(
      Api::Flows::RespondQuote.with(instance_id: s_rej.instance_id.to_s),
      response: "reject"
    )
    bad_rej.status_code.should eq(422)

    ok_rej = ApiClient.auth(client).exec(
      Api::Flows::RespondQuote.with(instance_id: s_rej.instance_id.to_s),
      response: "reject",
      reason: "precio_alto"
    )
    ok_rej.status_code.should eq(200)
    JSON.parse(ok_rej.body)["status"].as_s.should eq("cancelado")
    InstanceEventQuery.new.instance_id(s_rej.instance_id).event_type("cotizacion_rechazada").select_count.should eq(1)
  end
end
