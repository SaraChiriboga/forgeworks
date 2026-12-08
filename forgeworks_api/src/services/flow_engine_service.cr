require "json"

class FlowEngineService
  class NotFoundError < Exception; end

  class ForbiddenError < Exception; end

  class ValidationError < Exception
    getter errors : Array(AnswerValidator::FieldError)

    def initialize(message : String, @errors : Array(AnswerValidator::FieldError) = [] of AnswerValidator::FieldError)
      super(message)
    end
  end

  # Inicia una nueva instancia anclada a la versión publicada vigente del producto.
  # Encadena desde 'inicio' hasta el primer nodo interactivo, registra dependencias
  # y guarda el evento append-only 'iniciado'.
  def self.start(product_id : Int64, client : User) : RenderableStepSerializer::RenderableStep
    product = ProductQuery.new.id(product_id).preload_workshop.first?
    raise NotFoundError.new("Producto no encontrado") unless product && product.is_active

    pub_version_id = product.published_version_id
    unless pub_version_id
      raise ValidationError.new("El producto '#{product.name}' no tiene una versión publicada disponible.")
    end

    version = ProductVersionQuery.new.id(pub_version_id).first?
    unless version && version.published? && version.schema_snapshot
      raise ValidationError.new("La versión publicada del producto no cuenta con un snapshot válido.")
    end

    snapshot = SnapshotLoader.load(version)
    workshop_resources = load_workshop_resources(product.workshop_id)
    empty_answers = {} of String => JSON::Any

    eval_output = SnapshotEvaluator.evaluate(snapshot, empty_answers, workshop_resources)
    first_node, edge_traces = ReachabilityService.find_first_interactive_node(snapshot, eval_output)
    reachable_nodes, _ = ReachabilityService.trace_reachable_path(snapshot, eval_output)

    initial_status = case first_node.try(&.node_type)
                     when "cotizacion" then "cotizado"
                     when "fin"        then "completado"
                     else                   "en_curso"
                     end

    created_instance : Instance? = nil
    events_count = 0_i64

    AppDatabase.transaction do
      inst = SaveInstance.create!(
        workshop_id: product.workshop_id,
        product_version_id: version.id,
        client_id: client.id,
        current_node_id: first_node.try(&.id),
        context_json: JSON::Any.new({} of String => JSON::Any),
        completed_steps_json: JSON::Any.new([] of JSON::Any),
        status: initial_status,
        estimated_price_cents: eval_output.cost.objetivo_cents,
        estimated_days: eval_output.lead_time.estimated_days
      )
      created_instance = inst

      sync_resource_deps(inst.id, eval_output.dependent_resource_ids)

      if initial_status == "cotizado"
        upsert_quote_for_instance(inst.id, snapshot, eval_output)
      end

      trace_payload = build_trace_json(eval_output, edge_traces)
      CreateInstanceEvent.create!(
        instance_id: inst.id,
        event_type: "iniciado",
        from_node_id: snapshot.start_node.try(&.id),
        to_node_id: first_node.try(&.id),
        payload_json: JSON.parse({
          "product_id"         => product.id,
          "product_version_id" => version.id,
          "version_number"     => version.version_number,
        }.to_json),
        trace_json: trace_payload
      )
      events_count = 1_i64
    end

    inst = created_instance.not_nil!

    RenderableStepSerializer.build(
      instance: inst,
      workshop: product.workshop,
      product: product,
      version: version,
      snapshot: snapshot,
      eval_output: eval_output,
      reachable_nodes: reachable_nodes,
      completed_steps: [] of ReachabilityService::CompletedStepRecord,
      answers: empty_answers,
      active_node_id: inst.current_node_id,
      events_count: events_count
    )
  end

  # Obtiene el paso actual renderizable de una instancia existente (o un paso previo específico si step_node_id es enviado).
  def self.show(instance_id : Int64, actor : User, step_node_id : Int64? = nil) : RenderableStepSerializer::RenderableStep
    instance = InstanceQuery.new
      .id(instance_id)
      .preload_workshop
      .preload_product_version(ProductVersionQuery.new.preload_product)
      .first?
    raise NotFoundError.new("Encargo no encontrado") unless instance

    authorize_view!(instance, actor)

    version = instance.product_version
    product = version.product
    snapshot = SnapshotLoader.load(version)
    workshop_resources = load_workshop_resources(instance.workshop_id)
    answers = parse_answers(instance.context_json)
    completed_steps = ReachabilityService.parse_completed_steps(instance.completed_steps_json)

    eval_output = SnapshotEvaluator.evaluate(snapshot, answers, workshop_resources)
    reachable_nodes, _ = ReachabilityService.trace_reachable_path(snapshot, eval_output)

    active_node_id = instance.current_node_id
    editing_previous = false

    if requested_id = step_node_id
      completed_ids = completed_steps.map(&.node_id)
      if requested_id != instance.current_node_id && completed_ids.includes?(requested_id)
        active_node_id = requested_id
        editing_previous = true
      elsif requested_id == instance.current_node_id
        active_node_id = requested_id
      else
        raise ValidationError.new("No puedes saltar a un paso futuro que aún no ha sido completado.")
      end
    end

    invalidated_list = completed_steps
      .select { |cs| cs.status == "invalidated" }
      .map { |cs| ReachabilityService::InvalidatedStepInfo.new(cs.node_id, cs.title, nil, cs.invalidation_reason || "Paso invalidado") }

    events_count = InstanceEventQuery.new.instance_id(instance.id).select_count

    RenderableStepSerializer.build(
      instance: instance,
      workshop: instance.workshop,
      product: product,
      version: version,
      snapshot: snapshot,
      eval_output: eval_output,
      reachable_nodes: reachable_nodes,
      completed_steps: completed_steps,
      answers: answers,
      active_node_id: active_node_id,
      editing_previous: editing_previous,
      invalidated_steps: invalidated_list,
      events_count: events_count
    )
  end

  # Motor de avance transaccional (POST /api/flows/:id/advance):
  # 1. Bloquea la fila con SELECT ... FOR UPDATE dentro de una única transacción.
  # 2. Valida respuestas contra el snapshot y las reglas/bloqueos activos (HTTP 422).
  # 3. Recalcula variables, consumos, recursos vivos, reglas, costos y plazos.
  # 4. Reconcilia alcanzabilidad (limpieza de pasos inalcanzables + invalidación de pasos contradictorios).
  # 5. Sincroniza instance_resource_deps y registra eventos append-only 'avanzado' y 'paso_invalidado'.
  def self.advance(
    instance_id : Int64,
    submitted_answers : Hash(String, JSON::Any),
    actor : User,
    step_node_id : Int64? = nil,
  ) : RenderableStepSerializer::RenderableStep
    result_step : RenderableStepSerializer::RenderableStep? = nil

    AppDatabase.transaction do
      # Lock pesimista a nivel de fila para evitar condiciones de carrera ante envíos simultáneos
      locked_id = AppDatabase.query_one?("SELECT id FROM instances WHERE id = $1 FOR UPDATE", instance_id, as: Int64)
      raise NotFoundError.new("Encargo no encontrado") unless locked_id

      instance = InstanceQuery.new
        .id(instance_id)
        .preload_workshop
        .preload_product_version(ProductVersionQuery.new.preload_product)
        .first

      authorize_owner!(instance, actor)

      if instance.status == "cancelado"
        raise ValidationError.new("Este encargo fue cancelado y no puede modificarse.")
      end

      version = instance.product_version
      product = version.product
      workshop = instance.workshop
      snapshot = SnapshotLoader.load(version)
      workshop_resources = load_workshop_resources(instance.workshop_id)

      current_answers = parse_answers(instance.context_json)
      completed_steps = ReachabilityService.parse_completed_steps(instance.completed_steps_json)

      target_node_id = step_node_id || instance.current_node_id
      raise ValidationError.new("La instancia no tiene un nodo activo para avanzar.") unless target_node_id

      target_node = snapshot.nodes_by_id[target_node_id]?
      raise ValidationError.new("El nodo ##{target_node_id} no existe en el snapshot publicado.") unless target_node

      # Verificar que el nodo objetivo sea el actual o un paso previamente completado
      completed_ids = completed_steps.map(&.node_id)
      if target_node.id != instance.current_node_id && !completed_ids.includes?(target_node.id)
        raise ValidationError.new("No puedes enviar respuestas para un paso futuro aún no alcanzado.")
      end

      # Evaluación previa al paso para conocer bloqueos y decisiones exigidas vigentes antes de aceptar respuestas
      pre_eval = SnapshotEvaluator.evaluate(snapshot, current_answers, workshop_resources)

      # Preparar contexto fusionado con las respuestas del paso objetivo
      merged_answers = current_answers.dup
      answered_keys = [] of String

      if target_node.node_type == "paso"
        step_decisions = snapshot.decisions_for_node(target_node)
        step_keys = step_decisions.map(&.key)

        step_keys.each do |k|
          if submitted_answers.has_key?(k)
            val = submitted_answers[k]
            if AnswerValidator.blank_value?(val)
              merged_answers.delete(k)
            else
              merged_answers[k] = val
              answered_keys << k
            end
          elsif merged_answers.has_key?(k)
            answered_keys << k
          end
        end

        # También evaluar bloqueos considerando valores numéricos ingresados en el mismo paso
        # (ej. si una regla bloquea una opción del mismo paso cuando d.largo > 3)
        same_step_probe = current_answers.dup
        step_decisions.each do |d|
          if d.decision_type != "opciones" && submitted_answers.has_key?(d.key)
            same_step_probe[d.key] = submitted_answers[d.key]
          end
        end
        effective_pre_eval = same_step_probe == current_answers ?
          pre_eval :
          SnapshotEvaluator.evaluate(snapshot, same_step_probe, workshop_resources)

        # Combinar bloqueos previos y bloqueos derivados de los valores del mismo paso
        combined_blocked = (pre_eval.blocked_options + effective_pre_eval.blocked_options).uniq { |b| {b.decision_key, b.option_key} }
        combined_required = (pre_eval.required_decisions + effective_pre_eval.required_decisions).uniq

        validation_errors = AnswerValidator.validate_step(
          decisions: step_decisions,
          answers: merged_answers,
          blocked_options: combined_blocked,
          required_decisions: combined_required
        )

        unless validation_errors.empty?
          raise ValidationError.new(validation_errors.first.message, validation_errors)
        end
      end

      # Marcar el nodo objetivo como completado (reemplazando si ya existía)
      updated_completed = completed_steps.reject { |cs| cs.node_id == target_node.id }
      updated_completed << ReachabilityService::CompletedStepRecord.new(
        node_id: target_node.id,
        title: target_node.title,
        answered_keys: answered_keys.uniq,
        status: "completed",
        invalidation_reason: nil
      )

      # Reevaluar todo con las nuevas respuestas
      post_eval = SnapshotEvaluator.evaluate(snapshot, merged_answers, workshop_resources)
      reach = ReachabilityService.reconcile(
        snapshot: snapshot,
        eval_output: post_eval,
        answers: merged_answers,
        completed_steps: updated_completed,
        just_submitted_node_id: target_node.id
      )

      # Si se descartaron respuestas de pasos inalcanzables (Caso A), reevaluar con contexto limpio
      all_discarded = reach.discarded_steps.dup
      if !reach.discarded_steps.empty?
        post_eval = SnapshotEvaluator.evaluate(snapshot, reach.cleaned_answers, workshop_resources)
        reach = ReachabilityService.reconcile(
          snapshot: snapshot,
          eval_output: post_eval,
          answers: reach.cleaned_answers,
          completed_steps: reach.updated_completed_steps,
          just_submitted_node_id: target_node.id
        )
        all_discarded.concat(reach.discarded_steps)
      end

      next_node_id = reach.next_node_id
      next_node = next_node_id.try { |nid| snapshot.nodes_by_id[nid]? }

      new_status = case next_node.try(&.node_type)
                   when "cotizacion" then "cotizado"
                   when "fin"        then "completado"
                   else                   "en_curso"
                   end

      final_answers_json = JSON.parse(reach.cleaned_answers.to_json)
      final_completed_json = JSON.parse(reach.updated_completed_steps.to_json)

      updated_instance = SaveInstance.update!(
        instance,
        current_node_id: next_node_id,
        context_json: final_answers_json,
        completed_steps_json: final_completed_json,
        status: new_status,
        estimated_price_cents: post_eval.cost.objetivo_cents,
        estimated_days: post_eval.lead_time.estimated_days
      )

      sync_resource_deps(updated_instance.id, post_eval.dependent_resource_ids)

      trace_payload = build_trace_json(post_eval, reach.edge_traces)

      # Evento append-only 'avanzado'
      CreateInstanceEvent.create!(
        instance_id: updated_instance.id,
        event_type: "avanzado",
        from_node_id: target_node.id,
        to_node_id: next_node_id,
        payload_json: JSON.parse({
          "submitted_node_id" => target_node.id,
          "answers"           => submitted_answers,
          "edited_previous"   => target_node.id != instance.current_node_id,
        }.to_json),
        trace_json: trace_payload
      )

      # Eventos append-only 'paso_invalidado' por cada paso invalidado o descartado
      reach.invalidated_steps.each do |inv|
        CreateInstanceEvent.create!(
          instance_id: updated_instance.id,
          event_type: "paso_invalidado",
          from_node_id: target_node.id,
          to_node_id: inv.node_id,
          payload_json: JSON.parse({
            "kind"         => "invalidated",
            "node_id"      => inv.node_id,
            "title"        => inv.title,
            "decision_key" => inv.decision_key,
            "reason"       => inv.reason,
          }.to_json),
          trace_json: trace_payload
        )
      end

      all_discarded.each do |disc|
        CreateInstanceEvent.create!(
          instance_id: updated_instance.id,
          event_type: "paso_invalidado",
          from_node_id: target_node.id,
          to_node_id: disc.node_id,
          payload_json: JSON.parse({
            "kind"         => "discarded",
            "node_id"      => disc.node_id,
            "title"        => disc.title,
            "removed_keys" => disc.removed_keys,
            "reason"       => disc.reason,
          }.to_json),
          trace_json: trace_payload
        )
      end

      events_count = InstanceEventQuery.new.instance_id(updated_instance.id).select_count

      if updated_instance.status == "cotizado"
        upsert_quote_for_instance(updated_instance.id, snapshot, post_eval)
      end

      result_step = RenderableStepSerializer.build(
        instance: updated_instance,
        workshop: workshop,
        product: product,
        version: version,
        snapshot: snapshot,
        eval_output: post_eval,
        reachable_nodes: reach.reachable_nodes,
        completed_steps: reach.updated_completed_steps,
        answers: reach.cleaned_answers,
        active_node_id: updated_instance.current_node_id,
        invalidated_steps: reach.invalidated_steps,
        discarded_steps: all_discarded,
        events_count: events_count
      )
    end

    result_step.not_nil!
  end

  private def self.load_workshop_resources(workshop_id : Int64) : Array(Resource)
    # 1 query con preload de lotes: cero N+1
    ResourceQuery.new.workshop_id(workshop_id).preload_resource_lots.results
  end

  private def self.sync_resource_deps(instance_id : Int64, resource_ids : Array(Int64)) : Nil
    existing = InstanceResourceDepQuery.new.instance_id(instance_id).results
    existing_ids = existing.map(&.resource_id).to_set
    target_ids = resource_ids.to_set

    to_delete = existing.select { |dep| !target_ids.includes?(dep.resource_id) }
    to_delete.each(&.delete)

    to_add = resource_ids.reject { |rid| existing_ids.includes?(rid) }
    to_add.each do |rid|
      SaveInstanceResourceDep.create!(instance_id: instance_id, resource_id: rid)
    end
  end

  # Crea o actualiza el registro Quote asociado a la instancia cuando alcanza un nodo 'cotizacion'.
  def self.upsert_quote_for_instance(
    instance_id : Int64,
    snapshot : SnapshotLoader::LoadedSnapshot,
    eval_output : SnapshotEvaluator::EvalOutput,
  ) : Quote
    cost = eval_output.cost
    visibility = cost.breakdown_visibility

    breakdown_json = case visibility
                     when "oculto"
                       JSON.parse({ "visibility" => "oculto", "items" => [] of String }.to_json)
                     else
                       JSON.parse({
                         "visibility" => visibility,
                         "items"      => cost.desglose.map do |item|
                           {
                             "category"     => item.category,
                             "label"        => item.label,
                             "amount_cents" => item.amount_cents,
                           }
                         end,
                       }.to_json)
                     end

    existing = QuoteQuery.new
      .instance_id(instance_id)
      .created_at.desc_order
      .first?

    if existing && existing.response_status == "pendiente"
      SaveQuote.update!(
        existing,
        total_cost_cents: cost.costo_total_cents,
        floor_cents: cost.piso_cents,
        target_cents: cost.objetivo_cents,
        range_low_cents: cost.rango_bajo_cents,
        range_high_cents: cost.rango_alto_cents,
        final_price_cents: cost.objetivo_cents,
        breakdown_json: breakdown_json,
        lead_time_days: eval_output.lead_time.estimated_days
      )
    else
      SaveQuote.create!(
        instance_id: instance_id,
        total_cost_cents: cost.costo_total_cents,
        floor_cents: cost.piso_cents,
        target_cents: cost.objetivo_cents,
        range_low_cents: cost.rango_bajo_cents,
        range_high_cents: cost.rango_alto_cents,
        final_price_cents: cost.objetivo_cents,
        breakdown_json: breakdown_json,
        lead_time_days: eval_output.lead_time.estimated_days,
        response_status: "pendiente"
      )
    end
  end

  # Procesa la respuesta del cliente a una cotización: 'accept', 'adjust' o 'reject'.
  def self.respond_quote(
    instance_id : Int64,
    actor : User,
    response : String,
    reason : String? = nil,
  ) : RenderableStepSerializer::RenderableStep
    unless {"accept", "adjust", "reject"}.includes?(response)
      raise ValidationError.new("Respuesta de cotización inválida. Usa 'accept', 'adjust' o 'reject'.")
    end

    if response == "reject" && (reason.nil? || reason.strip.empty?)
      raise ValidationError.new("Debes indicar un motivo al rechazar la cotización.")
    end

    instance = InstanceQuery.new
      .id(instance_id)
      .preload_workshop
      .preload_product_version(ProductVersionQuery.new.preload_product)
      .first?
    raise NotFoundError.new("Encargo no encontrado") unless instance

    authorize_owner!(instance, actor)

    workshop = instance.workshop
    version = instance.product_version
    product = version.product
    snapshot = SnapshotLoader.load(version)
    workshop_resources = load_workshop_resources(instance.workshop_id)
    answers = parse_answers(instance.context_json)
    completed_steps = ReachabilityService.parse_completed_steps(instance.completed_steps_json)

    eval_output = SnapshotEvaluator.evaluate(snapshot, answers, workshop_resources)
    reachable_nodes, edge_traces = ReachabilityService.trace_reachable_path(snapshot, eval_output)
    trace_payload = build_trace_json(eval_output, edge_traces)

    reserved_resource_ids = [] of Int64
    extra_warnings = [] of String
    updated_instance = instance

    case response
    when "accept"
      begin
        res_summary = ResourceReservationService.reserve!(instance, snapshot, eval_output)
        reserved_resource_ids = res_summary.reserved_resource_ids

        AppDatabase.transaction do
          quote = upsert_quote_for_instance(instance.id, snapshot, eval_output)
          SaveQuote.update!(
            quote,
            response_status: "aceptada",
            responded_at: Time.utc
          )

          prod_node = reachable_nodes.find { |n| n.node_type == "produccion" } ||
                      snapshot.nodes.find { |n| n.node_type == "produccion" }
          next_node_id = prod_node.try(&.id) || instance.current_node_id

          updated_instance = SaveInstance.update!(
            instance,
            current_node_id: next_node_id,
            status: "en_produccion",
            estimated_price_cents: eval_output.cost.objetivo_cents,
            estimated_days: eval_output.lead_time.estimated_days
          )

          CreateInstanceEvent.create!(
            instance_id: instance.id,
            event_type: "cotizacion_aceptada",
            from_node_id: instance.current_node_id,
            to_node_id: next_node_id,
            payload_json: JSON.parse({
              "quote_id"          => quote.id,
              "final_price_cents" => quote.final_price_cents,
              "lead_time_days"    => quote.lead_time_days,
            }.to_json),
            trace_json: trace_payload
          )
        end
      rescue ex : ResourceReservationService::InsufficientStockError
        # Stock se agotó justo antes de aceptar: reencaminar automáticamente al paso editable
        extra_warnings << "El stock cambió antes de confirmar: #{ex.message} Te mostramos las alternativas disponibles."
        first_decision = reachable_nodes.find { |n| n.node_type == "decision" } ||
                         snapshot.nodes.find { |n| n.node_type == "decision" }

        AppDatabase.transaction do
          updated_instance = SaveInstance.update!(
            instance,
            current_node_id: first_decision.try(&.id) || instance.current_node_id,
            status: "en_curso"
          )

          CreateInstanceEvent.create!(
            instance_id: instance.id,
            event_type: "reencaminado",
            from_node_id: instance.current_node_id,
            to_node_id: updated_instance.current_node_id,
            payload_json: JSON.parse({
              "cause"               => "stock_insuficiente_al_aceptar",
              "trigger_resource_id" => ex.resource_id,
              "message"             => ex.message,
            }.to_json),
            trace_json: trace_payload
          )
        end
      end

      # Tras confirmar la transacción de reserva, recalcular otras instancias dependientes
      reserved_resource_ids.each do |rid|
        ReroutingService.recalculate_for_resource(rid, "reserva_firme", exclude_instance_id: instance.id)
      end

    when "adjust"
      decision_nodes = reachable_nodes.select { |n| n.node_type == "decision" }
      target_decision = decision_nodes.last? || snapshot.nodes.find { |n| n.node_type == "decision" }

      AppDatabase.transaction do
        quote = upsert_quote_for_instance(instance.id, snapshot, eval_output)
        SaveQuote.update!(
          quote,
          response_status: "ajuste_solicitado",
          responded_at: Time.utc
        )

        updated_instance = SaveInstance.update!(
          instance,
          current_node_id: target_decision.try(&.id) || instance.current_node_id,
          status: "en_curso"
        )

        CreateInstanceEvent.create!(
          instance_id: instance.id,
          event_type: "ajuste_solicitado",
          from_node_id: instance.current_node_id,
          to_node_id: updated_instance.current_node_id,
          payload_json: JSON.parse({
            "quote_id" => quote.id,
          }.to_json),
          trace_json: trace_payload
        )
      end

    when "reject"
      clean_reason = reason.not_nil!.strip
      quote_node_id = instance.current_node_id
      recovery_node : SnapshotLoader::SnapshotNode? = nil

      if qid = quote_node_id
        outgoing = snapshot.edges.select { |e| e.source_node_id == qid }.sort_by(&.priority)
        matched_edge = outgoing.find do |e|
          lbl = (e.label || "").downcase
          lbl.includes?(clean_reason.downcase)
        end
        if matched_edge
          candidate = snapshot.nodes.find { |n| n.id == matched_edge.target_node_id }
          if candidate && candidate.node_type != "fin" && candidate.node_type != "produccion"
            recovery_node = candidate
          end
        end
      end

      AppDatabase.transaction do
        quote = upsert_quote_for_instance(instance.id, snapshot, eval_output)
        SaveQuote.update!(
          quote,
          response_status: "rechazada",
          rejection_reason: clean_reason,
          responded_at: Time.utc
        )

        new_status = recovery_node ? "en_curso" : "cancelado"
        new_node_id = recovery_node ? recovery_node.id : instance.current_node_id

        updated_instance = SaveInstance.update!(
          instance,
          current_node_id: new_node_id,
          status: new_status
        )

        CreateInstanceEvent.create!(
          instance_id: instance.id,
          event_type: "cotizacion_rechazada",
          from_node_id: instance.current_node_id,
          to_node_id: new_node_id,
          payload_json: JSON.parse({
            "quote_id"      => quote.id,
            "reason"        => clean_reason,
            "recovery_node" => recovery_node.try(&.title),
          }.to_json),
          trace_json: trace_payload
        )
      end
    end

    # Re-evaluar tras la transición para devolver el paso actualizado
    fresh_resources = load_workshop_resources(instance.workshop_id)
    fresh_eval = SnapshotEvaluator.evaluate(snapshot, answers, fresh_resources)
    fresh_reachable, _ = ReachabilityService.trace_reachable_path(snapshot, fresh_eval)
    events_count = InstanceEventQuery.new.instance_id(updated_instance.id).select_count

    step = RenderableStepSerializer.build(
      instance: updated_instance,
      workshop: workshop,
      product: product,
      version: version,
      snapshot: snapshot,
      eval_output: fresh_eval,
      reachable_nodes: fresh_reachable,
      completed_steps: completed_steps,
      answers: answers,
      active_node_id: updated_instance.current_node_id,
      events_count: events_count
    )

    extra_warnings.each { |w| step.warnings << w }
    step
  end

  def self.parse_answers(raw : JSON::Any) : Hash(String, JSON::Any)
    result = {} of String => JSON::Any
    if h = raw.as_h?
      h.each { |k, v| result[k] = v }
    end
    result
  end

  private def self.build_trace_json(
    eval_output : SnapshotEvaluator::EvalOutput,
    edge_traces : Array(ReachabilityService::EdgeTrace),
  ) : JSON::Any
    JSON.parse({
      "evaluated_variables"    => eval_output.evaluated_variables,
      "evaluated_consumptions" => eval_output.evaluated_consumptions,
      "rules"                  => eval_output.rule_report.results,
      "triggered_actions"      => eval_output.rule_report.triggered_actions,
      "edges"                  => edge_traces,
      "cost_objetivo_cents"    => eval_output.cost.objetivo_cents,
      "estimated_days"         => eval_output.lead_time.estimated_days,
    }.to_json)
  end

  private def self.authorize_owner!(instance : Instance, actor : User) : Nil
    unless instance.client_id == actor.id
      raise ForbiddenError.new("No tienes permiso para modificar este encargo.")
    end
  end

  private def self.authorize_view!(instance : Instance, actor : User) : Nil
    return if instance.client_id == actor.id
    return if actor.workshop_id && actor.workshop_id == instance.workshop_id
    raise ForbiddenError.new("No tienes permiso para consultar este encargo.")
  end
end
