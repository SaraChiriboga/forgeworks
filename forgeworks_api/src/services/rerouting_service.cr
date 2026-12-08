require "json"

class ReroutingService
  struct RerouteResult
    getter instance_id : Int64
    getter changed : Bool
    getter cause : String
    getter before_price_cents : Int64
    getter after_price_cents : Int64
    getter before_days : Int32
    getter after_days : Int32
    getter before_node_id : Int64?
    getter after_node_id : Int64?

    def initialize(
      @instance_id : Int64,
      @changed : Bool,
      @cause : String,
      @before_price_cents : Int64,
      @after_price_cents : Int64,
      @before_days : Int32,
      @after_days : Int32,
      @before_node_id : Int64?,
      @after_node_id : Int64?,
    )
    end
  end

  # Recalcula únicamente las instancias activas ('en_curso', 'cotizado') que dependen del resource_id
  # registrado en instance_resource_deps. Las instancias independientes no son tocadas (Criterio #4).
  def self.recalculate_for_resource(
    resource_id : Int64,
    cause : String,
    exclude_instance_id : Int64? = nil,
  ) : Array(RerouteResult)
    dep_instance_ids = InstanceResourceDepQuery.new
      .resource_id(resource_id)
      .results
      .map(&.instance_id)
      .uniq

    if ex_id = exclude_instance_id
      dep_instance_ids.reject! { |id| id == ex_id }
    end

    return [] of RerouteResult if dep_instance_ids.empty?

    results = [] of RerouteResult
    dep_instance_ids.each do |inst_id|
      if res = recalculate_instance(inst_id, resource_id, cause)
        results << res
      end
    end
    results
  end

  def self.recalculate_instance(
    instance_id : Int64,
    trigger_resource_id : Int64,
    cause : String,
  ) : RerouteResult?
    changed = false
    before_price = 0_i64
    after_price = 0_i64
    before_days = 1
    after_days = 1
    before_node : Int64? = nil
    after_node : Int64? = nil
    sse_payload : JSON::Any? = nil

    AppDatabase.transaction do
      locked_id = AppDatabase.query_one?(
        "SELECT id FROM instances WHERE id = $1 FOR UPDATE",
        instance_id,
        as: Int64
      )
      next unless locked_id

      instance = InstanceQuery.new
        .id(instance_id)
        .preload_workshop
        .preload_product_version(ProductVersionQuery.new.preload_product)
        .first?
      next unless instance
      next unless instance.status == "en_curso" || instance.status == "cotizado"

      version = instance.product_version
      snapshot = SnapshotLoader.load(version)
      workshop_resources = ResourceQuery.new
        .workshop_id(instance.workshop_id)
        .is_active(true)
        .preload_resource_lots
        .results

      answers = FlowEngineService.parse_answers(instance.context_json)
      completed_steps = ReachabilityService.parse_completed_steps(instance.completed_steps_json)

      before_price = instance.estimated_price_cents
      before_days = instance.estimated_days
      before_node = instance.current_node_id

      eval_output = SnapshotEvaluator.evaluate(snapshot, answers, workshop_resources)
      reach = ReachabilityService.reconcile(snapshot, eval_output, answers, completed_steps)

      # Si hay pasos descartados, usar las respuestas limpias y re-evaluar
      if !reach.discarded_steps.empty?
        answers = reach.cleaned_answers
        eval_output = SnapshotEvaluator.evaluate(snapshot, answers, workshop_resources)
        reach = ReachabilityService.reconcile(snapshot, eval_output, answers, reach.updated_completed_steps)
      end

      new_node_id = if inv_node = reach.invalidated_steps.first?.try(&.node_id)
                      inv_node
                    elsif before_node && reach.reachable_nodes.any? { |n| n.id == before_node }
                      before_node
                    else
                      reach.reachable_nodes.find { |n| n.node_type == "paso" || n.node_type == "cotizacion" }.try(&.id)
                    end

      after_node = new_node_id
      after_price = eval_output.cost.objetivo_cents
      after_days = eval_output.lead_time.estimated_days

      # Detectar si hubo un cambio relevante (ruta, invalidación, bloqueos, precio o plazo)
      has_invalidation = !reach.invalidated_steps.empty? || !reach.discarded_steps.empty?
      price_changed = after_price != before_price
      days_changed = after_days != before_days
      node_changed = after_node != before_node
      has_blocks = !eval_output.blocked_options.empty?
      has_stock_shortage = eval_output.warnings.any? { |w| w.starts_with?("Stock insuficiente") }

      if has_invalidation || price_changed || days_changed || node_changed || has_blocks || has_stock_shortage
        changed = true
        new_node = after_node ? snapshot.nodes.find { |n| n.id == after_node } : nil
        new_status = case new_node.try(&.node_type)
                     when "cotizacion" then "cotizado"
                     when "fin"        then "completado"
                     else                   "en_curso"
                     end

        SaveInstance.update!(
          instance,
          current_node_id: after_node,
          context_json: JSON.parse(answers.to_json),
          completed_steps_json: JSON.parse(reach.updated_completed_steps.to_json),
          status: new_status,
          estimated_price_cents: after_price,
          estimated_days: after_days
        )

        # Actualizar Quote pendiente si existe
        if new_status == "cotizado"
          FlowEngineService.upsert_quote_for_instance(instance.id, snapshot, eval_output)
        end

        before_obj = {
          "node_id"     => before_node,
          "node_title"  => before_node ? snapshot.nodes.find { |n| n.id == before_node }.try(&.title) : nil,
          "price_cents" => before_price,
          "days"        => before_days,
        }
        after_obj = {
          "node_id"            => after_node,
          "node_title"         => after_node ? snapshot.nodes.find { |n| n.id == after_node }.try(&.title) : nil,
          "price_cents"        => after_price,
          "days"               => after_days,
          "invalidated_steps"  => reach.invalidated_steps.map { |s| { "node_id" => s.node_id, "title" => s.title, "reason" => s.reason } },
          "blocked_options"    => eval_output.blocked_options.map { |b| { "decision_key" => b.decision_key, "option_key" => b.option_key, "reason" => b.reason } },
          "warnings"           => eval_output.warnings,
        }

        payload = JSON.parse({
          "cause"               => cause,
          "trigger_resource_id" => trigger_resource_id,
          "before"              => before_obj,
          "after"               => after_obj,
        }.to_json)

        trace = JSON.parse({
          "evaluated_variables"    => eval_output.evaluated_variables,
          "evaluated_consumptions" => eval_output.evaluated_consumptions,
          "resource_availability"  => eval_output.resource_availability,
          "rules"                  => eval_output.rule_report.results,
        }.to_json)

        CreateInstanceEvent.create!(
          instance_id: instance.id,
          event_type: "reencaminado",
          from_node_id: before_node,
          to_node_id: after_node,
          payload_json: payload,
          trace_json: trace
        )

        sse_payload = payload
      end
    end

    if changed && (p = sse_payload)
      SseBroker.publish(instance_id, "reencaminado", p)
    end

    RerouteResult.new(
      instance_id: instance_id,
      changed: changed,
      cause: cause,
      before_price_cents: before_price,
      after_price_cents: after_price,
      before_days: before_days,
      after_days: after_days,
      before_node_id: before_node,
      after_node_id: after_node
    )
  end
end
