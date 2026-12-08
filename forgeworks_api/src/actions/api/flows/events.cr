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

    accept_hdr = request.headers["Accept"]? || ""
    wants_stream = accept_hdr.includes?("text/event-stream") || params.get?(:stream) == "true"

    if wants_stream
      return stream_sse(instance.id)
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

  private def stream_sse(inst_id : Int64)
    response.status_code = 200
    response.content_type = "text/event-stream"
    response.headers["Cache-Control"] = "no-cache"
    response.headers["Connection"] = "keep-alive"
    response.headers["X-Accel-Buffering"] = "no"

    ch = SseBroker.subscribe(inst_id)
    begin
      response << ": connected\n\n"
      response.flush

      loop do
        select
        when msg = ch.receive?
          break if msg.nil?
          response << "event: #{msg.event}\n"
          response << "data: #{msg.data}\n\n"
          response.flush
        when timeout(25.seconds)
          response << ": keep-alive\n\n"
          response.flush
        end
      end
    rescue IO::Error
      # Cliente desconectado limpiamente
    ensure
      SseBroker.unsubscribe(inst_id, ch)
    end

    Lucky::TextResponse.new(context, content_type: "text/event-stream", body: "", status: 200)
  end
end
