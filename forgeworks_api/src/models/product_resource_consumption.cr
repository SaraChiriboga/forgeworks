class ProductResourceConsumption < BaseModel
  table do
    belongs_to product_version : ProductVersion
    belongs_to resource : Resource
    column expression : String
    column description : String?
  end
end
