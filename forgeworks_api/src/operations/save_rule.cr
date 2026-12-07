class SaveRule < Rule::SaveOperation
  permit_columns name, priority, is_active

  needs workshop_id : Int64
  needs actions_payload : Array(JSON::Any)? = nil

  before_save do
    validate_required name, condition_json
    validate_draft_version
    validate_ast_and_references
    validate_actions_payload
  end

  after_save sync_actions

  private def validate_draft_version
    version_id = product_version_id.value || record.try(&.product_version_id)
    return if version_id.nil?

    version = ProductVersionQuery.new.id(version_id).first?
    if version.nil?
      product_version_id.add_error("no existe")
    elsif !version.draft?
      product_version_id.add_error("solo se pueden modificar reglas en versiones en borrador")
    end
  end

  private def validate_ast_and_references
    cond_json = condition_json.value || record.try(&.condition_json)
    return if cond_json.nil?

    begin
      ast = Core::Language::Condition.from_json(cond_json.to_json)
    rescue ex
      condition_json.add_error("AST de condición inválido: #{ex.message}")
      return
    end

    validation = Core::Language::AstValidator.validate(ast)
    unless validation.valid?
      validation.errors.each { |err| condition_json.add_error(err) }
      return
    end

    version_id = product_version_id.value || record.try(&.product_version_id)
    return if version_id.nil?

    refs = Core::Language::AstReferenceExtractor.extract(ast)

    unless refs.decisions.empty?
      existing_decisions = ProductDecisionQuery.new
        .product_version_id(version_id)
        .results
        .map(&.key)
        .to_set
      refs.decisions.each do |key|
        unless existing_decisions.includes?(key)
          condition_json.add_error("Referencia a decisión inexistente: d.#{key}")
        end
      end
    end

    unless refs.variables.empty?
      existing_vars = ProductVariableQuery.new
        .product_version_id(version_id)
        .results
        .map(&.key)
        .to_set
      refs.variables.each do |key|
        unless existing_vars.includes?(key)
          condition_json.add_error("Referencia a variable inexistente: v.#{key}")
        end
      end
    end

    unless refs.resources.empty?
      existing_resources = ResourceQuery.new
        .workshop_id(workshop_id)
        .results
        .map(&.internal_name)
        .to_set
      refs.resources.each do |code|
        unless existing_resources.includes?(code)
          condition_json.add_error("Referencia a recurso inexistente en el taller: r.#{code}")
        end
      end
    end
  end

  private def validate_actions_payload
    payload = actions_payload
    return if payload.nil?

    if payload.empty?
      name.add_error("la regla debe tener al menos una acción")
      return
    end

    payload.each_with_index do |item, idx|
      h = item.as_h?
      if h.nil?
        name.add_error("acción ##{idx + 1} debe ser un objeto JSON")
        next
      end

      action_type = h["action_type"]?.try(&.as_s?)
      params = h["params_json"]?.try(&.as_h?)

      if action_type.nil? || !RuleAction::VALID_TYPES.includes?(action_type)
        name.add_error("acción ##{idx + 1} tiene tipo inválido: #{action_type}")
        next
      end

      if params.nil?
        name.add_error("acción ##{idx + 1} requiere params_json")
        next
      end

      validate_action_params(action_type, params, idx + 1)
    end
  end

  private def validate_action_params(action_type : String, params : Hash(String, JSON::Any), index : Int32)
    case action_type
    when "bloquear_opcion"
      if params["decision_key"]?.try(&.as_s?).to_s.strip.empty? ||
         params["option_key"]?.try(&.as_s?).to_s.strip.empty?
        name.add_error("acción ##{index} (bloquear_opcion) requiere decision_key y option_key")
      end
    when "exigir_decision"
      if params["decision_key"]?.try(&.as_s?).to_s.strip.empty?
        name.add_error("acción ##{index} (exigir_decision) requiere decision_key")
      end
    when "ajustar_precio"
      mode = params["mode"]?.try(&.as_s?)
      amount = params["amount"]?.try(&.as_i64?)
      unless mode == "fixed_cents" || mode == "percent_bp"
        name.add_error("acción ##{index} (ajustar_precio) requiere mode 'fixed_cents' o 'percent_bp'")
      end
      if amount.nil?
        name.add_error("acción ##{index} (ajustar_precio) requiere amount entero (Int64)")
      end
    when "agregar_tiempo"
      unit = params["unit"]?.try(&.as_s?)
      amount = params["amount"]?.try(&.as_f?) || params["amount"]?.try(&.as_i64?).try(&.to_f64)
      unless unit == "hours" || unit == "days"
        name.add_error("acción ##{index} (agregar_tiempo) requiere unit 'hours' o 'days'")
      end
      if amount.nil? || amount <= 0
        name.add_error("acción ##{index} (agregar_tiempo) requiere amount > 0")
      end
    when "aviso"
      severity = params["severity"]?.try(&.as_s?)
      message = params["message"]?.try(&.as_s?)
      unless severity == "info" || severity == "warning"
        name.add_error("acción ##{index} (aviso) requiere severity 'info' o 'warning'")
      end
      if message.to_s.strip.empty?
        name.add_error("acción ##{index} (aviso) requiere message")
      end
    when "forzar_ruta"
      if params["target_node_key"]?.try(&.as_s?).to_s.strip.empty?
        name.add_error("acción ##{index} (forzar_ruta) requiere target_node_key")
      end
    end
  end

  private def sync_actions(saved_rule : Rule)
    payload = actions_payload
    return if payload.nil?

    RuleActionQuery.new.rule_id(saved_rule.id).delete
    payload.each_with_index do |item, idx|
      h = item.as_h
      SaveRuleAction.create!(
        rule_id: saved_rule.id,
        action_type: h["action_type"].as_s,
        params_json: h["params_json"],
        sort_order: h["sort_order"]?.try(&.as_i?) || idx
      )
    end
  end
end
