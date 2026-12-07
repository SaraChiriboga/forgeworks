class Api::ProductDecisions::Index < ApiAction
  before require_workshop

  get "/api/product_versions/:product_version_id/decisions" do
    version = ProductVersionQuery.new.id(product_version_id).first?
    unless version && ProductQuery.new.id(version.product_id).workshop_id(current_workshop.id).any?
      return json({message: "versión de producto no encontrada o no pertenece a tu taller"}, status: 404)
    end

    decisions = ProductDecisionQuery.new
      .product_version_id(version.id)
      .sort_order.asc_order
      .id.asc_order

    json ProductDecisionSerializer.for_collection(decisions)
  end
end
