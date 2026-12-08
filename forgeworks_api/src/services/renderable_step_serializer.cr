require "json"

class RenderableStepSerializer
  struct RenderableOption
    include JSON::Serializable

    getter clave : String
    getter etiqueta : String
    getter etiquetas : Array(String)
    getter blocked : Bool
    getter block_reason : String?

    def initialize(
      @clave : String,
      @etiqueta : String,
      @etiquetas : Array(String),
      @blocked : Bool = false,
      @block_reason : String? = nil,
    )
    end
  end

  struct RenderableDecision
    include JSON::Serializable

    getter id : Int64
    getter key : String
    getter label : String
    getter decision_type : String
    getter unit : String?
    getter required : Bool
    getter required_by_rule : Bool
    getter current_value : JSON::Any?
    getter validation_rules : JSON::Any?
    getter options : Array(RenderableOption)

    def initialize(
      @id : Int64,
      @key : String,
      @label : String,
      @decision_type : String,
      @unit : String?,
      @required : Bool,
      @required_by_rule : Bool,
      @current_value : JSON::Any?,
      @validation_rules : JSON::Any?,
      @options : Array(RenderableOption),
    )
    end
  end

  struct ProgressStep
    include JSON::Serializable

    getter node_id : Int64
    getter title : String
    getter node_type : String
    getter status : String # "completed" | "current" | "upcoming" | "invalidated"
    getter clickable : Bool
    getter invalidation_reason : String?

    def initialize(
      @node_id : Int64,
      @title : String,
      @node_type : String,
      @status : String,
      @clickable : Bool,
      @invalidation_reason : String? = nil,
    )
    end
  end

  struct CurrentNodeInfo
    include JSON::Serializable

    getter id : Int64
    getter node_type : String
    getter title : String
    getter step_index : Int32
    getter total_steps : Int32
    getter editing_previous : Bool

    def initialize(
      @id : Int64,
      @node_type : String,
      @title : String,
      @step_index : Int32,
      @total_steps : Int32,
      @editing_previous : Bool = false,
    )
    end
  end

  struct PriceWhyEstimate
    include JSON::Serializable

    getter piso_cents : Int64
    getter objetivo_cents : Int64
    getter rango_bajo_cents : Int64
    getter rango_alto_cents : Int64
    getter costo_total_cents : Int64
    getter adjustments_cents : Int64
    getter breakdown_visibility : String
    getter desglose : Array(CostService::BreakdownItem)
    getter estimated_days : Int32
    getter total_work_hours : Float64
    getter total_wait_hours : Float64
    getter rule_extra_days : Float64
    getter stages : Array(LeadTimeService::StageProjection)

    def initialize(
      @piso_cents : Int64,
      @objetivo_cents : Int64,
      @rango_bajo_cents : Int64,
      @rango_alto_cents : Int64,
      @costo_total_cents : Int64,
      @adjustments_cents : Int64,
      @breakdown_visibility : String,
      @desglose : Array(CostService::BreakdownItem),
      @estimated_days : Int32,
      @total_work_hours : Float64,
      @total_wait_hours : Float64,
      @rule_extra_days : Float64,
      @stages : Array(LeadTimeService::StageProjection),
    )
    end
  end

  struct RenderableStep
    include JSON::Serializable

    getter instance_id : Int64
    getter workshop_id : Int64
    getter workshop_name : String
    getter product_id : Int64
    getter product_name : String
    getter product_code : String
    getter product_version_id : Int64
    getter version_number : Int32
    getter status : String
    getter current_node : CurrentNodeInfo?
    getter decisions : Array(RenderableDecision)
    getter steps_progress : Array(ProgressStep)
    getter invalidated_steps : Array(ReachabilityService::InvalidatedStepInfo)
    getter discarded_steps : Array(ReachabilityService::DiscardedStepInfo)
    getter warnings : Array(String)
    getter estimate : PriceWhyEstimate
    getter answers : Hash(String, JSON::Any)
    getter evaluated_variables : Hash(String, Float64)
    getter events_count : Int64

    def initialize(
      @instance_id : Int64,
      @workshop_id : Int64,
      @workshop_name : String,
      @product_id : Int64,
      @product_name : String,
      @product_code : String,
      @product_version_id : Int64,
      @version_number : Int32,
      @status : String,
      @current_node : CurrentNodeInfo?,
      @decisions : Array(RenderableDecision),
      @steps_progress : Array(ProgressStep),
      @invalidated_steps : Array(ReachabilityService::InvalidatedStepInfo),
      @discarded_steps : Array(ReachabilityService::DiscardedStepInfo),
      @warnings : Array(String),
      @estimate : PriceWhyEstimate,
      @answers : Hash(String, JSON::Any),
      @evaluated_variables : Hash(String, Float64),
      @events_count : Int64,
    )
    end
  end

  def self.build(
    instance : Instance,
    workshop : Workshop,
    product : Product,
    version : ProductVersion,
    snapshot : SnapshotLoader::LoadedSnapshot,
    eval_output : SnapshotEvaluator::EvalOutput,
    reachable_nodes : Array(SnapshotLoader::SnapshotNode),
    completed_steps : Array(ReachabilityService::CompletedStepRecord),
    answers : Hash(String, JSON::Any),
    active_node_id : Int64?,
    editing_previous : Bool = false,
    invalidated_steps : Array(ReachabilityService::InvalidatedStepInfo) = [] of ReachabilityService::InvalidatedStepInfo,
    discarded_steps : Array(ReachabilityService::DiscardedStepInfo) = [] of ReachabilityService::DiscardedStepInfo,
    events_count : Int64 = 0_i64,
  ) : RenderableStep
    interactive_nodes = reachable_nodes.select(&.interactive?)
    completed_by_id = {} of Int64 => ReachabilityService::CompletedStepRecord
    completed_steps.each { |cs| completed_by_id[cs.node_id] = cs }

    active_node = active_node_id.try { |nid| snapshot.nodes_by_id[nid]? } || interactive_nodes.first?
    active_idx = active_node ? (interactive_nodes.index { |n| n.id == active_node.id } || 0) : 0

    current_node_info = active_node.try do |n|
      CurrentNodeInfo.new(
        id: n.id,
        node_type: n.node_type,
        title: n.title,
        step_index: active_idx + 1,
        total_steps: Math.max(1, interactive_nodes.size),
        editing_previous: editing_previous
      )
    end

    # Construir barra de progreso interactiva
    steps_progress = interactive_nodes.map do |node|
      prev = completed_by_id[node.id]?
      is_current = active_node.try { |an| an.id == node.id } || false
      st = if prev && prev.status == "invalidated"
             "invalidated"
           elsif is_current
             "current"
           elsif prev && prev.status == "completed"
             "completed"
           else
             "upcoming"
           end

      clickable = (prev != nil || node.id == instance.current_node_id) && node.node_type == "paso"
      ProgressStep.new(
        node_id: node.id,
        title: node.title,
        node_type: node.node_type,
        status: st,
        clickable: clickable,
        invalidation_reason: prev.try(&.invalidation_reason)
      )
    end

    # Construir decisiones renderizables para el nodo activo (con bloqueos y motivos W4)
    renderable_decisions = [] of RenderableDecision
    if active_node && active_node.node_type == "paso"
      snapshot.decisions_for_node(active_node).each do |dec|
        req_by_rule = eval_output.required_decisions.includes?(dec.key)
        opts = dec.parsed_options.map do |opt|
          blocked_info = eval_output.blocked_options.find { |b| b.decision_key == dec.key && b.option_key == opt.clave }
          RenderableOption.new(
            clave: opt.clave,
            etiqueta: opt.etiqueta,
            etiquetas: opt.etiquetas,
            blocked: blocked_info != nil,
            block_reason: blocked_info.try(&.reason)
          )
        end

        renderable_decisions << RenderableDecision.new(
          id: dec.id,
          key: dec.key,
          label: dec.label,
          decision_type: dec.decision_type,
          unit: dec.unit,
          required: dec.required || req_by_rule,
          required_by_rule: req_by_rule,
          current_value: answers[dec.key]?,
          validation_rules: dec.validation_rules,
          options: opts
        )
      end
    end

    # Visibilidad del desglose según CostModel ("detailed" | "summary" | "hidden")
    visible_breakdown = filter_breakdown(eval_output.cost)

    estimate = PriceWhyEstimate.new(
      piso_cents: eval_output.cost.piso_cents,
      objetivo_cents: eval_output.cost.objetivo_cents,
      rango_bajo_cents: eval_output.cost.rango_bajo_cents,
      rango_alto_cents: eval_output.cost.rango_alto_cents,
      costo_total_cents: eval_output.cost.costo_total_cents,
      adjustments_cents: eval_output.cost.adjustments_cents,
      breakdown_visibility: eval_output.cost.breakdown_visibility,
      desglose: visible_breakdown,
      estimated_days: eval_output.lead_time.estimated_days,
      total_work_hours: eval_output.lead_time.total_work_hours,
      total_wait_hours: eval_output.lead_time.total_wait_hours,
      rule_extra_days: eval_output.lead_time.rule_extra_days,
      stages: eval_output.lead_time.stages
    )

    RenderableStep.new(
      instance_id: instance.id,
      workshop_id: workshop.id,
      workshop_name: workshop.name,
      product_id: product.id,
      product_name: product.name,
      product_code: product.code,
      product_version_id: version.id,
      version_number: version.version_number,
      status: instance.status,
      current_node: current_node_info,
      decisions: renderable_decisions,
      steps_progress: steps_progress,
      invalidated_steps: invalidated_steps,
      discarded_steps: discarded_steps,
      warnings: eval_output.warnings,
      estimate: estimate,
      answers: answers,
      evaluated_variables: eval_output.evaluated_variables,
      events_count: events_count
    )
  end

  private def self.filter_breakdown(cost : CostService::CostResult) : Array(CostService::BreakdownItem)
    case cost.breakdown_visibility
    when "hidden"
      [] of CostService::BreakdownItem
    when "summary"
      grouped = {} of String => Int64
      labels = {
        "material"  => "Materiales e insumos",
        "mano_obra" => "Mano de obra artesanal",
        "fijo"      => "Costos operativos",
        "indirecto" => "Costos indirectos",
        "extra"     => "Extras",
        "regla"     => "Ajustes por configuración",
      }
      cost.desglose.each do |item|
        grouped[item.category] = (grouped[item.category]? || 0_i64) + item.amount_cents
      end
      grouped.map do |cat, total|
        CostService::BreakdownItem.new(cat, labels[cat]? || cat.capitalize, total)
      end
    else
      cost.desglose
    end
  end
end
