require "json"

class AnswerValidator
  struct FieldError
    include JSON::Serializable

    getter decision_key : String
    getter code : String
    getter message : String

    def initialize(@decision_key : String, @code : String, @message : String)
    end
  end

  struct BlockedOptionInfo
    include JSON::Serializable

    getter decision_key : String
    getter option_key : String
    getter reason : String
    getter rule_name : String

    def initialize(@decision_key : String, @option_key : String, @reason : String, @rule_name : String)
    end
  end

  def self.validate_step(
    decisions : Array(SnapshotLoader::SnapshotDecision),
    answers : Hash(String, JSON::Any),
    blocked_options : Array(BlockedOptionInfo),
    required_decisions : Array(String),
  ) : Array(FieldError)
    errors = [] of FieldError

    decisions.each do |dec|
      raw_val = answers[dec.key]?
      is_required = dec.required || required_decisions.includes?(dec.key)

      if blank_value?(raw_val)
        if is_required
          reason = required_decisions.includes?(dec.key) && !dec.required ?
            "El campo '#{dec.label}' es obligatorio por una regla activa." :
            "El campo '#{dec.label}' es obligatorio."
          errors << FieldError.new(dec.key, "REQUIRED", reason)
        end
        next
      end

      val = raw_val.not_nil!

      case dec.decision_type
      when "opciones"
        str_val = val.as_s?
        if str_val.nil? || str_val.strip.empty?
          errors << FieldError.new(dec.key, "INVALID_TYPE", "Debes seleccionar una opción válida para '#{dec.label}'.")
          next
        end

        valid_keys = dec.parsed_options.map(&.clave)
        unless valid_keys.includes?(str_val)
          errors << FieldError.new(dec.key, "INVALID_OPTION", "La opción '#{str_val}' no pertenece a '#{dec.label}'.")
          next
        end

        if blocked = blocked_options.find { |b| b.decision_key == dec.key && b.option_key == str_val }
          errors << FieldError.new(
            dec.key,
            "OPTION_BLOCKED",
            "Opción no disponible (#{dec.label}): #{blocked.reason}"
          )
        end
      when "numero"
        num = parse_number(val)
        if num.nil?
          errors << FieldError.new(dec.key, "INVALID_NUMBER", "El valor de '#{dec.label}' debe ser un número válido.")
          next
        end

        if rules = dec.validation_rules.try(&.as_h?)
          if min_v = rules["min"]?.try { |v| parse_number(v) }
            if num < min_v
              errors << FieldError.new(dec.key, "OUT_OF_RANGE", "'#{dec.label}' debe ser mayor o igual a #{min_v}#{dec.unit ? " #{dec.unit}" : ""}.")
            end
          end
          if max_v = rules["max"]?.try { |v| parse_number(v) }
            if num > max_v
              errors << FieldError.new(dec.key, "OUT_OF_RANGE", "'#{dec.label}' debe ser menor o igual a #{max_v}#{dec.unit ? " #{dec.unit}" : ""}.")
            end
          end
        end
      when "texto"
        str_val = val.as_s?
        if str_val.nil?
          errors << FieldError.new(dec.key, "INVALID_TYPE", "El valor de '#{dec.label}' debe ser texto.")
          next
        end
        if rules = dec.validation_rules.try(&.as_h?)
          if min_len = rules["min_length"]?.try(&.as_i?)
            if str_val.strip.size < min_len
              errors << FieldError.new(dec.key, "TOO_SHORT", "'#{dec.label}' requiere al menos #{min_len} caracteres.")
            end
          end
          if max_len = rules["max_length"]?.try(&.as_i?)
            if str_val.strip.size > max_len
              errors << FieldError.new(dec.key, "TOO_LONG", "'#{dec.label}' no puede superar #{max_len} caracteres.")
            end
          end
        end
      when "fecha"
        str_val = val.as_s?
        parsed_date = str_val.try { |s| parse_date(s) }
        if parsed_date.nil?
          errors << FieldError.new(dec.key, "INVALID_DATE", "El valor de '#{dec.label}' debe ser una fecha válida (YYYY-MM-DD).")
          next
        end
        if rules = dec.validation_rules.try(&.as_h?)
          if min_str = rules["min"]?.try(&.as_s?)
            if min_d = parse_date(min_str)
              if parsed_date < min_d
                errors << FieldError.new(dec.key, "OUT_OF_RANGE", "'#{dec.label}' no puede ser anterior a #{min_str}.")
              end
            end
          end
          if max_str = rules["max"]?.try(&.as_s?)
            if max_d = parse_date(max_str)
              if parsed_date > max_d
                errors << FieldError.new(dec.key, "OUT_OF_RANGE", "'#{dec.label}' no puede ser posterior a #{max_str}.")
              end
            end
          end
        end
      end
    end

    errors
  end

  def self.blank_value?(val : JSON::Any?) : Bool
    return true if val.nil? || val.raw.nil?
    if s = val.as_s?
      return s.strip.empty?
    end
    false
  end

  def self.parse_number(val : JSON::Any) : Float64?
    if f = val.as_f?
      return f
    elsif i = val.as_i64?
      return i.to_f64
    elsif s = val.as_s?
      return s.strip.to_f64?
    end
    nil
  end

  def self.parse_date(str : String) : Time?
    trimmed = str.strip
    return nil if trimmed.empty?
    if trimmed.matches?(/^\d{4}-\d{2}-\d{2}$/)
      Time.parse(trimmed, "%Y-%m-%d", Time::Location::UTC)
    else
      Time.parse_iso8601(trimmed)
    end
  rescue
    nil
  end
end
