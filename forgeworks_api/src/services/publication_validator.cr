require "json"

class PublicationValidator
  struct ValidationItem
    include JSON::Serializable

    getter severity : String # "error" | "warning"
    getter code : String
    getter section : String # "decisiones" | "variables" | "costos" | "reglas" | "grafo"
    getter message : String

    def initialize(@severity : String, @code : String, @section : String, @message : String)
    end
  end

  struct ValidationReport
    include JSON::Serializable

    getter valid : Bool
    getter errors : Array(ValidationItem)
    getter warnings : Array(ValidationItem)

    def initialize(@valid : Bool, @errors : Array(ValidationItem), @warnings : Array(ValidationItem))
    end
  end

  def self.validate(version_id : Int64) : ValidationReport
    errors = [] of ValidationItem
    warnings = [] of ValidationItem

    decisions = ProductDecisionQuery.new.product_version_id(version_id).results
    variables = ProductVariableQuery.new.product_version_id(version_id).results
    cost_model = CostModelQuery.new.product_version_id(version_id).first?
    rules = RuleQuery.new.product_version_id(version_id).results
    nodes = GraphNodeQuery.new.product_version_id(version_id).results
    edges = GraphEdgeQuery.new.product_version_id(version_id).results

    # 1. CostModel obligatorio
    if cost_model.nil?
      errors << ValidationItem.new("error", "MISSING_COST_MODEL", "costos", "Debe configurar un Modelo de Costos antes de publicar.")
    end

    # 2. Variables, consumos y etapas: validar ciclos y referencias d.* / v.* existentes
    decision_keys = decisions.map(&.key).to_set
    variable_keys = variables.map(&.key).to_set

    if !variables.empty?
      vars_map = Hash(String, String).new
      variables.each do |v|
        vars_map[v.key] = v.expression
        tokens = DependencyGraphResolver.extract_tokens(v.expression)
        tokens.decisions.each do |dk|
          unless decision_keys.includes?(dk)
            errors << ValidationItem.new("error", "UNKNOWN_DECISION_REF", "variables", "Variable v.#{v.key} referencia a d.#{dk}, que no existe en Decisiones.")
          end
        end
      end
      begin
        DependencyGraphResolver.resolve(vars_map)
      rescue ex : DependencyGraphResolver::Error
        errors << ValidationItem.new("error", "VARIABLE_CYCLE", "variables", "Error en variables derivadas: #{ex.message}")
      end
    end

    consumptions = ProductResourceConsumptionQuery.new.product_version_id(version_id).preload_resource.results
    consumptions.each do |c|
      tokens = DependencyGraphResolver.extract_tokens(c.expression)
      tokens.decisions.each do |dk|
        unless decision_keys.includes?(dk)
          errors << ValidationItem.new("error", "UNKNOWN_DECISION_REF", "variables", "Consumo de '#{c.resource.name}' referencia a d.#{dk}, que no existe.")
        end
      end
      tokens.variables.each do |vk|
        unless variable_keys.includes?(vk)
          errors << ValidationItem.new("error", "UNKNOWN_VARIABLE_REF", "variables", "Consumo de '#{c.resource.name}' referencia a v.#{vk}, que no existe.")
        end
      end
    end

    stages = ProductionStageQuery.new.product_version_id(version_id).results
    stages.each do |s|
      [s.hours_expr, s.wait_hours_expr].each do |expr|
        next if expr.strip.empty?
        tokens = DependencyGraphResolver.extract_tokens(expr)
        tokens.decisions.each do |dk|
          unless decision_keys.includes?(dk)
            errors << ValidationItem.new("error", "UNKNOWN_DECISION_REF", "costos", "Etapa '#{s.name}' referencia a d.#{dk}, que no existe.")
          end
        end
        tokens.variables.each do |vk|
          unless variable_keys.includes?(vk)
            errors << ValidationItem.new("error", "UNKNOWN_VARIABLE_REF", "costos", "Etapa '#{s.name}' referencia a v.#{vk}, que no existe.")
          end
        end
      end
    end

    # 3. Reglas: validar AST
    rules.each do |rule|
      begin
        cond = Core::Language::Condition.from_json(rule.condition_json.to_json)
        res = Core::Language::AstValidator.validate(cond)
        unless res.valid?
          errors << ValidationItem.new("error", "INVALID_RULE_AST", "reglas", "Regla '#{rule.name}': #{res.errors.join(", ")}")
        end
      rescue ex
        errors << ValidationItem.new("error", "INVALID_RULE_AST", "reglas", "Regla '#{rule.name}' tiene AST inválido: #{ex.message}")
      end
    end

    # 4. Grafo: diagnósticos BFS, inicio/fin, nodos sin salida, bifurcaciones incompletas
    diag = GraphDiagnosticsService.analyze(nodes, edges)
    diag.issues.each do |issue|
      item = ValidationItem.new(issue.severity, issue.code, "grafo", issue.message)
      if issue.severity == "error"
        errors << item
      else
        warnings << item
      end
    end

    # 5. Advertencias: decisiones no colocadas en ningún nodo 'paso'
    used_decision_ids = Set(Int64).new
    nodes.each do |n|
      next unless n.node_type == "paso"
      n.decision_ids.each { |id| used_decision_ids.add(id) }
    end
    decisions.each do |dec|
      unless used_decision_ids.includes?(dec.id)
        warnings << ValidationItem.new("warning", "UNUSED_DECISION", "decisiones", "La decisión 'd.#{dec.key}' no está asignada a ningún nodo de paso en el grafo.")
      end
    end

    ValidationReport.new(
      valid: errors.empty?,
      errors: errors,
      warnings: warnings
    )
  end
end
