class ProductVariable < BaseModel
  table do
    belongs_to product_version : ProductVersion
    column key : String
    column expression : String
    column description : String?
    column eval_order : Int32 = 0
  end
end
