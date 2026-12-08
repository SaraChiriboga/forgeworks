class InstanceEvent < BaseModel
  # Tabla estrictamente append-only: no se permiten operaciones de modificación ni eliminación.
  VALID_TYPES = [
    "iniciado",
    "avanzado",
    "paso_invalidado",
    "cotizado",
    "reencaminado",
    "en_produccion",
    "completado",
    "cancelado",
  ]

  table :instance_events do
    belongs_to instance : Instance

    column event_type : String
    column from_node_id : Int64?
    column to_node_id : Int64?
    column payload_json : JSON::Any
    column trace_json : JSON::Any
  end
end
