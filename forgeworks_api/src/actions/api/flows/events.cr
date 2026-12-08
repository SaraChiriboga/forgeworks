class Api::Flows::Events < ApiAction
  get "/api/flows/:instance_id/events" do
    instance = InstanceQuery.new.id(instance_id.to_i64).first?
    unless instance
      return json({ message: "Encargo no encontrado" }, status: 404)
    end

    allowed = instance.client_id == current_user.id ||
              (current_user.workshop_id != nil && current_user.workshop_id == instance.workshop_id)
    unless allowed
      return json({ message: "No tienes permiso para ver el historial de este encargo." }, status: 403)
    end

    events = InstanceEventQuery.new
      .instance_id(instance.id)
      .created_at.asc_order
      .id.asc_order
      .results
      .map do |ev|
        {
          id:           ev.id,
          instance_id:  ev.instance_id,
          event_type:   ev.event_type,
          from_node_id: ev.from_node_id,
          to_node_id:   ev.to_node_id,
          payload_json: ev.payload_json,
          trace_json:   ev.trace_json,
          created_at:   ev.created_at,
        }
      end

    json({ events: events })
  end
end
