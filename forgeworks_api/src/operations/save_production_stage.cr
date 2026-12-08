class SaveProductionStage < ProductionStage::SaveOperation
  permit_columns product_version_id, capacity_resource_id, name, hours_expr, wait_hours_expr, sort_order

  before_save do
    validate_required product_version_id, name, hours_expr

    if vid = product_version_id.value
      if version = ProductVersionQuery.new.id(vid).preload_product.first?
        unless version.draft?
          product_version_id.add_error("no se puede modificar una versión publicada")
        end

        if cap_id = capacity_resource_id.value
          resource = ResourceQuery.new.id(cap_id).workshop_id(version.product.workshop_id).first?
          if resource.nil?
            capacity_resource_id.add_error("no existe en este taller")
          elsif !resource.capacidad?
            capacity_resource_id.add_error("debe ser un recurso de tipo capacidad")
          end
        end
      else
        product_version_id.add_error("no existe")
      end
    end
  end
end
