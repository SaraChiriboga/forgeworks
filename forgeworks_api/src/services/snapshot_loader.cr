require "json"

class SnapshotLoader
  struct SnapshotOption
    include JSON::Serializable

    getter clave : String
    getter etiqueta : String
    getter etiquetas : Array(String)

    def initialize(@clave : String, @etiqueta : String, @etiquetas : Array(String) = [] of String)
    end
  end

  struct SnapshotDecision
    include JSON::Serializable

    getter id : Int64
    getter key : String
    getter label : String
    getter decision_type : String
    getter unit : String?
    getter required : Bool
    getter sort_order : Int32
    getter options_json : JSON::Any?
    getter validation_rules : JSON::Any?

    def initialize(
      @id : Int64,
      @key : String,
      @label : String,
      @decision_type : String,
      @unit : String?,
      @required : Bool,
      @sort_order : Int32,
      @options_json : JSON::Any?,
      @validation_rules : JSON::Any?,
    )
    end

    def parsed_options : Array(SnapshotOption)
      result = [] of SnapshotOption
      if arr = options_json.try(&.as_a?)
        arr.each do |item|
          clave = item["clave"]?.try(&.as_s?) || ""
          etiqueta = item["etiqueta"]?.try(&.as_s?) || clave
          tags = item["etiquetas"]?.try(&.as_a?).try(&.compact_map(&.as_s?)) || [] of String
          result << SnapshotOption.new(clave, etiqueta, tags) unless clave.empty?
        end
      end
      result
    end
  end

  struct SnapshotVariable
    include JSON::Serializable

    getter key : String
    getter expression : String
    getter eval_order : Int32

    def initialize(@key : String, @expression : String, @eval_order : Int32)
    end
  end

  struct SnapshotConsumption
    include JSON::Serializable

    getter resource_id : Int64
    getter resource_internal_name : String
    getter expression : String

    def initialize(@resource_id : Int64, @resource_internal_name : String, @expression : String)
    end
  end

  struct SnapshotCostModel
    include JSON::Serializable

    getter components_json : JSON::Any
    getter margin_min_bp : Int32
    getter margin_target_bp : Int32
    getter craft_premium_cents : Int64
    getter range_band_bp : Int32
    getter rounding_step_cents : Int64
    getter breakdown_visibility : String

    def initialize(
      @components_json : JSON::Any,
      @margin_min_bp : Int32,
      @margin_target_bp : Int32,
      @craft_premium_cents : Int64,
      @range_band_bp : Int32,
      @rounding_step_cents : Int64,
      @breakdown_visibility : String,
    )
    end
  end

  struct SnapshotStage
    include JSON::Serializable

    getter id : Int64
    getter name : String
    getter hours_expr : String
    getter wait_hours_expr : String
    getter capacity_resource_id : Int64?
    getter sort_order : Int32

    def initialize(
      @id : Int64,
      @name : String,
      @hours_expr : String,
      @wait_hours_expr : String,
      @capacity_resource_id : Int64?,
      @sort_order : Int32,
    )
    end
  end

  struct SnapshotRuleAction
    include JSON::Serializable

    getter action_type : String
    getter params_json : JSON::Any
    getter sort_order : Int32

    def initialize(@action_type : String, @params_json : JSON::Any, @sort_order : Int32)
    end
  end

  struct SnapshotRule
    include JSON::Serializable

    getter id : Int64
    getter name : String
    getter priority : Int32
    getter is_active : Bool
    getter condition_json : JSON::Any
    getter actions : Array(SnapshotRuleAction)

    def initialize(
      @id : Int64,
      @name : String,
      @priority : Int32,
      @is_active : Bool,
      @condition_json : JSON::Any,
      @actions : Array(SnapshotRuleAction),
    )
    end
  end

  struct SnapshotNode
    include JSON::Serializable

    getter id : Int64
    getter node_type : String
    getter title : String
    getter decision_ids : Array(Int64)
    getter stage_id : Int64?
    getter config_json : JSON::Any?
    getter pos_x : Float64
    getter pos_y : Float64

    def initialize(
      @id : Int64,
      @node_type : String,
      @title : String,
      @decision_ids : Array(Int64),
      @stage_id : Int64?,
      @config_json : JSON::Any?,
      @pos_x : Float64,
      @pos_y : Float64,
    )
    end

    def interactive? : Bool
      node_type == "paso" || node_type == "cotizacion" || node_type == "fin"
    end
  end

  struct SnapshotEdge
    include JSON::Serializable

    getter id : Int64
    getter source_node_id : Int64
    getter target_node_id : Int64
    getter label : String?
    getter condition_json : JSON::Any?
    getter priority : Int32
    getter is_default : Bool

    def initialize(
      @id : Int64,
      @source_node_id : Int64,
      @target_node_id : Int64,
      @label : String?,
      @condition_json : JSON::Any?,
      @priority : Int32,
      @is_default : Bool,
    )
    end
  end

  struct LoadedSnapshot
    getter product_id : Int64
    getter version_number : Int32
    getter decisions : Array(SnapshotDecision)
    getter decisions_by_id : Hash(Int64, SnapshotDecision)
    getter decisions_by_key : Hash(String, SnapshotDecision)
    getter variables : Array(SnapshotVariable)
    getter consumptions : Array(SnapshotConsumption)
    getter cost_model : SnapshotCostModel?
    getter stages : Array(SnapshotStage)
    getter rules : Array(SnapshotRule)
    getter nodes : Array(SnapshotNode)
    getter nodes_by_id : Hash(Int64, SnapshotNode)
    getter edges : Array(SnapshotEdge)
    getter outgoing_edges : Hash(Int64, Array(SnapshotEdge))

    def initialize(
      @product_id : Int64,
      @version_number : Int32,
      @decisions : Array(SnapshotDecision),
      @variables : Array(SnapshotVariable),
      @consumptions : Array(SnapshotConsumption),
      @cost_model : SnapshotCostModel?,
      @stages : Array(SnapshotStage),
      @rules : Array(SnapshotRule),
      @nodes : Array(SnapshotNode),
      @edges : Array(SnapshotEdge),
    )
      @decisions_by_id = {} of Int64 => SnapshotDecision
      @decisions_by_key = {} of String => SnapshotDecision
      @decisions.each do |d|
        @decisions_by_id[d.id] = d
        @decisions_by_key[d.key] = d
      end

      @nodes_by_id = {} of Int64 => SnapshotNode
      @nodes.each { |n| @nodes_by_id[n.id] = n }

      @outgoing_edges = Hash(Int64, Array(SnapshotEdge)).new { |h, k| h[k] = [] of SnapshotEdge }
      @edges.each { |e| @outgoing_edges[e.source_node_id] << e }
      @outgoing_edges.each_value do |list|
        list.sort_by! { |e| {e.is_default ? 1 : 0, e.priority, e.id} }
      end
    end

    def start_node : SnapshotNode?
      @nodes.find { |n| n.node_type == "inicio" }
    end

    def decisions_for_node(node : SnapshotNode) : Array(SnapshotDecision)
      node.decision_ids.compact_map { |did| @decisions_by_id[did]? }
    end
  end

  class SnapshotError < Exception; end

  def self.load(version : ProductVersion) : LoadedSnapshot
    raw = version.schema_snapshot
    raise SnapshotError.new("La versión v#{version.version_number} no tiene un schema_snapshot publicado") unless raw
    parse(raw)
  end

  def self.parse(raw : JSON::Any) : LoadedSnapshot
    product_id = raw["product_id"]?.try(&.as_i64?) || 0_i64
    version_number = raw["version_number"]?.try(&.as_i?) || 1

    decisions = [] of SnapshotDecision
    if arr = raw["decisions"]?.try(&.as_a?)
      arr.each do |d|
        decisions << SnapshotDecision.new(
          id: d["id"].as_i64,
          key: d["key"].as_s,
          label: d["label"].as_s,
          decision_type: d["decision_type"].as_s,
          unit: d["unit"]?.try(&.as_s?),
          required: d["required"]?.try(&.as_bool?) != false,
          sort_order: d["sort_order"]?.try(&.as_i?) || 0,
          options_json: d["options_json"]?,
          validation_rules: d["validation_rules"]?
        )
      end
    end
    decisions.sort_by! { |d| {d.sort_order, d.id} }

    variables = [] of SnapshotVariable
    if arr = raw["variables"]?.try(&.as_a?)
      arr.each do |v|
        variables << SnapshotVariable.new(
          key: v["key"].as_s,
          expression: v["expression"].as_s,
          eval_order: v["eval_order"]?.try(&.as_i?) || 0
        )
      end
    end
    variables.sort_by! { |v| {v.eval_order, v.key} }

    consumptions = [] of SnapshotConsumption
    if arr = raw["consumptions"]?.try(&.as_a?)
      arr.each do |c|
        consumptions << SnapshotConsumption.new(
          resource_id: c["resource_id"].as_i64,
          resource_internal_name: c["resource_internal_name"].as_s,
          expression: c["expression"].as_s
        )
      end
    end

    cost_model : SnapshotCostModel? = nil
    if cm = raw["cost_model"]?
      unless cm.raw.nil?
        cost_model = SnapshotCostModel.new(
          components_json: cm["components_json"]? || JSON::Any.new({} of String => JSON::Any),
          margin_min_bp: cm["margin_min_bp"]?.try(&.as_i?) || 1500,
          margin_target_bp: cm["margin_target_bp"]?.try(&.as_i?) || 3000,
          craft_premium_cents: cm["craft_premium_cents"]?.try(&.as_i64?) || 0_i64,
          range_band_bp: cm["range_band_bp"]?.try(&.as_i?) || 1000,
          rounding_step_cents: cm["rounding_step_cents"]?.try(&.as_i64?) || 100_i64,
          breakdown_visibility: cm["breakdown_visibility"]?.try(&.as_s?) || "summary"
        )
      end
    end

    stages = [] of SnapshotStage
    if arr = raw["production_stages"]?.try(&.as_a?)
      arr.each do |s|
        stages << SnapshotStage.new(
          id: s["id"].as_i64,
          name: s["name"].as_s,
          hours_expr: s["hours_expr"]?.try(&.as_s?) || "0",
          wait_hours_expr: s["wait_hours_expr"]?.try(&.as_s?) || "0",
          capacity_resource_id: s["capacity_resource_id"]?.try(&.as_i64?),
          sort_order: s["sort_order"]?.try(&.as_i?) || 0
        )
      end
    end
    stages.sort_by! { |s| {s.sort_order, s.id} }

    rules = [] of SnapshotRule
    if arr = raw["rules"]?.try(&.as_a?)
      arr.each_with_index do |r, idx|
        actions = [] of SnapshotRuleAction
        if acts = r["actions"]?.try(&.as_a?)
          acts.each do |a|
            actions << SnapshotRuleAction.new(
              action_type: a["action_type"].as_s,
              params_json: a["params_json"]? || JSON::Any.new({} of String => JSON::Any),
              sort_order: a["sort_order"]?.try(&.as_i?) || 0
            )
          end
        end
        actions.sort_by!(&.sort_order)

        rules << SnapshotRule.new(
          id: r["id"]?.try(&.as_i64?) || (idx + 1).to_i64,
          name: r["name"].as_s,
          priority: r["priority"]?.try(&.as_i?) || 0,
          is_active: r["is_active"]?.try(&.as_bool?) != false,
          condition_json: r["condition_json"]? || JSON::Any.new({} of String => JSON::Any),
          actions: actions
        )
      end
    end
    rules.sort_by! { |r| {r.priority, r.id} }

    nodes = [] of SnapshotNode
    if arr = raw["graph_nodes"]?.try(&.as_a?)
      arr.each do |n|
        dids = [] of Int64
        if d_arr = n["decision_ids_json"]?.try(&.as_a?)
          d_arr.each do |item|
            if id_val = item.as_i64? || item.as_i?.try(&.to_i64)
              dids << id_val
            end
          end
        end
        nodes << SnapshotNode.new(
          id: n["id"].as_i64,
          node_type: n["node_type"].as_s,
          title: n["title"].as_s,
          decision_ids: dids,
          stage_id: n["stage_id"]?.try(&.as_i64?),
          config_json: n["config_json"]?,
          pos_x: n["pos_x"]?.try(&.as_f?) || n["pos_x"]?.try(&.as_i?.try(&.to_f64)) || 0.0,
          pos_y: n["pos_y"]?.try(&.as_f?) || n["pos_y"]?.try(&.as_i?.try(&.to_f64)) || 0.0
        )
      end
    end

    edges = [] of SnapshotEdge
    if arr = raw["graph_edges"]?.try(&.as_a?)
      arr.each do |e|
        edges << SnapshotEdge.new(
          id: e["id"].as_i64,
          source_node_id: e["source_node_id"].as_i64,
          target_node_id: e["target_node_id"].as_i64,
          label: e["label"]?.try(&.as_s?),
          condition_json: e["condition_json"]?,
          priority: e["priority"]?.try(&.as_i?) || 0,
          is_default: e["is_default"]?.try(&.as_bool?) == true
        )
      end
    end

    LoadedSnapshot.new(
      product_id: product_id,
      version_number: version_number,
      decisions: decisions,
      variables: variables,
      consumptions: consumptions,
      cost_model: cost_model,
      stages: stages,
      rules: rules,
      nodes: nodes,
      edges: edges
    )
  end
end
