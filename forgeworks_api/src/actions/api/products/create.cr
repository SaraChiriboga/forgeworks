class Api::Products::Create < ApiAction                           
  before require_workshop

  post "/api/products" do 
    SaveProduct.create(params, workshop_id: current_workshop.id) do |operation, product|
      if product
        loaded_product = ProductQuery.preload_product_versions(product) 
        json ProductSerializer.new(loaded_product), status: 201   
      else                                                        
        json({ message: "error de validacion al crear producto", errors: operation.errors }, status: 422) 
      end                                                
    end             
  end   
end