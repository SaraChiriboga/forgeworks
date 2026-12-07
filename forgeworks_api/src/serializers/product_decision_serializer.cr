class ProductDecisionSerializer < BaseSerializer
  def initialize(@decision : ProductDecision)
  end

  def render
    {
      id:                 @decision.id,
      product_version_id: @decision.product_version_id,
      key:                @decision.key,
      label:              @decision.label,
      decision_type:      @decision.decision_type,
      unit:               @decision.unit,
      required:           @decision.required,
      options_json:       @decision.options_json,
      validation_rules:   @decision.validation_rules,
      sort_order:         @decision.sort_order,
      created_at:         @decision.created_at,
      updated_at:         @decision.updated_at,
    }
  end
end
