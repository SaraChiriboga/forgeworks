class TestCase < BaseModel
  table do
    belongs_to product_version : ProductVersion
    column name : String
    column inputs_json : JSON::Any = JSON::Any.new({} of String => JSON::Any)
    column resource_overrides_json : JSON::Any = JSON::Any.new({} of String => JSON::Any)
  end
end
