class Api::ProductDecisions::Update < ApiAction
  before require_workshop

  put "/api/product_decisions/:decision_id" do
    decision = ProductDecisionQuery.new.id(decision_id).first?
    unless decision
      return json({message: "decisión no encontrada"}, status: 404)
    end

    version = ProductVersionQuery.new.id(decision.product_version_id).first?
    unless version && ProductQuery.new.id(version.product_id).workshop_id(current_workshop.id).any?
      return json({message: "decisión no encontrada o no pertenece a tu taller"}, status: 404)
    end

    unless version.draft?
      return json({message: "no se pueden modificar decisiones en una versión publicada"}, status: 422)
    end

    raw = params.from_json["product_decision"]?
    opts_json = raw && raw.as_h?.try(&.has_key?("options_json")) ? raw["options_json"] : decision.options_json
    val_rules = raw && raw.as_h?.try(&.has_key?("validation_rules")) ? raw["validation_rules"] : decision.validation_rules

    SaveProductDecision.update(
      decision,
      params,
      options_json: opts_json,
      validation_rules: val_rules
    ) do |operation, updated|
      if operation.saved?
        json ProductDecisionSerializer.new(updated)
      else
        json({message: "error de validación al actualizar decisión", errors: operation.errors}, status: 422)
      end
    end
  end
end
