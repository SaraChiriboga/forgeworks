class ProductVariableSerializer < BaseSerializer
  def initialize(@variable : ProductVariable)
  end

  def render
    tokens = DependencyGraphResolver.extract_tokens(@variable.expression)

    {
      id:                 @variable.id,
      product_version_id: @variable.product_version_id,
      key:                @variable.key,
      expression:         @variable.expression,
      description:        @variable.description,
      eval_order:         @variable.eval_order,
      dependencies:       tokens.variables,
      decision_refs:      tokens.decisions,
      created_at:         @variable.created_at,
      updated_at:         @variable.updated_at,
    }
  end
end
