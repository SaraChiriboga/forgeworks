# Operación estrictamente append-only para InstanceEvent.
# No existen operaciones de actualización ni eliminación en la aplicación.
class CreateInstanceEvent < InstanceEvent::SaveOperation
  permit_columns :instance_id,
    :event_type,
    :from_node_id,
    :to_node_id,
    :payload_json,
    :trace_json

  before_save do
    if record
      event_type.add_error("instance_events es estrictamente append-only y no puede modificarse")
    end
    validate_required instance_id, event_type
    validate_inclusion_of event_type, in: InstanceEvent::VALID_TYPES
  end
end
