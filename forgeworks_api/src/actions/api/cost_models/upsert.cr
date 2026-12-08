class Api::CostModels::Upsert < ApiAction
  include Api::Auth::RequireAuthToken
  before require_workshop

  put "/api/product_versions/:version_id/cost_model" do
    version = ProductVersionQuery.new.id(version_id.to_i64).preload_product.first?
    if version.nil? || version.product.workshop_id != current_workshop.id
      return json({error: "Versión no encontrada"}, status: 404)
    end

    unless version.draft?
      return json({error: "No se puede modificar una versión publicada"}, status: 422)
    end

    body = params.from_json
    components = body["components_json"]? || JSON::Any.new({} of String => JSON::Any)
    margin_min = body["margin_min_bp"]?.try(&.as_i?) || 1500
    margin_target = body["margin_target_bp"]?.try(&.as_i?) || 3000
    craft_premium = body["craft_premium_cents"]?.try(&.as_i64?) || 0_i64
    range_band = body["range_band_bp"]?.try(&.as_i?) || 1000
    rounding_step = body["rounding_step_cents"]?.try(&.as_i64?) || 100_i64
    visibility = body["breakdown_visibility"]?.try(&.as_s?) || "summary"

    existing = CostModelQuery.new.product_version_id(version.id).first?
    if existing
      SaveCostModel.update(
        existing,
        components_json: components,
        margin_min_bp: margin_min,
        margin_target_bp: margin_target,
        craft_premium_cents: craft_premium,
        range_band_bp: range_band,
        rounding_step_cents: rounding_step,
        breakdown_visibility: visibility
      ) do |op, cm|
        if op.saved? && cm
          json({cost_model: {
            id: cm.id, product_version_id: cm.product_version_id,
            components_json: cm.components_json, margin_min_bp: cm.margin_min_bp,
            margin_target_bp: cm.margin_target_bp, craft_premium_cents: cm.craft_premium_cents,
            range_band_bp: cm.range_band_bp, rounding_step_cents: cm.rounding_step_cents,
            breakdown_visibility: cm.breakdown_visibility,
          }})
        else
          json({error: "Error al guardar modelo de costos", details: op.errors}, status: 422)
        end
      end
    else
      SaveCostModel.create(
        product_version_id: version.id,
        components_json: components,
        margin_min_bp: margin_min,
        margin_target_bp: margin_target,
        craft_premium_cents: craft_premium,
        range_band_bp: range_band,
        rounding_step_cents: rounding_step,
        breakdown_visibility: visibility
      ) do |op, cm|
        if op.saved? && cm
          json({cost_model: {
            id: cm.id, product_version_id: cm.product_version_id,
            components_json: cm.components_json, margin_min_bp: cm.margin_min_bp,
            margin_target_bp: cm.margin_target_bp, craft_premium_cents: cm.craft_premium_cents,
            range_band_bp: cm.range_band_bp, rounding_step_cents: cm.rounding_step_cents,
            breakdown_visibility: cm.breakdown_visibility,
          }}, status: 201)
        else
          json({error: "Error al crear modelo de costos", details: op.errors}, status: 422)
        end
      end
    end
  end
end
