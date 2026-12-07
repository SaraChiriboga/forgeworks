class Rule < BaseModel
  table do
    belongs_to product_version : ProductVersion
    column name : String
    column priority : Int32 = 1
    column condition_json : JSON::Any
    column is_active : Bool = true
    has_many rule_actions : RuleAction
  end
end
