class Api::Rules::Reorder < ApiAction
  before require_workshop

  put "/api/product_versions/:version_id/rules/reorder" do
    version = ProductVersionQuery.new.id(version_id.to_i64).first?
    unless version && ProductQuery.new.id(version.product_id).workshop_id(current_workshop.id).any?
      return json({error: "Versión de producto no encontrada"}, status: 404)
    end
    return json({error: "Solo se pueden reordenar reglas en versiones en borrador"}, status: 422) unless version.draft?

    ids = params.from_json["rule_ids"]?.try(&.as_a?).try(&.compact_map(&.as_i64?))
    return json({error: "rule_ids es requerido"}, status: 422) if ids.nil? || ids.empty?

    ids.each_with_index do |rid, idx|
      if rule = RuleQuery.new.id(rid).product_version_id(version.id).first?
        SaveRule.update!(rule, priority: idx + 1, workshop_id: current_workshop.id)
      end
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
