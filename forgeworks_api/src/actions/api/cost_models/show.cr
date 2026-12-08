class Api::CostModels::Show < ApiAction
  include Api::Auth::RequireAuthToken
  before require_workshop

  get "/api/product_versions/:version_id/cost_model" do
    version = ProductVersionQuery.new.id(version_id.to_i64).preload_product.first?
    if version.nil? || version.product.workshop_id != current_workshop.id
      return json({error: "Versión no encontrada"}, status: 404)
    end

    cm = CostModelQuery.new.product_version_id(version.id).first?
    if cm
      json({
        cost_model: {
          id:                   cm.id,
          product_version_id:   cm.product_version_id,
          components_json:      cm.components_json,
          margin_min_bp:        cm.margin_min_bp,
          margin_target_bp:     cm.margin_target_bp,
          craft_premium_cents:  cm.craft_premium_cents,
          range_band_bp:        cm.range_band_bp,
          rounding_step_cents:  cm.rounding_step_cents,
          breakdown_visibility: cm.breakdown_visibility,
        },
      })
    else
      json({
        cost_model: {
          id:                   nil,
          product_version_id:   version.id,
          components_json:      {fixed_cost_cents: 0, labor_rate_cents_per_hour: 1500, indirect_cost_bp: 500, extra_components: [] of String},
          margin_min_bp:        1500,
          margin_target_bp:     3000,
          craft_premium_cents:  0,
          range_band_bp:        1000,
          rounding_step_cents:  100,
          breakdown_visibility: "summary",
        },
      })
    end
  end
end
