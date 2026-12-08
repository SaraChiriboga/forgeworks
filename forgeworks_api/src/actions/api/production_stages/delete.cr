class Api::ProductionStages::Delete < ApiAction
  include Api::Auth::RequireAuthToken
  before require_workshop

  delete "/api/production_stages/:stage_id" do
    stage = ProductionStageQuery.new.id(stage_id.to_i64).preload_product_version.first?
    if stage.nil?
      return json({error: "Etapa no encontrada"}, status: 404)
    end
    product = ProductQuery.new.id(stage.product_version.product_id).first
    if product.workshop_id != current_workshop.id
      return json({error: "Etapa no encontrada"}, status: 404)
    end
    unless stage.product_version.draft?
      return json({error: "No se puede modificar una versión publicada"}, status: 422)
    end

    stage.delete
    json({deleted: true})
  end
end
