class RuleSerializer < BaseSerializer
  def initialize(@rule : Rule, @actions : Array(RuleAction)? = nil)
  end

  def render
    actions = @actions || RuleActionQuery.new.rule_id(@rule.id).sort_order.asc_order.results
    {
      id:                 @rule.id,
      product_version_id: @rule.product_version_id,
      name:               @rule.name,
      priority:           @rule.priority,
      condition_json:     @rule.condition_json,
      is_active:          @rule.is_active,
      actions:            actions.map do |a|
        {
          id:          a.id,
          action_type: a.action_type,
          params_json: a.params_json,
          sort_order:  a.sort_order,
        }
      end,
      created_at: @rule.created_at,
      updated_at: @rule.updated_at,
    }
  end
end
