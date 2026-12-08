require "json"

class SimulatorService
  struct VisitedNode
    include JSON::Serializable

    getter node_id : Int64
    getter node_type : String
    getter title : String
    getter edge_taken_id : Int64?
    getter edge_label : String?

    def initialize(
      @node_id : Int64,
      @node_type : String,
      @title : String,
      @edge_taken_id : Int64? = nil,
      @edge_label : String? = nil,
    )
    end
  end

  struct SimulationResult
    include JSON::Serializable

    getter visited_path : Array(VisitedNode)
    getter evaluated_variables : Hash(String, Float64)
    getter evaluated_consumptions : Hash(String, Float64)
    getter resource_availability : Hash(String, Float64)
    getter blocked_options : Array(JSON::Any)
    getter required_decisions : Array(String)
    getter warnings : Array(String)
    getter forced_routes : Array(String)
    getter rule_report : RuleEngineService::EvaluationReport
    getter cost : CostService::CostResult
    getter lead_time : LeadTimeService::LeadTimeResult
    getter errors : Array(String)

    def initialize(
      @visited_path : Array(VisitedNode),
      @evaluated_variables : Hash(String, Float64),
      @evaluated_consumptions : Hash(String, Float64),
      @resource_availability : Hash(String, Float64),
      @blocked_options : Array(JSON::Any),
      @required_decisions : Array(String),
      @warnings : Array(String),
      @forced_routes : Array(String),
      @rule_report : RuleEngineService::EvaluationReport,
      @cost : CostService::CostResult,
      @lead_time : LeadTimeService::LeadTimeResult,
      @errors : Array(String),
    )
    end
  end

  def self.run(
    version_id : Int64,
    inputs : Hash(String, JSON::Any),
    resource_overrides : Hash(String, Float64) = {} of String => Float64,
  ) : SimulationResult
    errors = [] of String
    version = ProductVersionQuery.new.id(version_id).preload_product.first
    workshop_id = version.product.workshop_id

    decisions = ProductDecisionQuery.new.product_version_id(version_id).sort_order.asc_order.results
    variables = ProductVariableQuery.new.product_version_id(version_id).eval_order.asc_order.results
    consumptions = ProductResourceConsumptionQuery.new.product_version_id(version_id).preload_resource.results
    cost_model = CostModelQuery.new.product_version_id(version_id).first?
    stages = ProductionStageQuery.new.product_version_id(version_id).sort_order.asc_order.results
    nodes = GraphNodeQuery.new.product_version_id(version_id).id.asc_order.results
    edges = GraphEdgeQuery.new.product_version_id(version_id).priority.asc_order.id.asc_order.results
    resources = ResourceQuery.new.workshop_id(workshop_id).preload_resource_lots.results

    resources_by_name = {} of String => Resource
    resources_by_id = {} of Int64 => Resource
    resource_avail = {} of String => Float64

    resources.each do |res|
      resources_by_name[res.internal_name] = res
      resources_by_id[res.id] = res
      if ov = resource_overrides[res.internal_name]?
        resource_avail[res.internal_name] = ov
      elsif res.capacidad?
        cap = res.capacity_per_week
        resource_avail[res.internal_name] = (cap && cap > 0.0) ? cap : 40.0
      else
        stock = res.resource_lots.select { |lot| lot.active? && !lot.expired? }.sum { |lot| Math.max(0.0, lot.quantity) }
        resource_avail[res.internal_name] = stock
      end
    end

    # Mapa numérico para ExpressionEvaluator (d.* y v.*)
    numeric_env = {} of String => Float64
    decision_values = {} of String => JSON::Any
    option_tags = {} of String => Array(String)

    decisions.each do |dec|
      if val = inputs[dec.key]?
        decision_values[dec.key] = val
        if num = val.as_f? || val.as_i?.try(&.to_f64)
          numeric_env["d.#{dec.key}"] = num
        elsif str = val.as_s?
          if parsed = str.to_f64?
            numeric_env["d.#{dec.key}"] = parsed
          end
          if dec.decision_type == "opciones"
            if opts = dec.options_json.try(&.as_a?)
              opts.each do |o|
                if o["clave"]?.try(&.as_s?) == str
                  if tags = o["etiquetas"]?.try(&.as_a?)
                    option_tags[dec.key] = tags.compact_map(&.as_s?)
                  end
                end
              end
            end
          end
        end
      end
    end

    # Evaluar variables derivadas en orden topológico
    evaluated_vars = {} of String => Float64
    variables.each do |var|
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

    # Evaluar consumos de recursos
    evaluated_cons = {} of String => Float64
    consumptions.each do |cons|
      begin
        qty = ExpressionEvaluator.evaluate(cons.expression, numeric_env)
        evaluated_cons[cons.resource.internal_name] = Math.max(0.0, qty).round(4)
      rescue ex
        evaluated_cons[cons.resource.internal_name] = 0.0
        errors << "Consumo r.#{cons.resource.internal_name}: #{ex.message}"
      end
    end

    # Contexto para el lenguaje AST de reglas y aristas
    eval_ctx = Core::Language::EvaluationContext.new(
      decisions: decision_values,
      decision_tags: option_tags,
      variables: evaluated_vars,
      resources_available: resource_avail,
      resources_free: resource_avail,
      resource_consumptions: evaluated_cons
    )

    # Evaluar reglas
    rule_report = RuleEngineService.evaluate_version(version_id, eval_ctx)

    blocked_options = [] of JSON::Any
    required_decisions = [] of String
    warnings = [] of String
    forced_routes = [] of String

    rule_report.triggered_actions.each do |act|
      case act.action_type
      when "bloquear_opcion"
        blocked_options << act.params_json
      when "exigir_decision"
        if dk = p_str(act.params_json, "decision_key") || p_str(act.params_json, "decision")
          required_decisions << dk unless required_decisions.includes?(dk)
        end
      when "aviso"
        if msg = p_str(act.params_json, "message") || p_str(act.params_json, "mensaje")
          warnings << msg
        end
      when "forzar_ruta"
        if rt = p_str(act.params_json, "target_node_key") || p_str(act.params_json, "ruta") || p_str(act.params_json, "nodo")
          forced_routes << rt
        end
      end
    end

    # Aviso automático de suficiencia de stock en la simulación (incluyendo sustitutos)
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

    # Recorrer grafo desde 'inicio'
    visited_path = traverse_graph(nodes, edges, eval_ctx, forced_routes, errors)

    # Plazo y Costos
    lead_time = LeadTimeService.calculate(
      stages: stages,
      eval_values: numeric_env,
      resources_by_id: resources_by_id,
      resource_overrides: resource_overrides,
      triggered_actions: rule_report.triggered_actions
    )

    cost = CostService.calculate(
      cost_model: cost_model,
      consumptions: evaluated_cons,
      resources_by_name: resources_by_name,
      total_stage_hours: lead_time.total_work_hours,
      triggered_actions: rule_report.triggered_actions
    )

    SimulationResult.new(
      visited_path: visited_path,
      evaluated_variables: evaluated_vars,
      evaluated_consumptions: evaluated_cons,
      resource_availability: resource_avail,
      blocked_options: blocked_options,
      required_decisions: required_decisions,
      warnings: warnings,
      forced_routes: forced_routes,
      rule_report: rule_report,
      cost: cost,
      lead_time: lead_time,
      errors: errors
    )
  end

  private def self.p_str(json : JSON::Any, key : String) : String?
    json[key]?.try(&.as_s?).try { |s| s.strip.empty? ? nil : s }
  end

  private def self.traverse_graph(
    nodes : Array(GraphNode),
    edges : Array(GraphEdge),
    ctx : Core::Language::EvaluationContext,
    forced_routes : Array(String),
    errors : Array(String),
  ) : Array(VisitedNode)
    path = [] of VisitedNode
    start = nodes.find { |n| n.node_type == "inicio" }
    return path if start.nil?

    nodes_by_id = {} of Int64 => GraphNode
    nodes.each { |n| nodes_by_id[n.id] = n }

    outgoing = Hash(Int64, Array(GraphEdge)).new { |h, k| h[k] = [] of GraphEdge }
    edges.each { |e| outgoing[e.source_node_id] << e }

    current = start
    steps = 0
    max_steps = 100

    while current && steps < max_steps
      steps += 1
      outs = outgoing[current.id].sort_by { |e| {e.is_default ? 1 : 0, e.priority, e.id} }

      chosen : GraphEdge? = nil

      if current.node_type != "fin" && !outs.empty?
        # Verificar si una regla forzó una ruta por título de nodo destino o etiqueta de arista
        if !forced_routes.empty?
          chosen = outs.find do |e|
            target = nodes_by_id[e.target_node_id]?
            forced_routes.includes?(e.label || "") || (target && forced_routes.includes?(target.title))
          end
        end

        if chosen.nil?
          outs.each do |edge|
            next if edge.is_default
            if cond_json = edge.condition_json
              unless cond_json.raw.nil?
                begin
                  cond = Core::Language::Condition.from_json(cond_json.to_json)
                  matched, _ = Core::Language::Evaluator.evaluate(cond, ctx)
                  if matched
                    chosen = edge
                    break
                  end
                rescue ex
                  errors << "Error evaluando arista ##{edge.id}: #{ex.message}"
                end
              else
                chosen = edge
                break
              end
            else
              chosen = edge
              break
            end
          end
        end

        chosen ||= outs.find(&.is_default)
      end

      path << VisitedNode.new(
        node_id: current.id,
        node_type: current.node_type,
        title: current.title,
        edge_taken_id: chosen.try(&.id),
        edge_label: chosen.try(&.label)
      )

      break if current.node_type == "fin" || chosen.nil?
      current = nodes_by_id[chosen.target_node_id]?
    end

    if steps >= max_steps
      errors << "Posible bucle infinito detectado al recorrer el grafo (límite de #{max_steps} pasos)."
    end

    path
  end
end
