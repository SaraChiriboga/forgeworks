class Api::Rules::Update < ApiAction
  before require_workshop

  put "/api/product_versions/:version_id/rules/:rule_id" do
    version = ProductVersionQuery.new.id(version_id.to_i64).first?
    unless version && ProductQuery.new.id(version.product_id).workshop_id(current_workshop.id).any?
      return json({error: "Versión de producto no encontrada"}, status: 404)
    end

    rule = RuleQuery.new.id(rule_id.to_i64).product_version_id(version.id).first?
    return json({error: "Regla no encontrada"}, status: 404) if rule.nil?

    body = params.from_json
    name_val = body["name"]?.try(&.as_s?) || rule.name
    priority_val = body["priority"]?.try(&.as_i?) || rule.priority
    active_val = body["is_active"]?.try(&.as_bool?)
    active_val = rule.is_active if active_val.nil?
    cond_json = body["condition_json"]? || rule.condition_json
    actions_arr = body["actions"]?.try(&.as_a?)

    SaveRule.update(
      rule,
      workshop_id: current_workshop.id,
      name: name_val,
      priority: priority_val,
      is_active: active_val,
      condition_json: cond_json,
      actions_payload: actions_arr
    ) do |operation, updated|
      if operation.saved?
        json({rule: RuleSerializer.new(updated).render})
      else
        json({errors: operation.errors}, status: 422)
      end
    end
  end
end
