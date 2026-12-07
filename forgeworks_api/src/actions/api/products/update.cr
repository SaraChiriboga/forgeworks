class Api::Products::Update < ApiAction
  before require_workshop
  put "/api/products/:product_id" do
    product = ProductQuery.new
      .id(product_id)
      .workshop_id(current_workshop.id)
      .first?

    if product
      SaveProduct.update(product, params) do |operation, updated_product|
        if updated_product
          loaded_product = ProductQuery.preload_product_versions(updated_product)
          json ProductSerializer.new(loaded_product)
        else
          json({ message: "error de validacion al actualizar producto", errors: operation.errors }, status: 422)
        end
      end
    else
      json({message: "producto no encontrado o no pertenece a tu taller"}, status: 404)
    end
  end
end
