class ProductDecision < BaseModel
  table do
    belongs_to product_version : ProductVersion
    column key : String
    column label : String
    column decision_type : String
    column unit : String?
    column required : Bool = true
    column options_json : JSON::Any?
    column validation_rules : JSON::Any?
    column sort_order : Int32 = 0
  end

  def required? : Bool
    required
  end
end
