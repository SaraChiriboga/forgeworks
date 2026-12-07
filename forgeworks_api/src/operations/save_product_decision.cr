class SaveProductDecision < ProductDecision::SaveOperation
  param_key :product_decision

  permit_columns key, label, decision_type, unit, required, sort_order

  before_save do
    validate_required key, label, decision_type

    # 1. Solo permitir edición en versiones borrador (draft)
    if pv_id = product_version_id.value || record.try(&.product_version_id)
      version = ProductVersionQuery.new.id(pv_id).first?
      if version.nil?
        product_version_id.add_error("la versión de producto no existe")
      elsif !version.draft?
        product_version_id.add_error("no se pueden modificar decisiones en una versión publicada")
      end
    end

    # 2. Normalizar y validar formato de key
    key.value.try do |raw_key|
      clean_key = raw_key.strip.downcase
      key.value = clean_key
      unless clean_key =~ /^[a-z0-9_]+$/
        key.add_error("la clave solo puede contener letras minúsculas, números y guiones bajos")
      end
    end

    # 3. Validar clave única por versión
    if (pv_id = product_version_id.value) && (k = key.value)
      query = ProductDecisionQuery.new.product_version_id(pv_id).key(k)
      if existing = record
        query = query.id.not.eq(existing.id)
      end
      if query.any?
        key.add_error("ya existe una decisión con esta clave en esta versión")
      end
    end

    # 4. Validar tipo de decisión y reglas específicas
    decision_type.value.try do |dtype|
      clean_type = dtype.strip.downcase
      decision_type.value = clean_type
      unless ["opciones", "numero", "texto", "fecha"].includes?(clean_type)
        decision_type.add_error("el tipo debe ser opciones, numero, texto o fecha")
      end

      if clean_type == "numero" && unit.value.to_s.strip.empty?
        unit.add_error("las decisiones numéricas requieren especificar una unidad")
      end

      if clean_type == "opciones"
        opts = options_json.value.try(&.as_a?)
        if opts.nil? || opts.empty?
          options_json.add_error("las decisiones de tipo opciones deben incluir al menos una alternativa")
        else
          invalid = opts.any? do |opt|
            clave = opt.as_h?.try(&.["clave"]?).try(&.as_s?).to_s.strip
            etiqueta = opt.as_h?.try(&.["etiqueta"]?).try(&.as_s?).to_s.strip
            clave.empty? || etiqueta.empty?
          end
          if invalid
            options_json.add_error("cada opción debe tener 'clave' y 'etiqueta' no vacías")
          end
        end
      end
    end
  end
end
