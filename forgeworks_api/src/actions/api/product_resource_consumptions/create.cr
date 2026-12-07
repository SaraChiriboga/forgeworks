class Api::ProductResourceConsumptions::Create < ApiAction
  before require_workshop

  post "/api/product_versions/:product_version_id/resource_consumptions" do
    version = ProductVersionQuery.new.id(product_version_id).first?
    unless version && ProductQuery.new.id(version.product_id).workshop_id(current_workshop.id).any?
      return json({message: "versión de producto no encontrada o no pertenece a tu taller"}, status: 404)
    end

    unless version.draft?
      return json({message: "no se pueden modificar consumos en una versión publicada"}, status: 422)
    end

    SaveProductResourceConsumption.create(params, product_version_id: version.id) do |operation, consumption|
      if consumption
        json ProductResourceConsumptionSerializer.new(consumption), status: 201
      else
        json({message: "error de validación al crear consumo de recurso", errors: operation.errors}, status: 422)
      end
    end
  end
end
