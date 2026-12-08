class Api::Instances::Show < ApiAction
  get "/api/instances/:instance_id" do
    instance = InstanceQuery.new
      .id(instance_id.to_i64)
      .preload_workshop
      .preload_client
      .preload_product_version(ProductVersionQuery.new.preload_product)
      .preload_quotes
      .preload_reservations(ReservationQuery.new.preload_resource)
      .first?

    unless instance
      return json({ message: "Instancia no encontrada" }, status: 404)
    end

    allowed = instance.client_id == current_user.id ||
              (current_user.workshop_id != nil && current_user.workshop_id == instance.workshop_id)
    unless allowed
      return json({ message: "No tienes permiso para ver esta instancia." }, status: 403)
    end

    snapshot = SnapshotLoader.load(instance.product_version)
    events = InstanceEventQuery.new
      .instance_id(instance.id)
      .created_at.asc_order
      .id.asc_order
      .results

    # Calcular estado actual de cada etapa de producción a partir de los eventos 'avance_produccion'
    stage_states = {} of String => {status: String, notes: String?, updated_at: Time?}
    events.each do |ev|
      next unless ev.event_type == "avance_produccion"
      stage_name = ev.payload_json["stage_name"]?.try(&.as_s?)
      stage_status = ev.payload_json["stage_status"]?.try(&.as_s?)
      notes = ev.payload_json["notes"]?.try(&.as_s?)
      if stage_name && stage_status
        stage_states[stage_name] = {status: stage_status, notes: notes, updated_at: ev.created_at}
      end
    end

    production_stages = snapshot.stages.map_with_index do |st, idx|
      st_info = stage_states[st.name]?
      {
        name:           st.name,
        position:       idx + 1,
        wait_hours_expr: st.wait_hours_expr,
        status:         st_info ? st_info[:status] : "pendiente",
        notes:          st_info ? st_info[:notes] : nil,
        updated_at:     st_info ? st_info[:updated_at] : nil,
      }
    end

    latest_quote = instance.quotes.max_by?(&.created_at)

    json({
      id:                    instance.id,
      status:                instance.status,
      current_node_id:       instance.current_node_id,
      estimated_price_cents: instance.estimated_price_cents,
      estimated_days:        instance.estimated_days,
      context_json:          instance.context_json,
      completed_steps_json:  instance.completed_steps_json,
      workshop_id:           instance.workshop_id,
      workshop_name:         instance.workshop.name,
      product_id:            instance.product_version.product_id,
      product_name:          instance.product_version.product.name,
      version_number:        instance.product_version.version_number,
      client: {
        id:    instance.client.id,
        name:  instance.client.name,
        email: instance.client.email,
      },
      quote: latest_quote ? {
        id:                latest_quote.id,
        total_cost_cents:  latest_quote.total_cost_cents,
        floor_cents:       latest_quote.floor_cents,
        target_cents:      latest_quote.target_cents,
        range_low_cents:   latest_quote.range_low_cents,
        range_high_cents:  latest_quote.range_high_cents,
        final_price_cents: latest_quote.final_price_cents,
        breakdown_json:    latest_quote.breakdown_json,
        lead_time_days:    latest_quote.lead_time_days,
        response_status:   latest_quote.response_status,
        rejection_reason:  latest_quote.rejection_reason,
        responded_at:      latest_quote.responded_at,
      } : nil,
      reservations: instance.reservations.map do |r|
        {
          id:            r.id,
          resource_id:   r.resource_id,
          resource_name: r.resource.name,
          lot_id:        r.lot_id,
          quantity:      r.quantity,
          status:        r.status,
        }
      end,
      production_stages: production_stages,
      events: events.map do |ev|
        {
          id:           ev.id,
          event_type:   ev.event_type,
          from_node_id: ev.from_node_id,
          to_node_id:   ev.to_node_id,
          payload_json: ev.payload_json,
          trace_json:   ev.trace_json,
          created_at:   ev.created_at,
        }
      end,
      created_at: instance.created_at,
      updated_at: instance.updated_at,
    })
  end
end
