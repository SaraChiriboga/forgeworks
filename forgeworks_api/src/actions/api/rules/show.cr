class Api::Rules::Show < ApiAction
  before require_workshop

  get "/api/product_versions/:version_id/rules/:rule_id" do
    version = ProductVersionQuery.new.id(version_id.to_i64).first?
    unless version && ProductQuery.new.id(version.product_id).workshop_id(current_workshop.id).any?
      return json({error: "Versión de producto no encontrada"}, status: 404)
    end

    rule = RuleQuery.new
      .id(rule_id.to_i64)
      .product_version_id(version.id)
      .preload_rule_actions
      .first?
    return json({error: "Regla no encontrada"}, status: 404) if rule.nil?

    json({rule: RuleSerializer.new(rule, rule.rule_actions.sort_by(&.sort_order)).render})
  end
end
