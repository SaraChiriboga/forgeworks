class SaveProductResourceConsumption < ProductResourceConsumption::SaveOperation
  param_key :product_resource_consumption

  permit_columns resource_id, expression, description

  before_save do
    validate_required resource_id, expression

    pv_id = product_version_id.value || record.try(&.product_version_id)
    version = pv_id ? ProductVersionQuery.new.id(pv_id).first? : nil
    product = version ? ProductQuery.new.id(version.product_id).first? : nil

    if pv_id
      if version.nil? || product.nil?
        product_version_id.add_error("la versión de producto no existe")
      elsif !version.draft?
        product_version_id.add_error("no se pueden modificar consumos en una versión publicada")
      end
    end

    res_id = resource_id.value || record.try(&.resource_id)
    if res_id && product
      resource = ResourceQuery.new.id(res_id).first?
      if resource.nil?
        resource_id.add_error("el recurso seleccionado no existe")
      elsif resource.workshop_id != product.workshop_id
        resource_id.add_error("el recurso no pertenece al taller de este producto")
      elsif !resource.is_active
        resource_id.add_error("no se puede asociar un recurso inactivo")
      end
    end

    expression.value.try do |raw_expr|
      clean_expr = raw_expr.strip
      expression.value = clean_expr

      if clean_expr.empty?
        expression.add_error("la expresión de consumo no puede estar vacía")
      else
        tokens = DependencyGraphResolver.extract_tokens(clean_expr)
        unless tokens.forbidden.empty?
          expression.add_error(
            "no se puede referenciar #{tokens.forbidden.join(", ")} en consumos de recursos"
          )
        else
          begin
            ExpressionEvaluator.validate_syntax(clean_expr)

            if pv_id && !tokens.variables.empty?
              existing_keys = ProductVariableQuery.new.product_version_id(pv_id).results.map(&.key).to_set
              missing = tokens.variables.reject { |v| existing_keys.includes?(v) }
              unless missing.empty?
                names = missing.map { |v| "v.#{v}" }.join(", ")
                expression.add_error("la expresión referencia variables inexistentes: #{names}")
              end
            end

            if tokens.decisions.empty? && tokens.variables.empty?
              const_val = ExpressionEvaluator.evaluate(clean_expr)
              if const_val < 0.0
                expression.add_error("la fórmula de consumo no puede evaluar a un valor negativo")
              end
            end
          rescue ex : ExpressionEvaluator::Error
            expression.add_error(ex.message || "expresión de consumo inválida")
          end
        end
      end
    end
  end
end
