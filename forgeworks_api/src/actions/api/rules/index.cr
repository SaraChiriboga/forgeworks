class Api::Rules::Index < ApiAction
  before require_workshop

  get "/api/product_versions/:version_id/rules" do
    version = ProductVersionQuery.new.id(version_id.to_i64).first?
    unless version && ProductQuery.new.id(version.product_id).workshop_id(current_workshop.id).any?
      return json({error: "Versión de producto no encontrada"}, status: 404)
    end

    rules = RuleQuery.new
      .product_version_id(version.id)
      .priority.asc_order
      .id.asc_order
      .preload_rule_actions
      .results

    json({
      rules: rules.map { |r| RuleSerializer.new(r, r.rule_actions.sort_by(&.sort_order)).render },
    })
  end
end
