class Api::Products::Delete < ApiAction
  before require_workshop
  param hard : String?

  delete "/api/products/:product_id" do
    product = ProductQuery.new.id(product_id).workshop_id(current_workshop.id).first?

    unless product
      return json({message: "producto no encontrado o no pertenece a tu taller"}, status: 404)
    end

    if hard == "true"
      if product.active?
        return json({message: "debes desactivar el producto antes de eliminarlo definitivamente"}, status: 422)
      end

      if ProductVersionQuery.new.product_id(product.id).status("published").any?
        return json({message: "no se puede eliminar definitivamente un producto con versiones publicadas"}, status: 422)
      end

      DeleteProduct.delete!(product)
      json({message: "producto eliminado definitivamente"})
    else
      SaveProduct.update!(product, is_active: false)
      json({message: "producto desactivado correctamente"})
    end
  end
end
