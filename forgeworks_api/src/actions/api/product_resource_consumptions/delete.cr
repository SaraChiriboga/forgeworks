class Api::ProductResourceConsumptions::Delete < ApiAction
  before require_workshop

  delete "/api/product_resource_consumptions/:consumption_id" do
    consumption = ProductResourceConsumptionQuery.new.id(consumption_id).first?
    unless consumption
      return json({message: "consumo de recurso no encontrado"}, status: 404)
    end

    version = ProductVersionQuery.new.id(consumption.product_version_id).first?
    unless version && ProductQuery.new.id(version.product_id).workshop_id(current_workshop.id).any?
      return json({message: "consumo de recurso no encontrado o no pertenece a tu taller"}, status: 404)
    end

    unless version.draft?
      return json({message: "no se pueden eliminar consumos en una versión publicada"}, status: 422)
    end

    DeleteProductResourceConsumption.delete!(consumption)
    json({message: "consumo de recurso eliminado correctamente"})
  end
end
