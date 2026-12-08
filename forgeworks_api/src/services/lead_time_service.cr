require "json"

class LeadTimeService
  struct StageProjection
    include JSON::Serializable

    getter stage_id : Int64
    getter name : String
    getter work_hours : Float64
    getter wait_hours : Float64
    getter daily_capacity_hours : Float64
    getter estimated_days : Float64

    def initialize(
      @stage_id : Int64,
      @name : String,
      @work_hours : Float64,
      @wait_hours : Float64,
      @daily_capacity_hours : Float64,
      @estimated_days : Float64,
    )
    end
  end

  struct LeadTimeResult
    include JSON::Serializable

    getter total_work_hours : Float64
    getter total_wait_hours : Float64
    getter rule_extra_days : Float64
    getter estimated_days : Int32
    getter stages : Array(StageProjection)

    def initialize(
      @total_work_hours : Float64,
      @total_wait_hours : Float64,
      @rule_extra_days : Float64,
      @estimated_days : Int32,
      @stages : Array(StageProjection),
    )
    end
  end

  def self.calculate(
    stages : Array(ProductionStage) | Array(SnapshotLoader::SnapshotStage),
    eval_values : Hash(String, Float64),
    resources_by_id : Hash(Int64, Resource),
    resource_overrides : Hash(String, Float64) = {} of String => Float64,
    triggered_actions : Array(RuleEngineService::TriggeredAction) = [] of RuleEngineService::TriggeredAction,
  ) : LeadTimeResult
    projections = [] of StageProjection
    total_work = 0.0
    total_wait = 0.0
    total_days_float = 0.0

    stages.sort_by(&.sort_order).each do |stage|
      work_h = eval_numeric(stage.hours_expr, eval_values)
      wait_h = eval_numeric(stage.wait_hours_expr, eval_values)

      daily_cap = 8.0
      if cap_id = stage.capacity_resource_id
        if res = resources_by_id[cap_id]?
          ov = resource_overrides[res.internal_name]?
          cap_from_res = res.capacity_per_week
          weekly = if ov && ov > 0.0
                     ov
                   elsif cap_from_res && cap_from_res > 0.0
                     cap_from_res
                   else
                     40.0
                   end
          daily_cap = Math.max(0.5, weekly / 5.0)
        end
      end

      work_days = work_h / daily_cap
      wait_days = wait_h / 24.0
      stage_days = (work_days + wait_days).round(2)

      total_work += work_h
      total_wait += wait_h
      total_days_float += work_days + wait_days

      projections << StageProjection.new(
        stage_id: stage.id,
        name: stage.name,
        work_hours: work_h.round(2),
        wait_hours: wait_h.round(2),
        daily_capacity_hours: daily_cap.round(2),
        estimated_days: stage_days
      )
    end

    extra_days = 0.0
    triggered_actions.each do |act|
      next unless act.action_type == "agregar_tiempo"
      if p = act.params_json.as_h?
        unit = p["unit"]?.try(&.as_s?)
        amount = p["amount"]?.try(&.as_f?) || p["amount"]?.try(&.as_i64?).try(&.to_f64)
        if unit == "days" && amount
          extra_days += amount
        elsif unit == "hours" && amount
          extra_days += amount / 8.0
        elsif d = p["dias"]?.try(&.as_f?) || p["dias"]?.try(&.as_i?)
          extra_days += d.to_f64
        elsif h = p["horas"]?.try(&.as_f?) || p["horas"]?.try(&.as_i?)
          extra_days += h.to_f64 / 8.0
        end
      end
    end

    est_days = Math.max(1, (total_days_float + extra_days).ceil.to_i32)

    LeadTimeResult.new(
      total_work_hours: total_work.round(2),
      total_wait_hours: total_wait.round(2),
      rule_extra_days: extra_days.round(2),
      estimated_days: est_days,
      stages: projections
    )
  end

  private def self.eval_numeric(expr : String, values : Hash(String, Float64)) : Float64
    return 0.0 if expr.strip.empty?
    val = ExpressionEvaluator.evaluate(expr, values)
    Math.max(0.0, val)
  rescue
    0.0
  end
end
