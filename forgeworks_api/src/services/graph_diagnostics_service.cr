require "json"

class GraphDiagnosticsService
  struct DiagnosticIssue
    include JSON::Serializable

    getter severity : String # "error" | "warning"
    getter code : String
    getter message : String
    getter node_id : Int64?

    def initialize(@severity : String, @code : String, @message : String, @node_id : Int64? = nil)
    end
  end

  struct DiagnosticsReport
    include JSON::Serializable

    getter unreachable_node_ids : Array(Int64)
    getter dead_end_node_ids : Array(Int64)
    getter incomplete_branch_node_ids : Array(Int64)
    getter dependencies : Hash(String, Array(String))
    getter issues : Array(DiagnosticIssue)

    def initialize(
      @unreachable_node_ids : Array(Int64),
      @dead_end_node_ids : Array(Int64),
      @incomplete_branch_node_ids : Array(Int64),
      @dependencies : Hash(String, Array(String)),
      @issues : Array(DiagnosticIssue),
    )
    end
  end

  def self.analyze(nodes : Array(GraphNode), edges : Array(GraphEdge)) : DiagnosticsReport
    issues = [] of DiagnosticIssue
    unreachable = [] of Int64
    dead_ends = [] of Int64
    incomplete_branches = [] of Int64
    deps = Hash(String, Array(String)).new

    start_nodes = nodes.select { |n| n.node_type == "inicio" }
    end_nodes = nodes.select { |n| n.node_type == "fin" }

    if start_nodes.empty?
      issues << DiagnosticIssue.new("error", "MISSING_START", "El grafo debe tener un nodo de tipo 'inicio'.")
    elsif start_nodes.size > 1
      issues << DiagnosticIssue.new("error", "MULTIPLE_START", "El grafo solo puede tener un nodo de tipo 'inicio'.")
    end

    if end_nodes.empty?
      issues << DiagnosticIssue.new("error", "MISSING_END", "El grafo debe tener al menos un nodo de tipo 'fin'.")
    end

    outgoing = Hash(Int64, Array(GraphEdge)).new { |h, k| h[k] = [] of GraphEdge }
    edges.each { |e| outgoing[e.source_node_id] << e }

    # BFS desde inicio
    visited = Set(Int64).new
    queue = Deque(Int64).new
    start_nodes.each do |sn|
      visited.add(sn.id)
      queue.push(sn.id)
    end

    while !queue.empty?
      curr = queue.shift
      outgoing[curr].each do |edge|
        unless visited.includes?(edge.target_node_id)
          visited.add(edge.target_node_id)
          queue.push(edge.target_node_id)
        end
      end
    end

    nodes.each do |node|
      if !start_nodes.empty? && !visited.includes?(node.id)
        unreachable << node.id
        issues << DiagnosticIssue.new("warning", "UNREACHABLE_NODE", "El nodo '#{node.title}' es inalcanzable desde inicio.", node.id)
      end

      outs = outgoing[node.id]
      if node.node_type != "fin" && outs.empty?
        dead_ends << node.id
        issues << DiagnosticIssue.new("error", "DEAD_END_NODE", "El nodo '#{node.title}' no tiene aristas salientes.", node.id)
      end

      if node.node_type == "bifurcacion"
        defaults = outs.select(&.is_default)
        if defaults.empty?
          incomplete_branches << node.id
          issues << DiagnosticIssue.new("error", "INCOMPLETE_BRANCH", "La bifurcación '#{node.title}' requiere una arista por defecto.", node.id)
        elsif defaults.size > 1
          incomplete_branches << node.id
          issues << DiagnosticIssue.new("error", "MULTIPLE_DEFAULT_EDGES", "La bifurcación '#{node.title}' tiene más de una arista por defecto.", node.id)
        end
      end
    end

    # Extraer dependencias en vivo de aristas condicionadas
    edges.each do |edge|
      if cond_json = edge.condition_json
        next if cond_json.raw.nil?
        begin
          cond = Core::Language::Condition.from_json(cond_json.to_json)
          refs = Core::Language::AstReferenceExtractor.extract(cond)
          edge_deps = [] of String
          refs.decisions.each { |d| edge_deps << "d.#{d}" }
          refs.variables.each { |v| edge_deps << "v.#{v}" }
          refs.resources.each { |r| edge_deps << "r.#{r}" }
          deps["edge:#{edge.id}"] = edge_deps.uniq unless edge_deps.empty?
        rescue
          issues << DiagnosticIssue.new("error", "INVALID_EDGE_CONDITION", "La arista ##{edge.id} tiene una condición AST inválida.", edge.source_node_id)
        end
      end
    end

    DiagnosticsReport.new(
      unreachable_node_ids: unreachable,
      dead_end_node_ids: dead_ends,
      incomplete_branch_node_ids: incomplete_branches,
      dependencies: deps,
      issues: issues
    )
  end
end
