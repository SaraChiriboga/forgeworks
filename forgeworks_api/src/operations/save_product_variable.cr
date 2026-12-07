class SaveProductVariable < ProductVariable::SaveOperation
  param_key :product_variable

  permit_columns key, expression, description

  @resolved_eval_orders : Hash(String, Int32)?

  before_save do
    validate_required key, expression

    pv_id = product_version_id.value || record.try(&.product_version_id)
    if pv_id
      version = ProductVersionQuery.new.id(pv_id).first?
      if version.nil?
        product_version_id.add_error("la versión de producto no existe")
      elsif !version.draft?
        product_version_id.add_error("no se pueden modificar variables en una versión publicada")
      end
    end

    key.value.try do |raw_key|
      clean_key = raw_key.strip.downcase
      key.value = clean_key
      unless clean_key =~ /^[a-z0-9_]+$/
        key.add_error("la clave solo puede contener letras minúsculas, números y guiones bajos")
      end
    end

    if pv_id && (k = key.value)
      query = ProductVariableQuery.new.product_version_id(pv_id).key(k)
      if existing = record
        query = query.id.not.eq(existing.id)
      end
      if query.any?
        key.add_error("ya existe una variable con esta clave en esta versión")
      end
    end

    expression.value.try do |raw_expr|
      clean_expr = raw_expr.strip
      expression.value = clean_expr

      if clean_expr.empty?
        expression.add_error("la expresión no puede estar vacía")
      else
        tokens = DependencyGraphResolver.extract_tokens(clean_expr)
        unless tokens.forbidden.empty?
          expression.add_error(
            "no se puede referenciar #{tokens.forbidden.join(", ")} en variables para evitar circularidad con costos"
          )
        else
          begin
            ExpressionEvaluator.validate_syntax(clean_expr)
          rescue ex : ExpressionEvaluator::SyntaxError
            expression.add_error(ex.message || "sintaxis de expresión inválida")
          end
        end
      end
    end

    if pv_id && key.valid? && expression.valid? && product_version_id.valid? && (clean_key = key.value) && (clean_expr = expression.value)
      vars_map = Hash(String, String).new
      ProductVariableQuery.new.product_version_id(pv_id).each do |existing_var|
        next if record && existing_var.id == record.not_nil!.id
        vars_map[existing_var.key] = existing_var.expression
      end
      vars_map[clean_key] = clean_expr

      begin
        resolution = DependencyGraphResolver.resolve(vars_map)
        @resolved_eval_orders = resolution.eval_orders
        eval_order.value = resolution.eval_orders[clean_key]
      rescue ex : DependencyGraphResolver::Error
        expression.add_error(ex.message || "dependencia inválida en la variable")
      end
    end
  end

  after_save do |saved_variable|
    if orders = @resolved_eval_orders
      ProductVariableQuery.new.product_version_id(saved_variable.product_version_id).each do |var|
        next if var.id == saved_variable.id
        if new_order = orders[var.key]?
          if var.eval_order != new_order
            ProductVariableQuery.new.id(var.id).update(eval_order: new_order)
          end
        end
      end
    end
  end
end
