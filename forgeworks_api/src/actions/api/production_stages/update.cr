class Api::ProductionStages::Update < ApiAction
  include Api::Auth::RequireAuthToken
  before require_workshop

  put "/api/production_stages/:stage_id" do
    stage = ProductionStageQuery.new.id(stage_id.to_i64).preload_product_version.first?
    if stage.nil?
      return json({error: "Etapa no encontrada"}, status: 404)
    end
    product = ProductQuery.new.id(stage.product_version.product_id).first
    if product.workshop_id != current_workshop.id
      return json({error: "Etapa no encontrada"}, status: 404)
    end

    body = params.from_json
    SaveProductionStage.update(
      stage,
      name: body["name"]?.try(&.as_s?) || stage.name,
      hours_expr: body["hours_expr"]?.try(&.as_s?) || stage.hours_expr,
      wait_hours_expr: body["wait_hours_expr"]?.try(&.as_s?) || stage.wait_hours_expr,
      capacity_resource_id: body.as_h?.try(&.has_key?("capacity_resource_id")) ? body["capacity_resource_id"]?.try(&.as_i64?) : stage.capacity_resource_id,
      sort_order: body["sort_order"]?.try(&.as_i?) || stage.sort_order
    ) do |op, updated|
      if op.saved? && updated
        json({
          production_stage: {
            id:                   updated.id,
            product_version_id:   updated.product_version_id,
            capacity_resource_id: updated.capacity_resource_id,
            name:                 updated.name,
            hours_expr:           updated.hours_expr,
            wait_hours_expr:      updated.wait_hours_expr,
            sort_order:           updated.sort_order,
          },
        })
      else
        json({error: "No se pudo actualizar la etapa", details: op.errors}, status: 422)
      end
    end
  end
end
