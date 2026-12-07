require "json"

class RuleEngineService
  struct TriggeredAction
    include JSON::Serializable

    getter rule_id : Int64
    getter rule_name : String
    getter action_type : String
    getter params_json : JSON::Any

    def initialize(@rule_id : Int64, @rule_name : String, @action_type : String, @params_json : JSON::Any)
    end
  end

  struct RuleEvaluationResult
    include JSON::Serializable

    getter rule_id : Int64
    getter rule_name : String
    getter priority : Int32
    getter matched : Bool
    getter trace : Core::Language::EvaluationTrace

    def initialize(
      @rule_id : Int64,
      @rule_name : String,
      @priority : Int32,
      @matched : Bool,
      @trace : Core::Language::EvaluationTrace,
    )
    end
  end

  struct EvaluationReport
    include JSON::Serializable

    getter results : Array(RuleEvaluationResult)
    getter triggered_actions : Array(TriggeredAction)

    def initialize(@results : Array(RuleEvaluationResult), @triggered_actions : Array(TriggeredAction))
    end
  end

  def self.evaluate_version(version_id : Int64, context : Core::Language::EvaluationContext) : EvaluationReport
    rules = RuleQuery.new
      .product_version_id(version_id)
      .is_active(true)
      .priority.asc_order
      .id.asc_order
      .preload_rule_actions
      .results

    results = [] of RuleEvaluationResult
    triggered = [] of TriggeredAction

    rules.each do |rule|
      begin
        condition = Core::Language::Condition.from_json(rule.condition_json.to_json)
        matched, trace = Core::Language::Evaluator.evaluate(condition, context)
      rescue ex
        matched = false
        trace = Core::Language::EvaluationTrace.new(
          node_type: "error",
          depth: 1,
          description: "Error al parsear AST de regla '#{rule.name}'",
          result: JSON::Any.new(false),
          error: ex.message
        )
      end

      results << RuleEvaluationResult.new(
        rule_id: rule.id,
        rule_name: rule.name,
        priority: rule.priority,
        matched: matched,
        trace: trace
      )

      if matched
        rule.rule_actions.sort_by(&.sort_order).each do |action|
          triggered << TriggeredAction.new(
            rule_id: rule.id,
            rule_name: rule.name,
            action_type: action.action_type,
            params_json: action.params_json
          )
        end
      end
    end

    EvaluationReport.new(results: results, triggered_actions: triggered)
  end
end
