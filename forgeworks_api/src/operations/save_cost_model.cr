class SaveCostModel < CostModel::SaveOperation
  permit_columns product_version_id, components_json, margin_min_bp, margin_target_bp,
    craft_premium_cents, range_band_bp, rounding_step_cents, breakdown_visibility

  before_save do
    validate_required product_version_id
    validate_inclusion_of breakdown_visibility, in: CostModel::BREAKDOWN_VISIBILITIES

    if min_bp = margin_min_bp.value
      margin_min_bp.add_error("no puede ser negativo") if min_bp < 0
      if target_bp = margin_target_bp.value
        margin_target_bp.add_error("debe ser mayor o igual al margen mínimo") if target_bp < min_bp
      end
    end

    if premium = craft_premium_cents.value
      craft_premium_cents.add_error("no puede ser negativa") if premium < 0
    end

    if band = range_band_bp.value
      range_band_bp.add_error("no puede ser negativa") if band < 0
    end

    if step = rounding_step_cents.value
      rounding_step_cents.add_error("debe ser mayor a 0") if step <= 0
    end

    if vid = product_version_id.value
      if version = ProductVersionQuery.new.id(vid).first?
        unless version.draft?
          product_version_id.add_error("no se puede modificar una versión publicada")
        end
      else
        product_version_id.add_error("no existe")
      end
    end
  end
end
