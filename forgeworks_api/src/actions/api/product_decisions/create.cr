class Api::ProductDecisions::Create < ApiAction
  before require_workshop

  post "/api/product_versions/:product_version_id/decisions" do
    version = ProductVersionQuery.new.id(product_version_id).first?
    unless version && ProductQuery.new.id(version.product_id).workshop_id(current_workshop.id).any?
      return json({message: "versión de producto no encontrada o no pertenece a tu taller"}, status: 404)
    end

    next_order = ProductDecisionQuery.new.product_version_id(version.id).select_count.to_i32
    raw = params.from_json["product_decision"]?
    opts_json = raw.try(&.["options_json"]?)
    val_rules = raw.try(&.["validation_rules"]?)

    SaveProductDecision.create(
      params,
      product_version_id: version.id,
      sort_order: next_order,
      options_json: opts_json,
      validation_rules: val_rules
    ) do |operation, decision|
      if decision
        json ProductDecisionSerializer.new(decision), status: 201
      else
        json({message: "error de validación al crear decisión", errors: operation.errors}, status: 422)
      end
    end
  end
end
