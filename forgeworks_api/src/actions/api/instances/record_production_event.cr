class Api::Instances::RecordProductionEvent < ApiAction
  post "/api/instances/:instance_id/production_events" do
    workshop_id = current_user.workshop_id
    unless workshop_id
      return json({ message: "Solo los usuarios de un taller pueden registrar avances de producción." }, status: 403)
    end

    instance = InstanceQuery.new
      .id(instance_id.to_i64)
      .preload_product_version
      .first?
    unless instance
      return json({ message: "Instancia no encontrada" }, status: 404)
    end

    unless instance.workshop_id == workshop_id
      return json({ message: "No tienes permiso sobre esta instancia." }, status: 403)
    end

    parsed = begin
      params.from_json
    rescue
      return json({ message: "Cuerpo JSON inválido" }, status: 400)
    end

    stage_name = parsed["stage_name"]?.try(&.as_s?) || ""
    stage_status = parsed["stage_status"]?.try(&.as_s?) || ""
    notes = parsed["notes"]?.try(&.as_s?)

    if stage_name.strip.empty?
      return json({ message: "Debes indicar el nombre de la etapa (stage_name)." }, status: 422)
    end

    unless {"en_progreso", "completada"}.includes?(stage_status)
      return json({ message: "stage_status debe ser 'en_progreso' o 'completada'." }, status: 422)
    end

    snapshot = SnapshotLoader.load(instance.product_version)
    created_event : InstanceEvent? = nil
    new_instance_status = instance.status

    AppDatabase.transaction do
      payload = JSON.parse({
        "stage_name"   => stage_name.strip,
        "stage_status" => stage_status,
        "notes"        => notes,
        "recorded_by"  => current_user.name,
      }.to_json)

      created_event = CreateInstanceEvent.create!(
        instance_id: instance.id,
        event_type: "avance_produccion",
        from_node_id: instance.current_node_id,
        to_node_id: instance.current_node_id,
        payload_json: payload,
        trace_json: JSON.parse({
          "actor_user_id" => current_user.id,
          "stage_name"    => stage_name.strip,
          "stage_status"  => stage_status,
        }.to_json)
      )

      # Verificar si todas las etapas del snapshot están completadas
      all_events = InstanceEventQuery.new
        .instance_id(instance.id)
        .event_type("avance_produccion")
        .created_at.asc_order
        .results

      completed_stages = Set(String).new
      all_events.each do |ev|
        sn = ev.payload_json["stage_name"]?.try(&.as_s?)
        ss = ev.payload_json["stage_status"]?.try(&.as_s?)
        if sn && ss == "completada"
          completed_stages.add(sn)
        elsif sn && ss != "completada"
          completed_stages.delete(sn)
        end
      end

      all_done = if snapshot.stages.empty?
                   stage_status == "completada"
                 else
                   snapshot.stages.all? { |st| completed_stages.includes?(st.name) }
                 end

      if all_done
        fin_node = snapshot.nodes.find { |n| n.node_type == "fin" }
        SaveInstance.update!(
          instance,
          status: "completado",
          current_node_id: fin_node.try(&.id) || instance.current_node_id
        )
        new_instance_status = "completado"

        # Marcar reservas firmes como consumidas
        ReservationQuery.new.instance_id(instance.id).status("firme").results.each do |r|
          SaveReservation.update!(r, status: "consumida")
        end
      elsif instance.status != "en_produccion" && instance.status != "completado"
        SaveInstance.update!(instance, status: "en_produccion")
        new_instance_status = "en_produccion"
      end
    end

    ev = created_event.not_nil!
    SseBroker.publish(instance.id, "avance_produccion", {
      "event_id"        => ev.id,
      "stage_name"      => stage_name.strip,
      "stage_status"    => stage_status,
      "notes"           => notes,
      "instance_status" => new_instance_status,
      "created_at"      => ev.created_at,
    })

    json({
      event: {
        id:           ev.id,
        event_type:   ev.event_type,
        payload_json: ev.payload_json,
        created_at:   ev.created_at,
      },
      instance_status: new_instance_status,
    }, status: 201)
  end
end
