class Api::Rules::Create < ApiAction
  before require_workshop

  post "/api/product_versions/:version_id/rules" do
    version = ProductVersionQuery.new.id(version_id.to_i64).first?
    unless version && ProductQuery.new.id(version.product_id).workshop_id(current_workshop.id).any?
      return json({error: "Versión de producto no encontrada"}, status: 404)
    end

    body = params.from_json
    cond_json = body["condition_json"]?
    return json({error: "condition_json es requerido"}, status: 422) if cond_json.nil?

    name_val = body["name"]?.try(&.as_s?) || ""
    active_val = body["is_active"]?.try(&.as_bool?)
    active_val = true if active_val.nil?
    actions_arr = body["actions"]?.try(&.as_a?)
    next_priority = body["priority"]?.try(&.as_i?) || (RuleQuery.new.product_version_id(version.id).select_count.to_i + 1)

    SaveRule.create(
      product_version_id: version.id,
      workshop_id: current_workshop.id,
      name: name_val,
      priority: next_priority,
      is_active: active_val,
      condition_json: cond_json,
      actions_payload: actions_arr
    ) do |operation, rule|
      if operation.saved? && rule
        json({rule: RuleSerializer.new(rule).render}, status: 201)
      else
        json({errors: operation.errors}, status: 422)
      end
    end
  end
end
