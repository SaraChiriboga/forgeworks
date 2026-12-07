require "json"

module Core::Language
  class Evaluator
    def self.evaluate(condition : Condition, context : EvaluationContext, depth : Int32 = 1) : {Bool, EvaluationTrace}
      case condition
      when Group
        evaluate_group(condition, context, depth)
      when Negation
        child_res, child_trace = evaluate(condition.child, context, depth + 1)
        res = !child_res
        trace = EvaluationTrace.new(
          node_type: "not",
          depth: depth,
          description: "NO (#{child_trace.description})",
          result: JSON::Any.new(res),
          error: child_trace.error,
          children: [child_trace]
        )
        {res, trace}
      when Comparison
        evaluate_comparison(condition, context, depth)
      else
        trace = EvaluationTrace.new(
          node_type: "unknown",
          depth: depth,
          description: "Nodo de condición desconocido",
          result: JSON::Any.new(false),
          error: "Tipo de condición no soportado"
        )
        {false, trace}
      end
    end

    def self.evaluate_expression(expr : Expression, context : EvaluationContext, depth : Int32 = 1) : {JSON::Any, EvaluationTrace}
      case expr
      when Literal
        trace = EvaluationTrace.new(
          node_type: "literal",
          depth: depth,
          description: expr.value.to_json,
          result: expr.value
        )
        {expr.value, trace}
      when Ref
        val, err = context.resolve_ref(expr)
        resolved = val || JSON::Any.new(nil)
        trace = EvaluationTrace.new(
          node_type: "ref",
          depth: depth,
          description: expr.full_key,
          result: resolved,
          error: err
        )
        {resolved, trace}
      when Arithmetic
        evaluate_arithmetic(expr, context, depth)
      when Call
        evaluate_call(expr, context, depth)
      when IfExpr
        cond_res, cond_trace = evaluate(expr.condition, context, depth + 1)
        if cond_trace.error
          trace = EvaluationTrace.new(
            node_type: "if",
            depth: depth,
            description: "si(#{cond_trace.description})",
            result: JSON::Any.new(nil),
            error: cond_trace.error,
            children: [cond_trace]
          )
          return {JSON::Any.new(nil), trace}
        end

        branch_name = cond_res ? "then" : "else"
        chosen_expr = cond_res ? expr.then_expr : expr.else_expr
        branch_val, branch_trace = evaluate_expression(chosen_expr, context, depth + 1)

        trace = EvaluationTrace.new(
          node_type: "if",
          depth: depth,
          description: "si(#{cond_trace.description}) -> #{branch_name}",
          result: branch_val,
          branch_taken: branch_name,
          error: branch_trace.error,
          children: [cond_trace, branch_trace]
        )
        {branch_val, trace}
      else
        trace = EvaluationTrace.new(
          node_type: "unknown",
          depth: depth,
          description: "Expresión desconocida",
          result: JSON::Any.new(nil),
          error: "Tipo de expresión no soportado"
        )
        {JSON::Any.new(nil), trace}
      end
    end

    private def self.evaluate_group(group : Group, context : EvaluationContext, depth : Int32) : {Bool, EvaluationTrace}
      child_traces = [] of EvaluationTrace
      results = [] of Bool
      first_error : String? = nil

      group.children.each do |child|
        res, ctrace = evaluate(child, context, depth + 1)
        child_traces << ctrace
        results << res
        first_error ||= ctrace.error
      end

      final_res = case group.operator
                  when "y" then results.all?
                  when "o" then results.any?
                  else          false
                  end

      trace = EvaluationTrace.new(
        node_type: "group",
        depth: depth,
        description: "Grupo #{group.operator.upcase} (#{group.children.size} condiciones)",
        result: JSON::Any.new(final_res),
        error: first_error,
        children: child_traces
      )
      {final_res, trace}
    end

    private def self.evaluate_comparison(comp : Comparison, context : EvaluationContext, depth : Int32) : {Bool, EvaluationTrace}
      left_val, left_trace = evaluate_expression(comp.left, context, depth + 1)
      right_val, right_trace = evaluate_expression(comp.right, context, depth + 1)

      if err = (left_trace.error || right_trace.error)
        trace = EvaluationTrace.new(
          node_type: "comparison",
          depth: depth,
          description: "#{left_trace.description} #{comp.operator} #{right_trace.description}",
          result: JSON::Any.new(false),
          error: err,
          children: [left_trace, right_trace]
        )
        return {false, trace}
      end

      res, err = apply_comparison(left_val, comp.operator, right_val)
      trace = EvaluationTrace.new(
        node_type: "comparison",
        depth: depth,
        description: "#{left_trace.description} (#{left_val.to_json}) #{comp.operator} #{right_trace.description} (#{right_val.to_json})",
        result: JSON::Any.new(res),
        error: err,
        children: [left_trace, right_trace]
      )
      {res, trace}
    end

    private def self.apply_comparison(left : JSON::Any, op : String, right : JSON::Any) : {Bool, String?}
      case op
      when "="
        {values_equal?(left, right), nil}
      when "!="
        {!values_equal?(left, right), nil}
      when ">", ">=", "<", "<="
        ln = to_number?(left)
        rn = to_number?(right)
        if ln.nil? || rn.nil?
          return {false, "Incompatibilidad de tipos: operador '#{op}' requiere operandos numéricos"}
        end
        res = case op
              when ">"  then ln > rn
              when ">=" then ln >= rn
              when "<"  then ln < rn
              when "<=" then ln <= rn
              else           false
              end
        {res, nil}
      when "contiene"
        if arr = left.as_a?
          {arr.any? { |el| values_equal?(el, right) }, nil}
        elsif str = left.as_s?
          rstr = right.as_s? || right.to_s
          {str.downcase.includes?(rstr.downcase), nil}
        else
          {false, "Operador 'contiene' requiere una lista o cadena a la izquierda"}
        end
      when "en"
        if arr = right.as_a?
          {arr.any? { |el| values_equal?(el, left) }, nil}
        else
          {false, "Operador 'en' requiere una lista a la derecha"}
        end
      else
        {false, "Operador desconocido: #{op}"}
      end
    end

    private def self.evaluate_arithmetic(expr : Arithmetic, context : EvaluationContext, depth : Int32) : {JSON::Any, EvaluationTrace}
      left_val, left_trace = evaluate_expression(expr.left, context, depth + 1)
      right_val, right_trace = evaluate_expression(expr.right, context, depth + 1)

      if err = (left_trace.error || right_trace.error)
        return {
          JSON::Any.new(nil),
          EvaluationTrace.new(
            node_type: "arithmetic",
            depth: depth,
            description: "#{left_trace.description} #{expr.operator} #{right_trace.description}",
            result: JSON::Any.new(nil),
            error: err,
            children: [left_trace, right_trace]
          ),
        }
      end

      ln = to_number?(left_val)
      rn = to_number?(right_val)
      if ln.nil? || rn.nil?
        return {
          JSON::Any.new(nil),
          EvaluationTrace.new(
            node_type: "arithmetic",
            depth: depth,
            description: "#{left_trace.description} #{expr.operator} #{right_trace.description}",
            result: JSON::Any.new(nil),
            error: "Operación aritmética '#{expr.operator}' requiere operandos numéricos",
            children: [left_trace, right_trace]
          ),
        }
      end

      if expr.operator == "/" && rn == 0.0
        return {
          JSON::Any.new(nil),
          EvaluationTrace.new(
            node_type: "arithmetic",
            depth: depth,
            description: "#{left_trace.description} / #{right_trace.description}",
            result: JSON::Any.new(nil),
            error: "División por cero",
            children: [left_trace, right_trace]
          ),
        }
      end

      res = case expr.operator
            when "+" then ln + rn
            when "-" then ln - rn
            when "*" then ln * rn
            when "/" then ln / rn
            else          0.0
            end

      val = JSON::Any.new(res)
      trace = EvaluationTrace.new(
        node_type: "arithmetic",
        depth: depth,
        description: "(#{left_trace.description} #{expr.operator} #{right_trace.description})",
        result: val,
        children: [left_trace, right_trace]
      )
      {val, trace}
    end

    private def self.evaluate_call(expr : Call, context : EvaluationContext, depth : Int32) : {JSON::Any, EvaluationTrace}
      if expr.function == "consumo" && expr.arguments.size == 1
        arg = expr.arguments[0]
        resource_key = if arg.is_a?(Literal)
                         arg.value.as_s?
                       elsif arg.is_a?(Ref)
                         arg.key
                       else
                         nil
                       end
        if resource_key
          val, err = context.resolve_consumption(resource_key)
          resolved = val ? JSON::Any.new(val) : JSON::Any.new(nil)
          return {
            resolved,
            EvaluationTrace.new(
              node_type: "call",
              depth: depth,
              description: "consumo(#{resource_key})",
              result: resolved,
              error: err
            ),
          }
        end
      end

      arg_vals = [] of JSON::Any
      arg_traces = [] of EvaluationTrace
      expr.arguments.each do |a|
        v, t = evaluate_expression(a, context, depth + 1)
        arg_vals << v
        arg_traces << t
        if t.error
          return {
            JSON::Any.new(nil),
            EvaluationTrace.new(
              node_type: "call",
              depth: depth,
              description: "#{expr.function}(...)",
              result: JSON::Any.new(nil),
              error: t.error,
              children: arg_traces
            ),
          }
        end
      end

      result, err = apply_function(expr.function, arg_vals)
      trace = EvaluationTrace.new(
        node_type: "call",
        depth: depth,
        description: "#{expr.function}(#{arg_traces.map(&.description).join(", ")})",
        result: result,
        error: err,
        children: arg_traces
      )
      {result, trace}
    end

    private def self.apply_function(fn : String, args : Array(JSON::Any)) : {JSON::Any, String?}
      case fn
      when "contiene"
        return {JSON::Any.new(false), "contiene() requiere 2 argumentos"} unless args.size == 2
        res, err = apply_comparison(args[0], "contiene", args[1])
        {JSON::Any.new(res), err}
      when "min", "max"
        nums = args.compact_map { |a| to_number?(a) }
        return {JSON::Any.new(nil), "#{fn}() requiere argumentos numéricos"} if nums.size != args.size || nums.empty?
        val = fn == "min" ? nums.min : nums.max
        {JSON::Any.new(val), nil}
      when "redondear"
        num = to_number?(args[0])
        return {JSON::Any.new(nil), "redondear() requiere un número"} if num.nil?
        decimals = args.size > 1 ? (to_number?(args[1]).try(&.to_i) || 0) : 0
        {JSON::Any.new(num.round(decimals)), nil}
      when "abs"
        num = to_number?(args[0])
        return {JSON::Any.new(nil), "abs() requiere un número"} if num.nil?
        {JSON::Any.new(num.abs), nil}
      when "ceil"
        num = to_number?(args[0])
        return {JSON::Any.new(nil), "ceil() requiere un número"} if num.nil?
        {JSON::Any.new(num.ceil), nil}
      when "floor"
        num = to_number?(args[0])
        return {JSON::Any.new(nil), "floor() requiere un número"} if num.nil?
        {JSON::Any.new(num.floor), nil}
      when "sqrt"
        num = to_number?(args[0])
        return {JSON::Any.new(nil), "sqrt() requiere un número no negativo"} if num.nil? || num < 0
        {JSON::Any.new(Math.sqrt(num)), nil}
      else
        {JSON::Any.new(nil), "Función no soportada: #{fn}"}
      end
    end

    private def self.to_number?(val : JSON::Any) : Float64?
      if f = val.as_f?
        f
      elsif i = val.as_i64?
        i.to_f64
      elsif s = val.as_s?
        s.to_f64?
      else
        nil
      end
    end

    private def self.values_equal?(a : JSON::Any, b : JSON::Any) : Bool
      if (an = to_number?(a)) && (bn = to_number?(b))
        (an - bn).abs < 1e-9
      else
        a == b
      end
    end
  end
end
