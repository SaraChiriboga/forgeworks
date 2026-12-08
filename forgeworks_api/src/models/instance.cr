class Instance < BaseModel
  VALID_STATUSES = ["en_curso", "cotizado", "en_produccion", "cancelado", "completado"]

  table :instances do
    belongs_to workshop : Workshop
    belongs_to product_version : ProductVersion
    belongs_to client : User
    has_many instance_events : InstanceEvent
    has_many instance_resource_deps : InstanceResourceDep
    has_many quotes : Quote
    has_many reservations : Reservation

    column current_node_id : Int64?
    column context_json : JSON::Any
    column completed_steps_json : JSON::Any
    column status : String = "en_curso"
    column estimated_price_cents : Int64 = 0_i64
    column estimated_days : Int32 = 1
  end

  def active? : Bool
    status == "en_curso" || status == "cotizado" || status == "en_produccion"
  end
end
