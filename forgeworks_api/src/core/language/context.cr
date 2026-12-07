require "json"

module Core::Language
  class EvaluationContext
    getter decisions : Hash(String, JSON::Any)
    getter decision_tags : Hash(String, Array(String))
    getter variables : Hash(String, Float64)
    getter resources_available : Hash(String, Float64)
    getter resources_free : Hash(String, Float64)
    getter resource_consumptions : Hash(String, Float64)
    getter quotes : Hash(String, JSON::Any)

    def initialize(
      @decisions : Hash(String, JSON::Any) = {} of String => JSON::Any,
      @decision_tags : Hash(String, Array(String)) = {} of String => Array(String),
      @variables : Hash(String, Float64) = {} of String => Float64,
      @resources_available : Hash(String, Float64) = {} of String => Float64,
      @resources_free : Hash(String, Float64) = {} of String => Float64,
      @resource_consumptions : Hash(String, Float64) = {} of String => Float64,
      @quotes : Hash(String, JSON::Any) = {} of String => JSON::Any,
    )
    end

    def resolve_ref(ref : Ref) : {JSON::Any?, String?}
      case ref.namespace
      when "d"
        if ref.property == "etiquetas"
          tags = @decision_tags[ref.key]?
          return {JSON::Any.new([] of JSON::Any), nil} if tags.nil?
          {JSON::Any.new(tags.map { |t| JSON::Any.new(t) }), nil}
        else
          val = @decisions[ref.key]?
          return {nil, "Decisión no encontrada en contexto: d.#{ref.key}"} if val.nil?
          {val, nil}
        end
      when "v"
        val = @variables[ref.key]?
        return {nil, "Variable no encontrada en contexto: v.#{ref.key}"} if val.nil?
        {JSON::Any.new(val), nil}
      when "r"
        case ref.property
        when "disponible", nil
          val = @resources_available[ref.key]?
          return {nil, "Recurso no encontrado en contexto: r.#{ref.key}.disponible"} if val.nil?
          {JSON::Any.new(val), nil}
        when "libre"
          val = @resources_free[ref.key]?
          return {nil, "Capacidad libre no encontrada: r.#{ref.key}.libre"} if val.nil?
          {JSON::Any.new(val), nil}
        else
          {nil, "Propiedad de recurso no soportada: r.#{ref.key}.#{ref.property}"}
        end
      when "c"
        val = @quotes[ref.key]?
        return {nil, "Campo de cotización no encontrado: c.#{ref.key}"} if val.nil?
        {val, nil}
      else
        {nil, "Namespace desconocido: #{ref.namespace}"}
      end
    end

    def resolve_consumption(resource_key : String) : {Float64?, String?}
      val = @resource_consumptions[resource_key]?
      return {nil, "Consumo no encontrado para recurso: #{resource_key}"} if val.nil?
      {val, nil}
    end
  end
end
