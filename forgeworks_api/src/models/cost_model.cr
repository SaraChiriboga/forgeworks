class CostModel < BaseModel
  BREAKDOWN_VISIBILITIES = ["hidden", "summary", "detailed"]

  table do
    belongs_to product_version : ProductVersion
    column components_json : JSON::Any = JSON::Any.new({} of String => JSON::Any)
    column margin_min_bp : Int32 = 1500
    column margin_target_bp : Int32 = 3000
    column craft_premium_cents : Int64 = 0_i64
    column range_band_bp : Int32 = 1000
    column rounding_step_cents : Int64 = 100_i64
    column breakdown_visibility : String = "summary"
  end
end
