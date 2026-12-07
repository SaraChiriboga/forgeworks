require "../../spec_helper" # Carga la configuración de pruebas y el ApiClient

describe "Api::Products" do # Agrupa las pruebas HTTP de integración para /api/products
  it "permite crear, listar, consultar, actualizar y desactivar productos con aislamiento por taller" do # Flujo CRUD completo + aislamiento
    w1 = SaveWorkshop.create!(name: "Taller Uno", id_gov: "1710034065001", category: "Carpintería", location: "Quito") # Taller 1
    w2 = SaveWorkshop.create!(name: "Taller Dos", id_gov: "1710034065001", category: "Floristería", location: "Quito") # Taller 2

    user_w1 = UserFactory.create &.email("vendedor1@test.com").workshop_id(w1.id) # Vendedor del Taller 1
    user_w2 = UserFactory.create &.email("vendedor2@test.com").workshop_id(w2.id) # Vendedor del Taller 2

    # 1. CREATE: Crear producto en Taller 1
    create_res = ApiClient.auth(user_w1).exec( # Envía POST autenticado como vendedor 1
      Api::Products::Create,
      product: {
        name:             "Mesa Comedor",
        code:             "MESA-100",
        category:         "Mobiliario",
        description:      "Mesa a medida",
        base_price_cents: 34000,
      }
    )

    create_res.status_code.should eq(201) # Debe responder 201 Created
    created_json = JSON.parse(create_res.body) # Parsea la respuesta JSON
    product_id = created_json["id"].as_i64 # Guarda el ID del producto creado
    created_json["code"].as_s.should eq("MESA-100") # Verifica el código
    created_json["status"].as_s.should eq("draft") # Verifica que inicia en borrador
    created_json["versions_count"].as_i.should eq(1) # Verifica que incluye la v1 recién creada

    # 2. INDEX: Taller 1 ve su producto, Taller 2 NO lo ve
    index_w1 = ApiClient.auth(user_w1).exec(Api::Products::Index) # GET /api/products como Taller 1
    index_w1.status_code.should eq(200) # Debe responder 200 OK
    JSON.parse(index_w1.body).as_a.size.should eq(1) # Taller 1 ve 1 producto

    index_w2 = ApiClient.auth(user_w2).exec(Api::Products::Index) # GET /api/products como Taller 2
    index_w2.status_code.should eq(200) # Debe responder 200 OK
    JSON.parse(index_w2.body).as_a.size.should eq(0) # Taller 2 ve 0 productos (aislamiento estricto)

    # 3. SHOW: Taller 2 recibe 404 al intentar ver el producto de Taller 1
    show_w2 = ApiClient.auth(user_w2).exec(Api::Products::Show.with(product_id)) # GET /api/products/:id desde Taller 2
    show_w2.status_code.should eq(404) # Debe responder 404 Not Found

    # 4. UPDATE: Taller 1 actualiza el nombre del producto
    update_res = ApiClient.auth(user_w1).exec( # Envía PUT autenticado como Taller 1
      Api::Products::Update.with(product_id),
      product: {name: "Mesa Comedor Ébano"}
    )
    update_res.status_code.should eq(200) # Debe responder 200 OK
    JSON.parse(update_res.body)["name"].as_s.should eq("Mesa Comedor Ébano") # Verifica el nombre actualizado

    # 5. HARD DELETE bloqueado mientras el producto está activo
    hard_while_active = ApiClient.auth(user_w1).exec(Api::Products::Delete.with(product_id, hard: "true"))
    hard_while_active.status_code.should eq(422)

    # 6. DELETE lógico: desactiva el producto
    delete_res = ApiClient.auth(user_w1).exec(Api::Products::Delete.with(product_id))
    delete_res.status_code.should eq(200)

    index_after_delete = ApiClient.auth(user_w1).exec(Api::Products::Index)
    JSON.parse(index_after_delete.body).as_a.size.should eq(0)

    # 7. INDEX con include_inactive=true sí lo devuelve
    index_with_inactive = ApiClient.auth(user_w1).exec(Api::Products::Index.with(include_inactive: "true"))
    index_with_inactive.status_code.should eq(200)
    JSON.parse(index_with_inactive.body).as_a.size.should eq(1)

    # 8. REACTIVAR producto con PUT is_active: true y volver a desactivar
    reactivate_res = ApiClient.auth(user_w1).exec(
      Api::Products::Update.with(product_id),
      product: {is_active: true}
    )
    reactivate_res.status_code.should eq(200)
    JSON.parse(reactivate_res.body)["is_active"].as_bool.should be_true

    ApiClient.auth(user_w1).exec(Api::Products::Delete.with(product_id)).status_code.should eq(200)

    # 9. HARD DELETE definitivo cuando ya está inactivo y en borrador
    hard_delete_res = ApiClient.auth(user_w1).exec(Api::Products::Delete.with(product_id, hard: "true"))
    hard_delete_res.status_code.should eq(200)

    ProductQuery.new.id(product_id).first?.should be_nil
  end
end
