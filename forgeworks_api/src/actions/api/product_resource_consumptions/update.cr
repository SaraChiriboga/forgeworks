class Api::ProductResourceConsumptions::Update < ApiAction
  before require_workshop

  put "/api/product_resource_consumptions/:consumption_id" do
    consumption = ProductResourceConsumptionQuery.new.id(consumption_id).first?
    unless consumption
      return json({message: "consumo de recurso no encontrado"}, status: 404)
    end

    version = ProductVersionQuery.new.id(consumption.product_version_id).first?
    unless version && ProductQuery.new.id(version.product_id).workshop_id(current_workshop.id).any?
      return json({message: "consumo de recurso no encontrado o no pertenece a tu taller"}, status: 404)
    end

    unless version.draft?
      return json({message: "no se pueden modificar consumos en una versión publicada"}, status: 422)
    end

    SaveProductResourceConsumption.update(consumption, params) do |operation, updated|
      if operation.saved?
        json ProductResourceConsumptionSerializer.new(updated)
      else
        json({message: "error de validación al actualizar consumo de recurso", errors: operation.errors}, status: 422)
      end
    end
  end
end
