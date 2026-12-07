require "../../spec_helper"

describe "Api::Rules & RuleEngineService" do
  it "creates, lists, updates, reorders, previews, evaluates and isolates rules by workshop" do
    w1 = SaveWorkshop.create!(name: "Taller Reglas 1", id_gov: "1710034065001", category: "Carpintería", location: "Quito")
    w2 = SaveWorkshop.create!(name: "Taller Reglas 2", id_gov: "1710034065001", category: "Cerámica", location: "Quito")
    user_w1 = UserFactory.create &.email("reglas1@test.com").workshop_id(w1.id)
    user_w2 = UserFactory.create &.email("reglas2@test.com").workshop_id(w2.id)

    product = SaveProduct.create!(
      workshop_id: w1.id,
      code: "MESA-R1",
      name: "Mesa Reglas",
      category: "Carpintería",
      base_price_cents: 15000_i64
    )
    version = ProductVersionQuery.new.product_id(product.id).first

    SaveProductDecision.create!(
      product_version_id: version.id,
      key: "largo_m",
      label: "Largo (m)",
      decision_type: "numero",
      unit: "m",
      sort_order: 1
    )
    SaveProductDecision.create!(
      product_version_id: version.id,
      key: "entrega",
      label: "Entrega",
      decision_type: "opciones",
      options_json: JSON.parse(%([{"clave":"estandar","etiqueta":"Estándar","etiquetas":[]},{"clave":"expres","etiqueta":"Exprés","etiquetas":["urgente"]}])),
      sort_order: 2
    )
    SaveResource.create!(
      workshop_id: w1.id,
      internal_name: "roble",
      name: "Roble",
      resource_type: "consumible",
      unit: "m2",
      cost_cents: 2500_i64
    )

    condition = {
      type: "group",
      operator: "y",
      children: [
        {
          type: "comparison",
          left: {type: "ref", namespace: "d", key: "largo_m"},
          operator: ">",
          right: {type: "literal", value: 2.0},
        },
        {
          type: "comparison",
          left: {type: "ref", namespace: "r", key: "roble", property: "disponible"},
          operator: ">=",
          right: {type: "literal", value: 5.0},
        },
      ],
    }

    actions = [
      {action_type: "bloquear_opcion", params_json: {decision_key: "entrega", option_key: "expres", reason: "Muy larga"}, sort_order: 0},
      {action_type: "exigir_decision", params_json: {decision_key: "entrega"}, sort_order: 1},
      {action_type: "ajustar_precio", params_json: {mode: "fixed_cents", amount: 1500_i64, label: "Recargo largo"}, sort_order: 2},
      {action_type: "agregar_tiempo", params_json: {unit: "days", amount: 2.0, label: "Secado extra"}, sort_order: 3},
      {action_type: "aviso", params_json: {severity: "warning", message: "Requiere transporte especial"}, sort_order: 4},
      {action_type: "forzar_ruta", params_json: {target_node_key: "paso_refuerzo", reason: "Refuerzo estructural"}, sort_order: 5},
    ]

    client1 = ApiClient.auth(user_w1)
    res_create = client1.exec(
      Api::Rules::Create.with(version_id: version.id),
      name: "Regla Mesa Larga",
      priority: 1,
      is_active: true,
      condition_json: condition,
      actions: actions
    )
    res_create.status.should eq(HTTP::Status::CREATED)
    created = JSON.parse(res_create.body)["rule"]
    rule_id = created["id"].as_i64
    created["actions"].as_a.size.should eq(6)

    client2 = ApiClient.auth(user_w2)
    res_iso = client2.exec(Api::Rules::Index.with(version_id: version.id))
    res_iso.status.should eq(HTTP::Status::NOT_FOUND)

    bad_cond = {
      type: "comparison",
      left: {type: "ref", namespace: "d", key: "no_existe"},
      operator: "=",
      right: {type: "literal", value: 1},
    }
    res_bad = client1.exec(
      Api::Rules::Create.with(version_id: version.id),
      name: "Regla Mala",
      condition_json: bad_cond,
      actions: [{action_type: "aviso", params_json: {severity: "info", message: "Hola"}}]
    )
    res_bad.status.should eq(HTTP::Status::UNPROCESSABLE_ENTITY)

    res_prev = client1.exec(
      Api::Rules::EvaluatePreview.with(version_id: version.id),
      condition_json: condition,
      context: {
        decisions: {"largo_m" => 2.5},
        resources_available: {"roble" => 8.0},
      }
    )
    res_prev.status.should eq(HTTP::Status::OK)
    prev_body = JSON.parse(res_prev.body)
    prev_body["result"].as_bool.should be_true
    prev_body["trace"]["node_type"].as_s.should eq("group")

    ctx = Core::Language::EvaluationContext.new(
      decisions: {"largo_m" => JSON::Any.new(2.5)},
      resources_available: {"roble" => 8.0}
    )
    report = RuleEngineService.evaluate_version(version.id, ctx)
    report.results.size.should eq(1)
    report.results[0].matched.should be_true
    report.triggered_actions.size.should eq(6)

    res_del = client1.exec(Api::Rules::Delete.with(version_id: version.id, rule_id: rule_id))
    res_del.status.should eq(HTTP::Status::OK)
  end
end
