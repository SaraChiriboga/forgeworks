class GraphEdge < BaseModel
  table do
    belongs_to product_version : ProductVersion
    column source_node_id : Int64
    column target_node_id : Int64
    column label : String?
    column condition_json : JSON::Any?
    column priority : Int32 = 10
    column is_default : Bool = false
  end
end
