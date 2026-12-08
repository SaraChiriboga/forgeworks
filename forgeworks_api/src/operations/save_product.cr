class SaveProduct < Product::SaveOperation
  param_key :product

  permit_columns name, code, category, description, base_price_cents, is_active, published_version_id

  before_save do
    validate_required name, code, category, base_price_cents

    base_price_cents.value.try do |price|
      if price < 0
        base_price_cents.add_error("el precio base no puede ser negativo")
      end
    end

    code.value.try do |raw_code|
      clean_code = raw_code.strip.upcase
      code.value = clean_code
      unless clean_code =~ /^[A-Z0-9_-]+$/
        code.add_error("el código solo puede contener letras, números, guiones y guiones bajos")
      end
    end

    # Validar código único solo entre productos activos dentro del mismo taller
    will_be_active = is_active.value.nil? ? (record.try(&.is_active) != false) : is_active.value
    if will_be_active && (w_id = workshop_id.value) && (c = code.value)
      query = ProductQuery.new.workshop_id(w_id).code(c).is_active(true)
      if existing = record
        query = query.id.not.eq(existing.id)
      end
      if query.any?
        code.add_error("ya existe un producto activo con este código en tu taller")
      end
    end
  end

  # Se ejecuta dentro de la misma transacción del INSERT
  after_save do |product|
    unless ProductVersionQuery.new.product_id(product.id).any? # Si el producto aún no tiene versiones, crea la v1 draft
      SaveProductVersion.create!(
        product_id: product.id,
        version_number: 1,
        status: "draft"
      )
    end
  end
end