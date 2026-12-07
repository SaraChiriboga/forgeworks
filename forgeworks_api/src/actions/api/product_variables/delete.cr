class Api::ProductVariables::Delete < ApiAction
  before require_workshop

  delete "/api/product_variables/:variable_id" do
    variable = ProductVariableQuery.new.id(variable_id).first?
    unless variable
      return json({message: "variable no encontrada"}, status: 404)
    end

    version = ProductVersionQuery.new.id(variable.product_version_id).first?
    unless version && ProductQuery.new.id(version.product_id).workshop_id(current_workshop.id).any?
      return json({message: "variable no encontrada o no pertenece a tu taller"}, status: 404)
    end

    unless version.draft?
      return json({message: "no se pueden eliminar variables en una versión publicada"}, status: 422)
    end

    siblings = ProductVariableQuery.new
      .product_version_id(version.id)
      .id.not.eq(variable.id)
      .results

    dependents = siblings.select do |other|
      DependencyGraphResolver.extract_tokens(other.expression).variables.includes?(variable.key)
    end

    unless dependents.empty?
      names = dependents.map { |d| "v.#{d.key}" }.join(", ")
      return json({
        message: "no se puede eliminar 'v.#{variable.key}' porque está referenciada por #{names}",
      }, status: 422)
    end

    used_by_consumptions = ProductResourceConsumptionQuery.new
      .product_version_id(version.id)
      .results
      .any? { |c| DependencyGraphResolver.extract_tokens(c.expression).variables.includes?(variable.key) }

    if used_by_consumptions
      return json({
        message: "no se puede eliminar 'v.#{variable.key}' porque está referenciada por un consumo de recurso",
      }, status: 422)
    end

    DeleteProductVariable.delete!(variable)

    unless siblings.empty?
      remaining_map = Hash(String, String).new
      siblings.each { |s| remaining_map[s.key] = s.expression }
      resolution = DependencyGraphResolver.resolve(remaining_map)
      siblings.each do |s|
        if new_order = resolution.eval_orders[s.key]?
          if s.eval_order != new_order
            ProductVariableQuery.new.id(s.id).update(eval_order: new_order)
          end
        end
      end
    end

    json({message: "variable eliminada correctamente"})
  end
end
