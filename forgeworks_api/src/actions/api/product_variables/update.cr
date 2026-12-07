class Api::ProductVariables::Update < ApiAction
  before require_workshop

  put "/api/product_variables/:variable_id" do
    variable = ProductVariableQuery.new.id(variable_id).first?
    unless variable
      return json({message: "variable no encontrada"}, status: 404)
    end

    version = ProductVersionQuery.new.id(variable.product_version_id).first?
    unless version && ProductQuery.new.id(version.product_id).workshop_id(current_workshop.id).any?
      return json({message: "variable no encontrada o no pertenece a tu taller"}, status: 404)
    end

    unless version.draft?
      return json({message: "no se pueden modificar variables en una versión publicada"}, status: 422)
    end

    SaveProductVariable.update(variable, params) do |operation, updated|
      if operation.saved?
        json ProductVariableSerializer.new(updated)
      else
        json({message: "error de validación al actualizar variable", errors: operation.errors}, status: 422)
      end
    end
  end
end
