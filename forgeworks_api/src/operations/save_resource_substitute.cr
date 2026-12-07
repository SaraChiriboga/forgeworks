class SaveResourceSubstitute < ResourceSubstitute::SaveOperation
  param_key :resource_substitute

  permit_columns factor

  before_save do
    validate_required factor

    # el factor debe ser mayor que cero
    factor.value.try do |f|
      if f <= 0
        factor.add_error("el factor de conversion debe ser mayor a cero")
      end
    end

    r_id = resource_id.value
    s_id = substitute_id.value

    if r_id && s_id
      # el recurso alternativo no puede ser el mismo que el recurso principal
      if r_id == s_id
        substitute_id.add_error("el recurso alternativo no puede ser el mismo que el recurso principal")
      end

      # ambos recursos deben pertenecer al mismo taller
      recurso = ResourceQuery.new.id(r_id).first?
      sustituto = ResourceQuery.new.id(s_id).first?

      if recurso && sustituto
        if recurso.workshop_id != sustituto.workshop_id
          substitute_id.add_error("el recurso alternativo debe pertenecer al mismo taller que el recurso principal")
        end
      else
        substitute_id.add_error("el recurso o su sustito no existen")  
      end

      # validar que no esté registrado
      existente = ResourceSubstituteQuery.new.resource_id(r_id).substitute_id(s_id).first?
       if existente && (id.value.nil? || existente.id != id.value)
        substitute_id.add_error("este recurso ya esta configurado como sustituto")
      end
    end
  end
end
