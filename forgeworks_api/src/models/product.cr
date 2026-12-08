class Product < BaseModel
  table do
    belongs_to workshop : Workshop
    has_many product_versions : ProductVersion
    column name : String
    column code : String
    column category : String
    column description : String?
    column base_price_cents : Int64
    column is_active : Bool = true
    column published_version_id : Int64?
  end

  def active? : Bool
    is_active
  end

  def base_price_dollars : Float64
  base_price_cents / 100.0
end
end
