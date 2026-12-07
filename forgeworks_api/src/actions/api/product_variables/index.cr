class Api::ProductVariables::Index < ApiAction
  before require_workshop

  get "/api/product_versions/:product_version_id/variables" do
    version = ProductVersionQuery.new.id(product_version_id).first?
    unless version && ProductQuery.new.id(version.product_id).workshop_id(current_workshop.id).any?
      return json({message: "versión de producto no encontrada o no pertenece a tu taller"}, status: 404)
    end

    variables = ProductVariableQuery.new
      .product_version_id(version.id)
      .eval_order.asc_order
      .key.asc_order

    json ProductVariableSerializer.for_collection(variables)
  end
end
