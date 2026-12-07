require "../../spec_helper"

describe "Api::ProductDecisions" do
  it "permite crear, listar, actualizar, reordenar y eliminar decisiones tipadas con etiquetas" do
    w1 = SaveWorkshop.create!(name: "Taller Uno", id_gov: "1710034065001", category: "Carpintería", location: "Quito")
    w2 = SaveWorkshop.create!(name: "Taller Dos", id_gov: "1710034065001", category: "Floristería", location: "Quito")
    user_w1 = UserFactory.create &.email("dec1@test.com").workshop_id(w1.id)
    user_w2 = UserFactory.create &.email("dec2@test.com").workshop_id(w2.id)

    product = SaveProduct.create!(
      workshop_id: w1.id,
      name: "Mesa Roble",
      code: "MESA-DEC-1",
      category: "Mobiliario",
      base_price_cents: 25000_i64
    )
    version = ProductVersionQuery.new.product_id(product.id).first

    # 1. Crear decisión tipo opciones con etiquetas
    res_opt = ApiClient.auth(user_w1).exec(
      Api::ProductDecisions::Create.with(version.id),
      product_decision: {
        key:           "acabado",
        label:         "Tipo de acabado",
        decision_type: "opciones",
        required:      true,
        options_json:  [
          {clave: "manual", etiqueta: "Acabado Manual", etiquetas: ["artesanal", "premium"]},
          {clave: "barniz", etiqueta: "Barniz Mate", etiquetas: ["exterior"]},
        ],
      }
    )
    res_opt.status_code.should eq(201)
    dec1_id = JSON.parse(res_opt.body)["id"].as_i64

    # 2. Rechazar clave duplicada en la misma versión
    res_dup = ApiClient.auth(user_w1).exec(
      Api::ProductDecisions::Create.with(version.id),
      product_decision: {
        key:           "acabado",
        label:         "Duplicada",
        decision_type: "texto",
      }
    )
    res_dup.status_code.should eq(422)

    # 3. Crear decisión tipo numero con unidad
    res_num = ApiClient.auth(user_w1).exec(
      Api::ProductDecisions::Create.with(version.id),
      product_decision: {
        key:              "largo_m",
        label:            "Largo de la mesa",
        decision_type:    "numero",
        unit:             "m",
        validation_rules: {min: 1.0, max: 4.0, step: 0.1},
      }
    )
    res_num.status_code.should eq(201)
    dec2_id = JSON.parse(res_num.body)["id"].as_i64

    # 4. Aislamiento por taller (Taller 2 recibe 404)
    ApiClient.auth(user_w2).exec(Api::ProductDecisions::Index.with(version.id)).status_code.should eq(404)

    # 5. Reordenar decisiones (dec2 primero, dec1 segundo)
    res_reorder = ApiClient.auth(user_w1).exec(
      Api::ProductDecisions::Reorder.with(version.id),
      ordered_ids: [dec2_id, dec1_id]
    )
    res_reorder.status_code.should eq(200)
    reordered = JSON.parse(res_reorder.body).as_a
    reordered[0]["id"].as_i64.should eq(dec2_id)
    reordered[1]["id"].as_i64.should eq(dec1_id)

    # 6. Actualizar decisión
    res_upd = ApiClient.auth(user_w1).exec(
      Api::ProductDecisions::Update.with(dec2_id),
      product_decision: {label: "Largo total (metros)"}
    )
    res_upd.status_code.should eq(200)
    JSON.parse(res_upd.body)["label"].as_s.should eq("Largo total (metros)")

    # 7. Eliminar decisión en borrador
    res_del = ApiClient.auth(user_w1).exec(Api::ProductDecisions::Delete.with(dec2_id))
    res_del.status_code.should eq(200)

    # 8. Bloquear cambios si la versión está publicada
    SaveProductVersion.update!(version, status: "published")
    res_pub = ApiClient.auth(user_w1).exec(
      Api::ProductDecisions::Update.with(dec1_id),
      product_decision: {label: "Intento en publicada"}
    )
    res_pub.status_code.should eq(422)
  end
end
