class Api::ProductionStages::Create < ApiAction
  include Api::Auth::RequireAuthToken
  before require_workshop

  post "/api/product_versions/:version_id/production_stages" do
    version = ProductVersionQuery.new.id(version_id.to_i64).preload_product.first?
    if version.nil? || version.product.workshop_id != current_workshop.id
      return json({error: "Versión no encontrada"}, status: 404)
    end

    body = params.from_json
    name = body["name"]?.try(&.as_s?) || ""
    hours_expr = body["hours_expr"]?.try(&.as_s?) || "1"
    wait_hours_expr = body["wait_hours_expr"]?.try(&.as_s?) || "0"
    cap_id = body["capacity_resource_id"]?.try(&.as_i64?)
    sort_order = body["sort_order"]?.try(&.as_i?) || ProductionStageQuery.new.product_version_id(version.id).select_count.to_i32

    SaveProductionStage.create(
      product_version_id: version.id,
      capacity_resource_id: cap_id,
      name: name,
      hours_expr: hours_expr,
      wait_hours_expr: wait_hours_expr,
      sort_order: sort_order
    ) do |op, stage|
      if op.saved? && stage
        json({
          production_stage: {
            id:                   stage.id,
            product_version_id:   stage.product_version_id,
            capacity_resource_id: stage.capacity_resource_id,
            name:                 stage.name,
            hours_expr:           stage.hours_expr,
            wait_hours_expr:      stage.wait_hours_expr,
            sort_order:           stage.sort_order,
          },
        }, status: 201)
      else
        json({error: "No se pudo crear la etapa", details: op.errors}, status: 422)
      end
    end
  end
end
