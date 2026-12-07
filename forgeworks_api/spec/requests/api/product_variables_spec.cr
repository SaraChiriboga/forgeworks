require "../../spec_helper"

describe "Api::ProductVariables" do
  it "gestiona variables derivadas con orden topologico, deteccion de ciclos y validacion sintactica" do
    w1 = SaveWorkshop.create!(name: "Taller Var Uno", id_gov: "1710034065001", category: "Carpintería", location: "Quito")
    w2 = SaveWorkshop.create!(name: "Taller Var Dos", id_gov: "1710034065001", category: "Cerámica", location: "Quito")
    user_w1 = UserFactory.create &.email("var1@test.com").workshop_id(w1.id)
    user_w2 = UserFactory.create &.email("var2@test.com").workshop_id(w2.id)

    product = SaveProduct.create!(
      workshop_id: w1.id,
      name: "Mesa Tallada",
      code: "MESA-VAR-1",
      category: "Mobiliario",
      base_price_cents: 35000_i64
    )
    version = ProductVersionQuery.new.product_id(product.id).first

    # 1. Crear variable base
    res_area = ApiClient.auth(user_w1).exec(
      Api::ProductVariables::Create.with(version.id),
      product_variable: {
        key:         "area",
        expression:  "d.largo * d.ancho",
        description: "Área útil de la superficie",
      }
    )
    res_area.status_code.should eq(201)
    area_json = JSON.parse(res_area.body)
    area_id = area_json["id"].as_i64
    area_json["eval_order"].as_i.should eq(0)
    area_json["decision_refs"].as_a.map(&.as_s).should eq(["largo", "ancho"])

    # 2. Crear variable dependiente de v.area
    res_vol = ApiClient.auth(user_w1).exec(
      Api::ProductVariables::Create.with(version.id),
      product_variable: {
        key:         "volumen",
        expression:  "v.area * d.espesor",
        description: "Volumen total de madera",
      }
    )
    res_vol.status_code.should eq(201)
    vol_json = JSON.parse(res_vol.body)
    vol_id = vol_json["id"].as_i64
    vol_json["eval_order"].as_i.should eq(1)
    vol_json["dependencies"].as_a.map(&.as_s).should eq(["area"])

    # 3. Rechazar referencia prohibida a c.precio
    res_forbidden = ApiClient.auth(user_w1).exec(
      Api::ProductVariables::Create.with(version.id),
      product_variable: {
        key:        "recargo",
        expression: "c.precio * 0.15",
      }
    )
    res_forbidden.status_code.should eq(422)

    # 4. Rechazar sintaxis invalida
    res_syntax = ApiClient.auth(user_w1).exec(
      Api::ProductVariables::Create.with(version.id),
      product_variable: {
        key:        "rota",
        expression: "d.largo + * 2",
      }
    )
    res_syntax.status_code.should eq(422)

    # 5. Rechazar variable inexistente
    res_unknown = ApiClient.auth(user_w1).exec(
      Api::ProductVariables::Create.with(version.id),
      product_variable: {
        key:        "invalida",
        expression: "v.fantasma * 2",
      }
    )
    res_unknown.status_code.should eq(422)

    # 6. Crear v.merma y hacer que v.area dependa de v.merma -> recalcula eval_order en cadena
    res_merma = ApiClient.auth(user_w1).exec(
      Api::ProductVariables::Create.with(version.id),
      product_variable: {
        key:        "merma",
        expression: "d.largo * 0.1",
      }
    )
    res_merma.status_code.should eq(201)
    merma_id = JSON.parse(res_merma.body)["id"].as_i64

    res_upd_area = ApiClient.auth(user_w1).exec(
      Api::ProductVariables::Update.with(area_id),
      product_variable: {
        expression: "d.largo * d.ancho + v.merma",
      }
    )
    res_upd_area.status_code.should eq(200)

    res_index = ApiClient.auth(user_w1).exec(Api::ProductVariables::Index.with(version.id))
    res_index.status_code.should eq(200)
    listed = JSON.parse(res_index.body).as_a
    listed.map { |v| v["key"].as_s }.should eq(["merma", "area", "volumen"])
    listed.map { |v| v["eval_order"].as_i }.should eq([0, 1, 2])

    # 7. Rechazar ciclo indirecto al actualizar v.merma -> v.volumen -> v.area -> v.merma
    res_cycle = ApiClient.auth(user_w1).exec(
      Api::ProductVariables::Update.with(merma_id),
      product_variable: {
        expression: "v.volumen * 0.05",
      }
    )
    res_cycle.status_code.should eq(422)

    # 8. Bloquear eliminacion de variable referenciada por otra
    res_del_used = ApiClient.auth(user_w1).exec(Api::ProductVariables::Delete.with(area_id))
    res_del_used.status_code.should eq(422)

    # 9. Aislamiento por taller (Taller 2 recibe 404)
    ApiClient.auth(user_w2).exec(Api::ProductVariables::Index.with(version.id)).status_code.should eq(404)

    # 10. Permitir eliminar hoja (volumen) y luego area
    ApiClient.auth(user_w1).exec(Api::ProductVariables::Delete.with(vol_id)).status_code.should eq(200)
    ApiClient.auth(user_w1).exec(Api::ProductVariables::Delete.with(area_id)).status_code.should eq(200)

    # 11. Bloquear cambios en version publicada
    SaveProductVersion.update!(version, status: "published")
    res_pub = ApiClient.auth(user_w1).exec(
      Api::ProductVariables::Update.with(merma_id),
      product_variable: {expression: "d.largo * 0.2"}
    )
    res_pub.status_code.should eq(422)
  end
end
