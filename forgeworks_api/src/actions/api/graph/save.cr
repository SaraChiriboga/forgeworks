class Api::Graph::Save < ApiAction
  include Api::Auth::RequireAuthToken
  before require_workshop

  put "/api/product_versions/:version_id/graph" do
    version = ProductVersionQuery.new.id(version_id.to_i64).preload_product.first?
    if version.nil? || version.product.workshop_id != current_workshop.id
      return json({error: "Versión no encontrada"}, status: 404)
    end

    unless version.draft?
      return json({error: "No se puede modificar una versión publicada"}, status: 422)
    end

    body = params.from_json
    raw_nodes = body["nodes"]?.try(&.as_a?) || [] of JSON::Any
    raw_edges = body["edges"]?.try(&.as_a?) || [] of JSON::Any

    saved_nodes = [] of GraphNode
    saved_edges = [] of GraphEdge
    error_msg : String? = nil

    AppDatabase.transaction do
      GraphEdgeQuery.new.product_version_id(version.id).delete
      GraphNodeQuery.new.product_version_id(version.id).delete

      id_map = {} of String => Int64

      raw_nodes.each do |rn|
        client_key = rn["client_id"]?.try(&.as_s?) || rn["id"]?.try(&.to_s) || ""
        node_type = rn["node_type"]?.try(&.as_s?) || "paso"
        title = rn["title"]?.try(&.as_s?) || "Nodo"
        dec_ids = rn["decision_ids_json"]? || JSON::Any.new([] of JSON::Any)
        stage_id = rn["stage_id"]?.try(&.as_i64?)
        config = rn["config_json"]? || JSON::Any.new({} of String => JSON::Any)
        pos_x = rn["pos_x"]?.try { |v| v.as_f? || v.as_i?.try(&.to_f64) } || 0.0
        pos_y = rn["pos_y"]?.try { |v| v.as_f? || v.as_i?.try(&.to_f64) } || 0.0

        SaveGraphNode.create(
          product_version_id: version.id,
          node_type: node_type,
          title: title,
          decision_ids_json: dec_ids,
          stage_id: stage_id,
          config_json: config,
          pos_x: pos_x,
          pos_y: pos_y
        ) do |op, node|
          if op.saved? && node
            saved_nodes << node
            id_map[client_key] = node.id unless client_key.empty?
            id_map[node.id.to_s] = node.id
          else
            error_msg = "Nodo '#{title}': #{op.errors}"
          end
        end
        break if error_msg
      end

      unless error_msg
        raw_edges.each do |re|
          src_key = re["source_client_id"]?.try(&.as_s?) || re["source_node_id"]?.try(&.to_s) || ""
          tgt_key = re["target_client_id"]?.try(&.as_s?) || re["target_node_id"]?.try(&.to_s) || ""
          src_id = id_map[src_key]?
          tgt_id = id_map[tgt_key]?
          next unless src_id && tgt_id

          cond = re["condition_json"]?
          cond = nil if cond && cond.raw.nil?
          label = re["label"]?.try(&.as_s?)
          priority = re["priority"]?.try(&.as_i?) || 10
          is_default = re["is_default"]?.try(&.as_bool?) || false

          SaveGraphEdge.create(
            product_version_id: version.id,
            source_node_id: src_id,
            target_node_id: tgt_id,
            label: label,
            condition_json: cond,
            priority: priority,
            is_default: is_default
          ) do |op, edge|
            if op.saved? && edge
              saved_edges << edge
            else
              error_msg = "Arista: #{op.errors}"
            end
          end
          break if error_msg
        end
      end

      AppDatabase.rollback if error_msg
    end

    if err = error_msg
      return json({error: err}, status: 422)
    end

    diagnostics = GraphDiagnosticsService.analyze(saved_nodes, saved_edges)
    json({
      nodes: saved_nodes.map do |n|
        {
          id:                n.id,
          product_version_id: n.product_version_id,
          node_type:         n.node_type,
          title:             n.title,
          decision_ids_json: n.decision_ids_json,
          stage_id:          n.stage_id,
          config_json:       n.config_json,
          pos_x:             n.pos_x,
          pos_y:             n.pos_y,
        }
      end,
      edges: saved_edges.map do |e|
        {
          id:                 e.id,
          product_version_id: e.product_version_id,
          source_node_id:     e.source_node_id,
          target_node_id:     e.target_node_id,
          label:              e.label,
          condition_json:     e.condition_json,
          priority:           e.priority,
          is_default:         e.is_default,
        }
      end,
      diagnostics: diagnostics,
    })
  end
end
