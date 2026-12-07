class Api::Products::Show < ApiAction
  before require_workshop

  get "/api/products/:product_id" do
    product = ProductQuery.new
      .id(product_id)
      .workshop_id(current_workshop.id)
      .preload_product_versions
      .first?

    if product
      json ProductSerializer.new(product)
    else
      json({message: "producto no encontrado o no pertenece a tu taller"}, status: 404)
    end
  end
end