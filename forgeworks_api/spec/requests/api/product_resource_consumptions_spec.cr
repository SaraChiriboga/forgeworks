require "../../spec_helper"

describe "Api::ProductResourceConsumptions" do
  it "asocia consumibles y recursos de capacidad con expresiones seguras y aislamiento por taller" do
    w1 = SaveWorkshop.create!(name: "Taller Cons 1", id_gov: "1710034065001", category: "Carpintería", location: "Quito")
    w2 = SaveWorkshop.create!(name: "Taller Cons 2", id_gov: "1710034065001", category: "Cerámica", location: "Quito")
    user_w1 = UserFactory.create &.email("cons1@test.com").workshop_id(w1.id)
    user_w2 = UserFactory.create &.email("cons2@test.com").workshop_id(w2.id)

    wood = SaveResource.create!(
      workshop_id: w1.id,
      name: "Madera Roble",
      internal_name: "roble_cons_1",
      resource_type: "consumible",
      unit: "m2",
      cost_cents: 4500_i64
    )
    hours = SaveResource.create!(
      workshop_id: w1.id,
      name: "Horas Carpintero",
      internal_name: "horas_carp_1",
      resource_type: "capacidad",
      unit: "horas",
      cost_cents: 1800_i64,
      capacity_per_week: 40.0
    )
    other_workshop_res = SaveResource.create!(
      workshop_id: w2.id,
      name: "Arcilla Roja",
      internal_name: "arcilla_cons_2",
      resource_type: "consumible",
      unit: "kg",
      cost_cents: 600_i64
    )

    product = SaveProduct.create!(
      workshop_id: w1.id,
      name: "Mesa Comedor",
      code: "MESA-CONS-1",
      category: "Mobiliario",
      base_price_cents: 40000_i64
    )
    version = ProductVersionQuery.new.product_id(product.id).first

    var_area = SaveProductVariable.create!(
      product_version_id: version.id,
      key: "area",
      expression: "d.largo * d.ancho"
    )

    # 1. Crear consumo de consumible usando v.area
    res_c1 = ApiClient.auth(user_w1).exec(
      Api::ProductResourceConsumptions::Create.with(version.id),
      product_resource_consumption: {
        resource_id: wood.id,
        expression:  "v.area * 1.15",
        description: "Tablero principal con 15% de merma",
      }
    )
    res_c1.status_code.should eq(201)
    c1_json = JSON.parse(res_c1.body)
    c1_id = c1_json["id"].as_i64
    c1_json["resource_name"].as_s.should eq("Madera Roble")
    c1_json["resource_type"].as_s.should eq("consumible")
    c1_json["dependencies"].as_a.map(&.as_s).should eq(["area"])

    # 2. Crear consumo de capacidad usando d.* y v.*
    res_c2 = ApiClient.auth(user_w1).exec(
      Api::ProductResourceConsumptions::Create.with(version.id),
      product_resource_consumption: {
        resource_id: hours.id,
        expression:  "ceil(v.area * 2 + d.acabado_extra)",
        description: "Tiempo estimado de mano de obra",
      }
    )
    res_c2.status_code.should eq(201)
    c2_json = JSON.parse(res_c2.body)
    c2_id = c2_json["id"].as_i64
    c2_json["resource_type"].as_s.should eq("capacidad")
    c2_json["decision_refs"].as_a.map(&.as_s).should eq(["acabado_extra"])

    # 3. Rechazar recurso de otro taller
    res_cross = ApiClient.auth(user_w1).exec(
      Api::ProductResourceConsumptions::Create.with(version.id),
      product_resource_consumption: {
        resource_id: other_workshop_res.id,
        expression:  "2",
      }
    )
    res_cross.status_code.should eq(422)

    # 4. Rechazar expresion negativa constante, sintaxis rota, variable inexistente y c.precio
    ApiClient.auth(user_w1).exec(
      Api::ProductResourceConsumptions::Create.with(version.id),
      product_resource_consumption: {resource_id: wood.id, expression: "-5"}
    ).status_code.should eq(422)

    ApiClient.auth(user_w1).exec(
      Api::ProductResourceConsumptions::Create.with(version.id),
      product_resource_consumption: {resource_id: wood.id, expression: "v.area + * 2"}
    ).status_code.should eq(422)

    ApiClient.auth(user_w1).exec(
      Api::ProductResourceConsumptions::Create.with(version.id),
      product_resource_consumption: {resource_id: wood.id, expression: "v.inexistente * 2"}
    ).status_code.should eq(422)

    ApiClient.auth(user_w1).exec(
      Api::ProductResourceConsumptions::Create.with(version.id),
      product_resource_consumption: {resource_id: wood.id, expression: "c.precio * 0.1"}
    ).status_code.should eq(422)

    # 5. No permitir borrar v.area mientras un consumo la referencia
    ApiClient.auth(user_w1).exec(Api::ProductVariables::Delete.with(var_area.id)).status_code.should eq(422)

    # 6. Listar consumos y aislar por taller
    res_list = ApiClient.auth(user_w1).exec(Api::ProductResourceConsumptions::Index.with(version.id))
    res_list.status_code.should eq(200)
    JSON.parse(res_list.body).as_a.size.should eq(2)
    ApiClient.auth(user_w2).exec(Api::ProductResourceConsumptions::Index.with(version.id)).status_code.should eq(404)

    # 7. Actualizar y eliminar consumo
    res_upd = ApiClient.auth(user_w1).exec(
      Api::ProductResourceConsumptions::Update.with(c2_id),
      product_resource_consumption: {expression: "ceil(d.largo * 3)"}
    )
    res_upd.status_code.should eq(200)
    JSON.parse(res_upd.body)["expression"].as_s.should eq("ceil(d.largo * 3)")

    ApiClient.auth(user_w1).exec(Api::ProductResourceConsumptions::Delete.with(c1_id)).status_code.should eq(200)

    # Ahora si se puede borrar v.area porque ya nadie la usa
    ApiClient.auth(user_w1).exec(Api::ProductVariables::Delete.with(var_area.id)).status_code.should eq(200)

    # 8. Bloquear cambios en version publicada
    SaveProductVersion.update!(version, status: "published")
    ApiClient.auth(user_w1).exec(
      Api::ProductResourceConsumptions::Update.with(c2_id),
      product_resource_consumption: {expression: "10"}
    ).status_code.should eq(422)
    ApiClient.auth(user_w1).exec(Api::ProductResourceConsumptions::Delete.with(c2_id)).status_code.should eq(422)
  end
end
