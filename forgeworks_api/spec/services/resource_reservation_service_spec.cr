require "../spec_helper"

private def setup_reservation_fixture(stock_qty : Float64, perishable : Bool = false)
  workshop = Workshop::SaveOperation.create!(
    name: "Taller Reservas #{Random.rand(10000)}",
    id_gov: "GOV-RES-#{Random.rand(100000)}",
    location: "Quito",
    category: "carpinteria"
  )
  client1 = User::SaveOperation.create!(
    name: "Cliente", last_name: "Uno", phone: "0990000001",
    email: "cli1_#{Random.rand(100000)}@test.com",
    encrypted_password: "hash", role: User::Role::Client
  )
  client2 = User::SaveOperation.create!(
    name: "Cliente", last_name: "Dos", phone: "0990000002",
    email: "cli2_#{Random.rand(100000)}@test.com",
    encrypted_password: "hash", role: User::Role::Client
  )

  resource = SaveResource.create!(
    workshop_id: workshop.id,
    name: perishable ? "Rosas Rojas" : "Madera Roble",
    internal_name: "mat_principal",
    resource_type: perishable ? "perecedero" : "consumible",
    unit: "unidad",
    cost_cents: 1000_i64,
    is_active: true
  )

  lot = SaveResourceLot.create!(
    resource_id: resource.id,
    lot_number: "L-1",
    quantity: stock_qty,
    received_at: Time.utc - 1.day,
    expires_at: perishable ? (Time.utc + 3.days) : nil,
    status: "active"
  )

  product = SaveProduct.create!(
    workshop_id: workshop.id,
    name: "Producto Reserva",
    code: "PR-#{Random.rand(10000)}",
    category: "general",
    base_price_cents: 5000_i64,
    is_active: true
  )
  version = ProductVersionQuery.new.product_id(product.id).first

  dec = SaveProductDecision.create!(
    product_version_id: version.id,
    key: "cantidad", label: "Cantidad", decision_type: "numero", unit: "u", required: true, sort_order: 1
  )

  SaveProductResourceConsumption.create!(
    product_version_id: version.id,
    resource_id: resource.id,
    expression: "d.cantidad"
  )

  SaveCostModel.create!(
    product_version_id: version.id,
    components_json: JSON.parse(%({"fixed_cost_cents": 500, "labor_rate_cents_per_hour": 1000, "indirect_cost_bp": 0})),
    margin_min_bp: 1000, margin_target_bp: 2000, craft_premium_cents: 0_i64,
    range_band_bp: 500, rounding_step_cents: 100_i64, breakdown_visibility: "summary"
  )

  n_start = SaveGraphNode.create!(product_version_id: version.id, node_type: "inicio", title: "Inicio")
  n_step = SaveGraphNode.create!(product_version_id: version.id, node_type: "paso", title: "Paso 1", decision_ids_json: JSON.parse("[#{dec.id}]"))
  n_quote = SaveGraphNode.create!(product_version_id: version.id, node_type: "cotizacion", title: "Cotización")
  n_prod = SaveGraphNode.create!(product_version_id: version.id, node_type: "produccion", title: "Producción")
  n_fin = SaveGraphNode.create!(product_version_id: version.id, node_type: "fin", title: "Fin")

  SaveGraphEdge.create!(product_version_id: version.id, source_node_id: n_start.id, target_node_id: n_step.id, priority: 1)
  SaveGraphEdge.create!(product_version_id: version.id, source_node_id: n_step.id, target_node_id: n_quote.id, priority: 1)
  SaveGraphEdge.create!(product_version_id: version.id, source_node_id: n_quote.id, target_node_id: n_prod.id, priority: 1)
  SaveGraphEdge.create!(product_version_id: version.id, source_node_id: n_prod.id, target_node_id: n_fin.id, priority: 1)

  VersionPublisher.publish(version.id).published.should be_true

  {workshop: workshop, client1: client1, client2: client2, resource: resource, lot: lot, product: product}
end

describe ResourceReservationService do
  it "reserves perishable lots in FEFO order and prevents overselling under concurrent requests" do
    fx = setup_reservation_fixture(stock_qty: 10.0, perishable: true)

    s1 = FlowEngineService.start(fx[:product].id, fx[:client1])
    FlowEngineService.advance(s1.instance_id, {"cantidad" => JSON::Any.new(8_i64)}, fx[:client1])

    s2 = FlowEngineService.start(fx[:product].id, fx[:client2])
    FlowEngineService.advance(s2.instance_id, {"cantidad" => JSON::Any.new(8_i64)}, fx[:client2])

    inst1 = InstanceQuery.new.id(s1.instance_id).preload_product_version.first
    inst2 = InstanceQuery.new.id(s2.instance_id).preload_product_version.first
    snap = SnapshotLoader.load(inst1.product_version)
    resources = ResourceQuery.new.workshop_id(fx[:workshop].id).preload_resource_lots.results
    eval1 = SnapshotEvaluator.evaluate(snap, {"cantidad" => JSON::Any.new(8_i64)}, resources)
    eval2 = SnapshotEvaluator.evaluate(snap, {"cantidad" => JSON::Any.new(8_i64)}, resources)

    done = Channel(String).new(2)
    spawn do
      begin
        ResourceReservationService.reserve!(inst1, snap, eval1)
        done.send("ok")
      rescue ResourceReservationService::InsufficientStockError
        done.send("insufficient")
      rescue ex
        done.send("error:#{ex.message}")
      end
    end

    spawn do
      begin
        ResourceReservationService.reserve!(inst2, snap, eval2)
        done.send("ok")
      rescue ResourceReservationService::InsufficientStockError
        done.send("insufficient")
      rescue ex
        done.send("error:#{ex.message}")
      end
    end

    outcomes = [done.receive, done.receive].sort
    outcomes.should eq(["insufficient", "ok"])

    firme = ReservationQuery.new.resource_id(fx[:resource].id).status("firme").results
    firme.size.should eq(1)
    firme.first.quantity.should eq(8.0)
    firme.first.lot_id.should eq(fx[:lot].id)
  end
end
