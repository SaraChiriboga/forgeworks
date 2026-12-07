class RuleAction < BaseModel
  VALID_TYPES = %w[
    bloquear_opcion
    exigir_decision
    ajustar_precio
    agregar_tiempo
    aviso
    forzar_ruta
  ]

  table do
    belongs_to rule : Rule
    column action_type : String
    column params_json : JSON::Any
    column sort_order : Int32 = 0
  end
end
