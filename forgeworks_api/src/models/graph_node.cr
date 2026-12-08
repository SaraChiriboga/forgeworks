class GraphNode < BaseModel
  NODE_TYPES = ["inicio", "paso", "bifurcacion", "cotizacion", "produccion", "fin"]

  table do
    belongs_to product_version : ProductVersion
    column node_type : String
    column title : String
    column decision_ids_json : JSON::Any = JSON::Any.new([] of JSON::Any)
    column stage_id : Int64?
    column config_json : JSON::Any = JSON::Any.new({} of String => JSON::Any)
    column pos_x : Float64 = 0.0
    column pos_y : Float64 = 0.0
  end

  def decision_ids : Array(Int64)
    decision_ids_json.as_a?.try(&.compact_map(&.as_i64?)) || [] of Int64
  end
end
