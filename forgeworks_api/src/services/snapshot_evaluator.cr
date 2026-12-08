require "json"

class SnapshotEvaluator
  struct EvalOutput
    getter numeric_env : Hash(String, Float64)
    getter decision_values : Hash(String, JSON::Any)
    getter evaluated_variables : Hash(String, Float64)
    getter evaluated_consumptions : Hash(String, Float64)
    getter resource_availability : Hash(String, Float64)
    getter eval_context : Core::Language::EvaluationContext
    getter rule_report : RuleEngineService::EvaluationReport
    getter blocked_options : Array(AnswerValidator::BlockedOptionInfo)
    getter required_decisions : Array(String)
    getter warnings : Array(String)
    getter forced_routes : Array(String)
    getter cost : CostService::CostResult
    getter lead_time : LeadTimeService::LeadTimeResult
    getter dependent_resource_ids : Array(Int64)
    getter errors : Array(String)

    def initialize(
      @numeric_env : Hash(String, Float64),
      @decision_values : Hash(String, JSON::Any),
      @evaluated_variables : Hash(String, Float64),
      @evaluated_consumptions : Hash(String, Float64),
      @resource_availability : Hash(String, Float64),
      @eval_context : Core::Language::EvaluationContext,
      @rule_report : RuleEngineService::EvaluationReport,
      @blocked_options : Array(AnswerValidator::BlockedOptionInfo),
      @required_decisions : Array(String),
      @warnings : Array(String),
      @forced_routes : Array(String),
      @cost : CostService::CostResult,
      @lead_time : LeadTimeService::LeadTimeResult,
      @dependent_resource_ids : Array(Int64),
      @errors : Array(String),
    )
    end
  end

  def self.evaluate(
    snapshot : SnapshotLoader::LoadedSnapshot,
    answers : Hash(String, JSON::Any),
    workshop_resources : Array(Resource),
  ) : EvalOutput
    errors = [] of String
    resources_by_name = {} of String => Resource
    resources_by_id = {} of Int64 => Resource
    resource_avail = {} of String => Float64

    reserved_by_resource = ResourceReservationService.firm_reserved_by_resource(workshop_resources.map(&.id))

    workshop_resources.each do |res|
      resources_by_name[res.internal_name] = res
      resources_by_id[res.id] = res
      reserved = reserved_by_resource[res.id]? || 0.0
      if res.capacidad?
        cap = res.capacity_per_week
        gross = (cap && cap > 0.0) ? cap : 40.0
        resource_avail[res.internal_name] = Math.max(0.0, gross - reserved)
      else
        stock = res.resource_lots.select { |lot| lot.active? && !lot.expired? }.sum { |lot| Math.max(0.0, lot.quantity) }
        resource_avail[res.internal_name] = Math.max(0.0, stock - reserved)
      end
    end

    # Construir entorno numérico y etiquetas de opciones desde las decisiones del snapshot
    numeric_env = {} of String => Float64
    decision_values = {} of String => JSON::Any
    option_tags = {} of String => Array(String)

    snapshot.decisions.each do |dec|
      if val = answers[dec.key]?
        next if AnswerValidator.blank_value?(val)
        decision_values[dec.key] = val
        if num = AnswerValidator.parse_number(val)
          numeric_env["d.#{dec.key}"] = num
        end
        if dec.decision_type == "opciones"
          if str = val.as_s?
            if opt = dec.parsed_options.find { |o| o.clave == str }
              option_tags[dec.key] = opt.etiquetas unless opt.etiquetas.empty?
            end
          end
        end
      end
    end

    # Evaluar variables derivadas en eval_order
    evaluated_vars = {} of String => Float64
    snapshot.variables.each do |var|
      begin
        val = ExpressionEvaluator.evaluate(var.expression, numeric_env)
        evaluated_vars[var.key] = val.round(4)
        numeric_env["v.#{var.key}"] = val
      rescue ex
        evaluated_vars[var.key] = 0.0
        numeric_env["v.#{var.key}"] = 0.0
        errors << "Variable v.#{var.key}: #{ex.message}"
      end
    end

    # Evaluar consumos de recursos y registrar dependencias
    evaluated_cons = {} of String => Float64
    dep_res_ids = Set(Int64).new
    snapshot.consumptions.each do |cons|
      dep_res_ids.add(cons.resource_id) if resources_by_id.has_key?(cons.resource_id)
      begin
        qty = ExpressionEvaluator.evaluate(cons.expression, numeric_env)
        evaluated_cons[cons.resource_internal_name] = Math.max(0.0, qty).round(4)
      rescue ex
        evaluated_cons[cons.resource_internal_name] = 0.0
        errors << "Consumo r.#{cons.resource_internal_name}: #{ex.message}"
      end
    end

    # Recursos de capacidad usados en etapas de producción
    snapshot.stages.each do |st|
      if cid = st.capacity_resource_id
        dep_res_ids.add(cid) if resources_by_id.has_key?(cid)
      end
    end

    eval_ctx = Core::Language::EvaluationContext.new(
      decisions: decision_values,
      decision_tags: option_tags,
      variables: evaluated_vars,
      resources_available: resource_avail,
      resources_free: resource_avail,
      resource_consumptions: evaluated_cons
    )

    # Evaluar reglas del snapshot y recolectar dependencias de recursos referenciados en AST
    rule_results = [] of RuleEngineService::RuleEvaluationResult
    triggered_actions = [] of RuleEngineService::TriggeredAction

    snapshot.rules.each do |rule|
      next unless rule.is_active
      begin
        condition = Core::Language::Condition.from_json(rule.condition_json.to_json)
        refs = Core::Language::AstReferenceExtractor.extract(condition)
        refs.resources.each do |rname|
          if r = resources_by_name[rname]?
            dep_res_ids.add(r.id)
          end
        end
        matched, trace = Core::Language::Evaluator.evaluate(condition, eval_ctx)
      rescue ex
        matched = false
        trace = Core::Language::EvaluationTrace.new(
          node_type: "error",
          depth: 1,
          description: "Error al evaluar regla '#{rule.name}'",
          result: JSON::Any.new(false),
          error: ex.message
        )
      end

      rule_results << RuleEngineService::RuleEvaluationResult.new(
        rule_id: rule.id,
        rule_name: rule.name,
        priority: rule.priority,
        matched: matched,
        trace: trace
      )

      if matched
        rule.actions.each do |act|
          triggered_actions << RuleEngineService::TriggeredAction.new(
            rule_id: rule.id,
            rule_name: rule.name,
            action_type: act.action_type,
            params_json: act.params_json
          )
        end
      end
    end

    # Recursos referenciados en aristas del grafo
    snapshot.edges.each do |edge|
      if cond_json = edge.condition_json
        next if cond_json.raw.nil?
        begin
          cond = Core::Language::Condition.from_json(cond_json.to_json)
          refs = Core::Language::AstReferenceExtractor.extract(cond)
          refs.resources.each do |rname|
            if r = resources_by_name[rname]?
              dep_res_ids.add(r.id)
            end
          end
        rescue
        end
      end
    end

    rule_report = RuleEngineService::EvaluationReport.new(
      results: rule_results,
      triggered_actions: triggered_actions
    )

    blocked_options = [] of AnswerValidator::BlockedOptionInfo
    required_decisions = [] of String
    warnings = [] of String
    forced_routes = [] of String

    triggered_actions.each do |act|
      case act.action_type
      when "bloquear_opcion"
        dk = p_str(act.params_json, "decision_key") || p_str(act.params_json, "decision")
        ok = p_str(act.params_json, "option_key") || p_str(act.params_json, "opcion")
        reason = p_str(act.params_json, "reason") || p_str(act.params_json, "motivo") || "No disponible por regla '#{act.rule_name}'"
        if dk && ok
          unless blocked_options.any? { |b| b.decision_key == dk && b.option_key == ok }
            blocked_options << AnswerValidator::BlockedOptionInfo.new(dk, ok, reason, act.rule_name)
          end
        end
      when "exigir_decision"
        if dk = p_str(act.params_json, "decision_key") || p_str(act.params_json, "decision")
          required_decisions << dk unless required_decisions.includes?(dk)
        end
      when "aviso"
        if msg = p_str(act.params_json, "message") || p_str(act.params_json, "mensaje")
          warnings << msg unless warnings.includes?(msg)
        end
      when "forzar_ruta"
        if rt = p_str(act.params_json, "target_node_key") || p_str(act.params_json, "ruta") || p_str(act.params_json, "nodo")
          forced_routes << rt unless forced_routes.includes?(rt)
        end
      end
    end

    # Aviso automático de suficiencia de stock por consumo evaluado (incluyendo sustitutos)
    shortages = [] of {Resource, Float64, Float64}
    evaluated_cons.each do |res_name, qty|
      next if qty <= 0.0
      res = resources_by_name[res_name]?
      next unless res
      avail = resource_avail[res_name]? || 0.0
      if avail + 1e-6 < qty
        shortages << {res, qty, avail}
      end
    end

    unless shortages.empty?
      shortage_ids = shortages.map { |s| s[0].id }.uniq
      subs_by_res = ResourceSubstituteQuery.new
        .resource_id.in(shortage_ids)
        .id.asc_order
        .results
        .group_by(&.resource_id)

      shortages.each do |res, qty, avail|
        covered_by_sub : {Resource, Float64}? = nil
        (subs_by_res[res.id]? || [] of ResourceSubstitute).each do |sub|
          sub_res = resources_by_id[sub.substitute_id]?
          next unless sub_res && sub_res.is_active
          sub_avail = resource_avail[sub_res.internal_name]? || 0.0
          needed_sub = (qty * sub.factor).round(4)
          if sub_avail + 1e-6 >= needed_sub
            covered_by_sub = {sub_res, needed_sub}
            break
          end
        end

        msg = if cov = covered_by_sub
                sub_res, needed_sub = cov
                "Stock limitado de #{res.name} (se requieren #{qty.round(2)} #{res.unit}, disponibles #{avail.round(2)} #{res.unit}); se aplicará el sustituto #{sub_res.name} (#{needed_sub.round(2)} #{sub_res.unit})."
              else
                "Stock insuficiente de #{res.name}: se requieren #{qty.round(2)} #{res.unit}, disponibles #{avail.round(2)} #{res.unit}."
              end
        warnings << msg unless warnings.includes?(msg)
      end
    end

    lead_time = LeadTimeService.calculate(
      stages: snapshot.stages,
      eval_values: numeric_env,
      resources_by_id: resources_by_id,
      triggered_actions: triggered_actions
    )

    cost = CostService.calculate(
      cost_model: snapshot.cost_model,
      consumptions: evaluated_cons,
      resources_by_name: resources_by_name,
      total_stage_hours: lead_time.total_work_hours,
      triggered_actions: triggered_actions
    )

    EvalOutput.new(
      numeric_env: numeric_env,
      decision_values: decision_values,
      evaluated_variables: evaluated_vars,
      evaluated_consumptions: evaluated_cons,
      resource_availability: resource_avail,
      eval_context: eval_ctx,
      rule_report: rule_report,
      blocked_options: blocked_options,
      required_decisions: required_decisions,
      warnings: warnings,
      forced_routes: forced_routes,
      cost: cost,
      lead_time: lead_time,
      dependent_resource_ids: dep_res_ids.to_a.sort,
      errors: errors
    )
  end

  private def self.p_str(json : JSON::Any, key : String) : String?
    json[key]?.try(&.as_s?).try { |s| s.strip.empty? ? nil : s }
  end
end
