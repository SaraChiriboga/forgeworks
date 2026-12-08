class ProductionStage < BaseModel
  table do
    belongs_to product_version : ProductVersion
    belongs_to capacity_resource : Resource?
    column name : String
    column hours_expr : String
    column wait_hours_expr : String = "0"
    column sort_order : Int32 = 0
  end
end
