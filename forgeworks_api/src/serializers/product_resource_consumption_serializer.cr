class ProductResourceConsumptionSerializer < BaseSerializer
  def initialize(@consumption : ProductResourceConsumption, @resource : Resource? = nil)
  end

  def render
    res = @resource || ResourceQuery.new.id(@consumption.resource_id).first?
    tokens = DependencyGraphResolver.extract_tokens(@consumption.expression)

    {
      id:                 @consumption.id,
      product_version_id: @consumption.product_version_id,
      resource_id:        @consumption.resource_id,
      resource_name:      res.try(&.name),
      resource_type:      res.try(&.resource_type),
      resource_unit:      res.try(&.unit),
      resource_cost_cents: res.try(&.cost_cents),
      expression:         @consumption.expression,
      description:        @consumption.description,
      dependencies:       tokens.variables,
      decision_refs:      tokens.decisions,
      created_at:         @consumption.created_at,
      updated_at:         @consumption.updated_at,
    }
  end
end
