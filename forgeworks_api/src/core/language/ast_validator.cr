module Core::Language
  struct ValidationResult
    getter errors : Array(String)
    getter max_depth : Int32
    getter node_count : Int32

    def initialize(@errors : Array(String), @max_depth : Int32, @node_count : Int32)
    end

    def valid? : Bool
      @errors.empty?
    end
  end

  struct ExtractedRefs
    getter decisions : Set(String)
    getter variables : Set(String)
    getter resources : Set(String)
    getter quotes : Set(String)

    def initialize
      @decisions = Set(String).new
      @variables = Set(String).new
      @resources = Set(String).new
      @quotes = Set(String).new
    end
  end

  class AstValidator
    MAX_DEPTH            = 10
    MAX_NODES            = 200
    VALID_COMPARISON_OPS = %w[= != > >= < <= contiene en]
    VALID_GROUP_OPS      = %w[y o]
    VALID_ARITHMETIC_OPS = %w[+ - * /]
    VALID_NAMESPACES     = %w[d v r c]
    VALID_FUNCTIONS      = %w[consumo contiene min max redondear abs ceil floor sqrt]

    def self.validate(condition : Condition) : ValidationResult
      errors = [] of String
      node_count = 0
      max_depth = 0

      walk_condition(condition, 1, errors, pointerof(node_count), pointerof(max_depth))

      if max_depth > MAX_DEPTH
        errors << "La profundidad del árbol (#{max_depth}) supera el máximo permitido (#{MAX_DEPTH})"
      end

      if node_count > MAX_NODES
        errors << "El total de nodos (#{node_count}) supera el máximo permitido (#{MAX_NODES})"
      end

      ValidationResult.new(errors, max_depth, node_count)
    end

    private def self.walk_condition(
      cond : Condition,
      depth : Int32,
      errors : Array(String),
      node_count : Pointer(Int32),
      max_depth : Pointer(Int32),
    ) : Nil
      node_count.value += 1
      max_depth.value = depth if depth > max_depth.value

      case cond
      when Group
        unless VALID_GROUP_OPS.includes?(cond.operator)
          errors << "Operador de grupo inválido: '#{cond.operator}'"
        end
        if cond.children.empty?
          errors << "Un grupo lógico (#{cond.operator.upcase}) debe contener al menos una condición"
        end
        cond.children.each do |child|
          walk_condition(child, depth + 1, errors, node_count, max_depth)
        end
      when Negation
        walk_condition(cond.child, depth + 1, errors, node_count, max_depth)
      when Comparison
        unless VALID_COMPARISON_OPS.includes?(cond.operator)
          errors << "Operador de comparación inválido: '#{cond.operator}'"
        end
        walk_expression(cond.left, depth + 1, errors, node_count, max_depth)
        walk_expression(cond.right, depth + 1, errors, node_count, max_depth)
      end
    end

    private def self.walk_expression(
      expr : Expression,
      depth : Int32,
      errors : Array(String),
      node_count : Pointer(Int32),
      max_depth : Pointer(Int32),
    ) : Nil
      node_count.value += 1
      max_depth.value = depth if depth > max_depth.value

      case expr
      when Literal
        # Any JSON literal is structurally valid
      when Ref
        unless VALID_NAMESPACES.includes?(expr.namespace)
          errors << "Namespace de referencia inválido: '#{expr.namespace}'"
        end
        if expr.key.strip.empty?
          errors << "La clave de referencia no puede estar vacía"
        end
      when Arithmetic
        unless VALID_ARITHMETIC_OPS.includes?(expr.operator)
          errors << "Operador aritmético inválido: '#{expr.operator}'"
        end
        walk_expression(expr.left, depth + 1, errors, node_count, max_depth)
        walk_expression(expr.right, depth + 1, errors, node_count, max_depth)
      when Call
        unless VALID_FUNCTIONS.includes?(expr.function)
          errors << "Función no soportada: '#{expr.function}'"
        end
        if expr.arguments.empty?
          errors << "La función '#{expr.function}' requiere al menos un argumento"
        end
        expr.arguments.each do |arg|
          walk_expression(arg, depth + 1, errors, node_count, max_depth)
        end
      when IfExpr
        walk_condition(expr.condition, depth + 1, errors, node_count, max_depth)
        walk_expression(expr.then_expr, depth + 1, errors, node_count, max_depth)
        walk_expression(expr.else_expr, depth + 1, errors, node_count, max_depth)
      end
    end
  end

  class AstReferenceExtractor
    def self.extract(condition : Condition) : ExtractedRefs
      refs = ExtractedRefs.new
      walk_condition(condition, refs)
      refs
    end

    private def self.walk_condition(cond : Condition, refs : ExtractedRefs) : Nil
      case cond
      when Group
        cond.children.each { |c| walk_condition(c, refs) }
      when Negation
        walk_condition(cond.child, refs)
      when Comparison
        walk_expression(cond.left, refs)
        walk_expression(cond.right, refs)
      end
    end

    private def self.walk_expression(expr : Expression, refs : ExtractedRefs) : Nil
      case expr
      when Literal
      when Ref
        case expr.namespace
        when "d" then refs.decisions << expr.key
        when "v" then refs.variables << expr.key
        when "r" then refs.resources << expr.key
        when "c" then refs.quotes << expr.key
        end
      when Arithmetic
        walk_expression(expr.left, refs)
        walk_expression(expr.right, refs)
      when Call
        if expr.function == "consumo" && expr.arguments.size == 1
          arg = expr.arguments[0]
          if arg.is_a?(Literal) && (str = arg.value.as_s?)
            refs.resources << str
          elsif arg.is_a?(Ref) && arg.namespace == "r"
            refs.resources << arg.key
          end
        end
        expr.arguments.each { |a| walk_expression(a, refs) }
      when IfExpr
        walk_condition(expr.condition, refs)
        walk_expression(expr.then_expr, refs)
        walk_expression(expr.else_expr, refs)
      end
    end
  end
end
