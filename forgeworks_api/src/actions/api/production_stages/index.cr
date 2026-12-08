class Api::ProductionStages::Index < ApiAction
  include Api::Auth::RequireAuthToken
  before require_workshop

  get "/api/product_versions/:version_id/production_stages" do
    version = ProductVersionQuery.new.id(version_id.to_i64).preload_product.first?
    if version.nil? || version.product.workshop_id != current_workshop.id
      return json({error: "Versión no encontrada"}, status: 404)
    end

    stages = ProductionStageQuery.new
      .product_version_id(version.id)
      .sort_order.asc_order
      .id.asc_order
      .results

    json({
      production_stages: stages.map do |s|
        {
          id:                   s.id,
          product_version_id:   s.product_version_id,
          capacity_resource_id: s.capacity_resource_id,
          name:                 s.name,
          hours_expr:           s.hours_expr,
          wait_hours_expr:      s.wait_hours_expr,
          sort_order:           s.sort_order,
        }
      end,
    })
  end
end
