class Api::Rules::Delete < ApiAction
  before require_workshop

  delete "/api/product_versions/:version_id/rules/:rule_id" do
    version = ProductVersionQuery.new.id(version_id.to_i64).first?
    unless version && ProductQuery.new.id(version.product_id).workshop_id(current_workshop.id).any?
      return json({error: "Versión de producto no encontrada"}, status: 404)
    end
    return json({error: "Solo se pueden eliminar reglas en versiones en borrador"}, status: 422) unless version.draft?

    rule = RuleQuery.new.id(rule_id.to_i64).product_version_id(version.id).first?
    return json({error: "Regla no encontrada"}, status: 404) if rule.nil?

    rule.delete
    json({deleted: true})
  end
end
