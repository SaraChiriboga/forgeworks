class Api::Graph::Show < ApiAction
  include Api::Auth::RequireAuthToken
  before require_workshop

  get "/api/product_versions/:version_id/graph" do
    version = ProductVersionQuery.new.id(version_id.to_i64).preload_product.first?
    if version.nil? || version.product.workshop_id != current_workshop.id
      return json({error: "Versión no encontrada"}, status: 404)
    end

    nodes = GraphNodeQuery.new.product_version_id(version.id).id.asc_order.results
    edges = GraphEdgeQuery.new.product_version_id(version.id).priority.asc_order.id.asc_order.results
    diagnostics = GraphDiagnosticsService.analyze(nodes, edges)

    json({
      nodes: nodes.map do |n|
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
      edges: edges.map do |e|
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
