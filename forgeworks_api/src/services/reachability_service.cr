require "json"

class ReachabilityService
  struct EdgeTrace
    include JSON::Serializable

    getter source_node_id : Int64
    getter edge_id : Int64
    getter target_node_id : Int64
    getter label : String?
    getter is_default : Bool
    getter matched : Bool
    getter forced : Bool
    getter trace : Core::Language::EvaluationTrace?

    def initialize(
      @source_node_id : Int64,
      @edge_id : Int64,
      @target_node_id : Int64,
      @label : String?,
      @is_default : Bool,
      @matched : Bool,
      @forced : Bool = false,
      @trace : Core::Language::EvaluationTrace? = nil,
    )
    end
  end

  struct CompletedStepRecord
    include JSON::Serializable

    getter node_id : Int64
    getter title : String
    getter answered_keys : Array(String)
    getter status : String # "completed" | "invalidated"
    getter invalidation_reason : String?

    def initialize(
      @node_id : Int64,
      @title : String,
      @answered_keys : Array(String),
      @status : String = "completed",
      @invalidation_reason : String? = nil,
    )
    end
  end

  struct InvalidatedStepInfo
    include JSON::Serializable

    getter node_id : Int64
    getter title : String
    getter decision_key : String?
    getter reason : String

    def initialize(@node_id : Int64, @title : String, @decision_key : String?, @reason : String)
    end
  end

  struct DiscardedStepInfo
    include JSON::Serializable

    getter node_id : Int64
    getter title : String
    getter removed_keys : Array(String)
    getter reason : String

    def initialize(@node_id : Int64, @title : String, @removed_keys : Array(String), @reason : String)
    end
  end

  struct ReachabilityResult
    getter reachable_nodes : Array(SnapshotLoader::SnapshotNode)
    getter edge_traces : Array(EdgeTrace)
    getter updated_completed_steps : Array(CompletedStepRecord)
    getter invalidated_steps : Array(InvalidatedStepInfo)
    getter discarded_steps : Array(DiscardedStepInfo)
    getter cleaned_answers : Hash(String, JSON::Any)
    getter next_node_id : Int64?
    getter reached_end : Bool

    def initialize(
      @reachable_nodes : Array(SnapshotLoader::SnapshotNode),
      @edge_traces : Array(EdgeTrace),
      @updated_completed_steps : Array(CompletedStepRecord),
      @invalidated_steps : Array(InvalidatedStepInfo),
      @discarded_steps : Array(DiscardedStepInfo),
      @cleaned_answers : Hash(String, JSON::Any),
      @next_node_id : Int64?,
      @reached_end : Bool,
    )
    end
  end

  # Recorre el grafo desde inicio con el contexto actual encadenando nodos no interactivos
  # (inicio, bifurcacion, produccion si no requiere input) y devolviendo la ruta alcanzable completa.
  def self.trace_reachable_path(
    snapshot : SnapshotLoader::LoadedSnapshot,
    eval_output : SnapshotEvaluator::EvalOutput,
  ) : {Array(SnapshotLoader::SnapshotNode), Array(EdgeTrace)}
    path = [] of SnapshotLoader::SnapshotNode
    traces = [] of EdgeTrace

    start = snapshot.start_node
    return {path, traces} if start.nil?

    current : SnapshotLoader::SnapshotNode? = start
    visited_guard = Hash(Int64, Int32).new(0)
    steps = 0
    max_steps = 100

    while current && steps < max_steps
      steps += 1
      visited_guard[current.id] += 1
      break if visited_guard[current.id] > 3

      path << current
      break if current.node_type == "fin"

      outs = snapshot.outgoing_edges[current.id]? || [] of SnapshotLoader::SnapshotEdge
      break if outs.empty?

      chosen, node_traces = select_outgoing_edge(snapshot, current, outs, eval_output)
      traces.concat(node_traces)

      break if chosen.nil?
      current = snapshot.nodes_by_id[chosen.target_node_id]?
    end

    {path, traces}
  end

  # Dado un nodo de partida, avanza a través de nodos no interactivos (inicio, bifurcacion, produccion)
  # hasta detenerse en el primer nodo interactivo (paso, cotizacion, fin).
  def self.find_first_interactive_node(
    snapshot : SnapshotLoader::LoadedSnapshot,
    eval_output : SnapshotEvaluator::EvalOutput,
  ) : {SnapshotLoader::SnapshotNode?, Array(EdgeTrace)}
    path, traces = trace_reachable_path(snapshot, eval_output)
    interactive = path.find(&.interactive?)
    {interactive || path.last?, traces}
  end

  # Reconstruye alcanzabilidad desde inicio, limpia respuestas de pasos que dejaron de ser alcanzables (Caso A),
  # detecta pasos alcanzables cuyas respuestas quedaron invalidadas por reglas activas (Caso B),
  # y determina el siguiente nodo activo (priorizando el primer paso invalidado).
  def self.reconcile(
    snapshot : SnapshotLoader::LoadedSnapshot,
    eval_output : SnapshotEvaluator::EvalOutput,
    answers : Hash(String, JSON::Any),
    completed_steps : Array(CompletedStepRecord),
    just_submitted_node_id : Int64? = nil,
  ) : ReachabilityResult
    reachable_nodes, edge_traces = trace_reachable_path(snapshot, eval_output)
    reachable_ids = reachable_nodes.map(&.id).to_set

    cleaned_answers = answers.dup
    discarded = [] of DiscardedStepInfo
    invalidated = [] of InvalidatedStepInfo
    kept_completed = [] of CompletedStepRecord

    # Mapa rápido de pasos completados previos
    completed_by_id = {} of Int64 => CompletedStepRecord
    completed_steps.each { |cs| completed_by_id[cs.node_id] = cs }

    # Caso A: Pasos previamente completados que ya no pertenecen al camino alcanzable
    completed_steps.each do |cs|
      unless reachable_ids.includes?(cs.node_id)
        removed_keys = [] of String
        cs.answered_keys.each do |k|
          if cleaned_answers.has_key?(k)
            cleaned_answers.delete(k)
            removed_keys << k
          end
        end
        discarded << DiscardedStepInfo.new(
          node_id: cs.node_id,
          title: cs.title,
          removed_keys: removed_keys,
          reason: "El paso '#{cs.title}' dejó de ser alcanzable tras los cambios realizados."
        )
      end
    end

    # Caso B: Evaluar pasos alcanzables que estaban completados en orden del camino
    first_invalidated_node_id : Int64? = nil
    first_uncompleted_interactive_id : Int64? = nil

    reachable_nodes.each do |node|
      next unless node.interactive?

      if prev = completed_by_id[node.id]?
        if node.node_type == "paso"
          step_decisions = snapshot.decisions_for_node(node)
          validation_errors = AnswerValidator.validate_step(
            decisions: step_decisions,
            answers: cleaned_answers,
            blocked_options: eval_output.blocked_options,
            required_decisions: eval_output.required_decisions
          )

          if !validation_errors.empty?
            first_err = validation_errors.first
            first_invalidated_node_id ||= node.id
            invalidated << InvalidatedStepInfo.new(
              node_id: node.id,
              title: node.title,
              decision_key: first_err.decision_key,
              reason: first_err.message
            )
            kept_completed << CompletedStepRecord.new(
              node_id: node.id,
              title: node.title,
              answered_keys: prev.answered_keys,
              status: "invalidated",
              invalidation_reason: first_err.message
            )
          else
            kept_completed << CompletedStepRecord.new(
              node_id: node.id,
              title: node.title,
              answered_keys: prev.answered_keys,
              status: "completed",
              invalidation_reason: nil
            )
          end
        else
          # cotizacion o fin ya completado
          kept_completed << CompletedStepRecord.new(
            node_id: node.id,
            title: node.title,
            answered_keys: prev.answered_keys,
            status: "completed",
            invalidation_reason: nil
          )
        end
      else
        first_uncompleted_interactive_id ||= node.id
      end
    end

    # Determinar el siguiente nodo activo:
    # 1. Si hay un paso invalidado (Caso B), devolver al cliente al primer paso invalidado.
    # 2. Si no, ir al primer nodo interactivo aún no completado en la ruta alcanzable.
    # 3. Si todos los nodos interactivos están completados (llegó a 'fin'), quedar en el último nodo ('fin').
    next_node_id = first_invalidated_node_id || first_uncompleted_interactive_id || reachable_nodes.last?.try(&.id)
    next_node = next_node_id.try { |nid| snapshot.nodes_by_id[nid]? }
    reached_end = next_node.try { |n| n.node_type == "fin" } || false

    ReachabilityResult.new(
      reachable_nodes: reachable_nodes,
      edge_traces: edge_traces,
      updated_completed_steps: kept_completed,
      invalidated_steps: invalidated,
      discarded_steps: discarded,
      cleaned_answers: cleaned_answers,
      next_node_id: next_node_id,
      reached_end: reached_end
    )
  end

  def self.parse_completed_steps(raw : JSON::Any) : Array(CompletedStepRecord)
    result = [] of CompletedStepRecord
    if arr = raw.as_a?
      arr.each do |item|
        nid = item["node_id"]?.try(&.as_i64?)
        next unless nid
        title = item["title"]?.try(&.as_s?) || ""
        keys = item["answered_keys"]?.try(&.as_a?).try(&.compact_map(&.as_s?)) || [] of String
        status = item["status"]?.try(&.as_s?) || "completed"
        reason = item["invalidation_reason"]?.try(&.as_s?)
        result << CompletedStepRecord.new(nid, title, keys, status, reason)
      end
    end
    result
  end

  private def self.select_outgoing_edge(
    snapshot : SnapshotLoader::LoadedSnapshot,
    current : SnapshotLoader::SnapshotNode,
    outs : Array(SnapshotLoader::SnapshotEdge),
    eval_output : SnapshotEvaluator::EvalOutput,
  ) : {SnapshotLoader::SnapshotEdge?, Array(EdgeTrace)}
    traces = [] of EdgeTrace
    chosen : SnapshotLoader::SnapshotEdge? = nil

    # 1. Prioridad a rutas forzadas por reglas activas (forzar_ruta)
    if !eval_output.forced_routes.empty?
      forced = outs.find do |e|
        target = snapshot.nodes_by_id[e.target_node_id]?
        eval_output.forced_routes.includes?(e.label || "") || (target && eval_output.forced_routes.includes?(target.title))
      end
      if forced
        traces << EdgeTrace.new(
          source_node_id: current.id,
          edge_id: forced.id,
          target_node_id: forced.target_node_id,
          label: forced.label,
          is_default: forced.is_default,
          matched: true,
          forced: true
        )
        return {forced, traces}
      end
    end

    # 2. Evaluar aristas no-default ordenadas por priority ascendente
    outs.each do |edge|
      next if edge.is_default
      if cond_json = edge.condition_json
        unless cond_json.raw.nil?
          begin
            cond = Core::Language::Condition.from_json(cond_json.to_json)
            matched, trace = Core::Language::Evaluator.evaluate(cond, eval_output.eval_context)
            traces << EdgeTrace.new(
              source_node_id: current.id,
              edge_id: edge.id,
              target_node_id: edge.target_node_id,
              label: edge.label,
              is_default: false,
              matched: matched,
              trace: trace
            )
            if matched
              chosen = edge
              break
            end
          rescue
            traces << EdgeTrace.new(
              source_node_id: current.id,
              edge_id: edge.id,
              target_node_id: edge.target_node_id,
              label: edge.label,
              is_default: false,
              matched: false
            )
          end
        else
          traces << EdgeTrace.new(
            source_node_id: current.id,
            edge_id: edge.id,
            target_node_id: edge.target_node_id,
            label: edge.label,
            is_default: false,
            matched: true
          )
          chosen = edge
          break
        end
      else
        traces << EdgeTrace.new(
          source_node_id: current.id,
          edge_id: edge.id,
          target_node_id: edge.target_node_id,
          label: edge.label,
          is_default: false,
          matched: true
        )
        chosen = edge
        break
      end
    end

    # 3. Respaldo: arista por defecto
    if chosen.nil?
      if def_edge = outs.find(&.is_default)
        traces << EdgeTrace.new(
          source_node_id: current.id,
          edge_id: def_edge.id,
          target_node_id: def_edge.target_node_id,
          label: def_edge.label,
          is_default: true,
          matched: true
        )
        chosen = def_edge
      end
    end

    {chosen, traces}
  end
end
