module ExpressionEvaluator
  class Error < Exception
  end

  class SyntaxError < Error
  end

  class MathError < Error
  end

  enum TokenKind
    Number
    Variable
    Identifier
    Plus
    Minus
    Star
    Slash
    Caret
    LParen
    RParen
    Comma
    Eof
  end

  struct Token
    getter kind : TokenKind
    getter value : String
    getter position : Int32

    def initialize(@kind, @value, @position)
    end
  end

  abstract class Node
    abstract def eval(context : Hash(String, Float64)) : Float64
  end

  class NumberNode < Node
    def initialize(@value : Float64)
    end

    def eval(context : Hash(String, Float64)) : Float64
      @value
    end
  end

  class VariableNode < Node
    def initialize(@name : String)
    end

    def eval(context : Hash(String, Float64)) : Float64
      context[@name]? || raise MathError.new("Variable '#{@name}' no encontrada en el contexto de evaluación")
    end
  end

  class UnaryNode < Node
    def initialize(@op : TokenKind, @operand : Node)
    end

    def eval(context : Hash(String, Float64)) : Float64
      val = @operand.eval(context)
      @op.minus? ? -val : val
    end
  end

  class BinaryNode < Node
    def initialize(@op : TokenKind, @left : Node, @right : Node)
    end

    def eval(context : Hash(String, Float64)) : Float64
      l = @left.eval(context)
      r = @right.eval(context)

      result = case @op
               when TokenKind::Plus
                 l + r
               when TokenKind::Minus
                 l - r
               when TokenKind::Star
                 l * r
               when TokenKind::Slash
                 raise MathError.new("División por cero en la expresión") if r == 0.0
                 l / r
               when TokenKind::Caret
                 l ** r
               else
                 raise SyntaxError.new("Operador binario no soportado")
               end

      if result.nan? || result.infinite?
        raise MathError.new("La evaluación produjo un resultado numérico inválido")
      end

      result
    end
  end

  class CallNode < Node
    def initialize(@name : String, @args : Array(Node))
    end

    def eval(context : Hash(String, Float64)) : Float64
      values = @args.map(&.eval(context))

      result = case @name
               when "abs"
                 values[0].abs
               when "ceil"
                 values[0].ceil
               when "floor"
                 values[0].floor
               when "round"
                 if values.size == 2
                   values[0].round(values[1].to_i)
                 else
                   values[0].round
                 end
               when "sqrt"
                 raise MathError.new("No se puede calcular la raíz cuadrada de un número negativo") if values[0] < 0.0
                 Math.sqrt(values[0])
               when "min"
                 values.min
               when "max"
                 values.max
               else
                 raise SyntaxError.new("Función '#{@name}' no soportada")
               end

      if result.nan? || result.infinite?
        raise MathError.new("La función '#{@name}' produjo un resultado numérico inválido")
      end

      result
    end
  end

  class Tokenizer
    def initialize(@input : String)
      @pos = 0
    end

    def tokenize : Array(Token)
      tokens = [] of Token

      while @pos < @input.size
        ch = @input[@pos]

        if ch.whitespace?
          @pos += 1
          next
        end

        if ch.ascii_number? || (ch == '.' && peek_digit?)
          tokens << read_number
          next
        end

        if ch.ascii_letter? || ch == '_'
          tokens << read_identifier_or_variable
          next
        end

        start = @pos
        @pos += 1

        tokens << case ch
        when '+' then Token.new(TokenKind::Plus, "+", start)
        when '-' then Token.new(TokenKind::Minus, "-", start)
        when '*' then Token.new(TokenKind::Star, "*", start)
        when '/' then Token.new(TokenKind::Slash, "/", start)
        when '^' then Token.new(TokenKind::Caret, "^", start)
        when '(' then Token.new(TokenKind::LParen, "(", start)
        when ')' then Token.new(TokenKind::RParen, ")", start)
        when ',' then Token.new(TokenKind::Comma, ",", start)
        else
          raise SyntaxError.new("Carácter inesperado '#{ch}' en posición #{start}")
        end
      end

      tokens << Token.new(TokenKind::Eof, "", @pos)
      tokens
    end

    private def peek_digit? : Bool
      @pos + 1 < @input.size && @input[@pos + 1].ascii_number?
    end

    private def read_number : Token
      start = @pos
      dot_count = 0

      while @pos < @input.size
        ch = @input[@pos]
        if ch.ascii_number?
          @pos += 1
        elsif ch == '.'
          dot_count += 1
          raise SyntaxError.new("Número decimal inválido en posición #{start}") if dot_count > 1
          @pos += 1
        else
          break
        end
      end

      raw = @input[start...@pos]
      raise SyntaxError.new("Número inválido '#{raw}' en posición #{start}") if raw == "." || raw.ends_with?('.')
      Token.new(TokenKind::Number, raw, start)
    end

    private def read_identifier_or_variable : Token
      start = @pos

      while @pos < @input.size && (@input[@pos].ascii_alphanumeric? || @input[@pos] == '_')
        @pos += 1
      end

      prefix = @input[start...@pos]

      if @pos < @input.size && @input[@pos] == '.'
        @pos += 1
        key_start = @pos

        while @pos < @input.size && (@input[@pos].ascii_alphanumeric? || @input[@pos] == '_')
          @pos += 1
        end

        key = @input[key_start...@pos]
        if key.empty?
          raise SyntaxError.new("Referencia incompleta '#{prefix}.' en posición #{start}")
        end

        full = "#{prefix}.#{key}"
        unless prefix == "d" || prefix == "v"
          raise SyntaxError.new("Prefijo '#{prefix}.' no permitido en expresiones (usa d.* o v.*)")
        end

        return Token.new(TokenKind::Variable, full, start)
      end

      Token.new(TokenKind::Identifier, prefix, start)
    end
  end

  class Parser
    SUPPORTED_FUNCTIONS = {
      "abs"   => {1, 1},
      "ceil"  => {1, 1},
      "floor" => {1, 1},
      "sqrt"  => {1, 1},
      "round" => {1, 2},
      "min"   => {2, Int32::MAX},
      "max"   => {2, Int32::MAX},
    }

    def initialize(@tokens : Array(Token))
      @index = 0
    end

    def parse : Node
      if current.kind.eof?
        raise SyntaxError.new("La expresión no puede estar vacía")
      end

      node = parse_expression

      unless current.kind.eof?
        raise SyntaxError.new("Token inesperado '#{current.value}' en posición #{current.position}")
      end

      node
    end

    private def current : Token
      @tokens[@index]
    end

    private def advance : Token
      tok = @tokens[@index]
      @index += 1 if @index < @tokens.size - 1
      tok
    end

    private def parse_expression : Node
      left = parse_term

      while current.kind.plus? || current.kind.minus?
        op = advance.kind
        right = parse_term
        left = BinaryNode.new(op, left, right)
      end

      left
    end

    private def parse_term : Node
      left = parse_unary

      while current.kind.star? || current.kind.slash?
        op = advance.kind
        right = parse_unary
        left = BinaryNode.new(op, left, right)
      end

      left
    end

    private def parse_unary : Node
      if current.kind.plus? || current.kind.minus?
        op = advance.kind
        operand = parse_unary
        return UnaryNode.new(op, operand)
      end

      parse_power
    end

    private def parse_power : Node
      left = parse_primary

      if current.kind.caret?
        advance
        right = parse_unary
        return BinaryNode.new(TokenKind::Caret, left, right)
      end

      left
    end

    private def parse_primary : Node
      tok = current

      case tok.kind
      when TokenKind::Number
        advance
        NumberNode.new(tok.value.to_f64)
      when TokenKind::Variable
        advance
        VariableNode.new(tok.value)
      when TokenKind::Identifier
        parse_function_call
      when TokenKind::LParen
        advance
        inner = parse_expression
        unless current.kind.r_paren?
          raise SyntaxError.new("Falta paréntesis de cierre ')' en posición #{current.position}")
        end
        advance
        inner
      else
        raise SyntaxError.new("Se esperaba un número, variable o '(' en posición #{tok.position}")
      end
    end

    private def parse_function_call : Node
      ident = advance
      func_name = ident.value.downcase

      unless current.kind.l_paren?
        raise SyntaxError.new("Identificador desconocido '#{ident.value}' (las referencias deben llevar prefijo d. o v.)")
      end

      arity = SUPPORTED_FUNCTIONS[func_name]?
      unless arity
        raise SyntaxError.new("Función '#{ident.value}' no soportada")
      end

      advance # '('
      args = [] of Node

      unless current.kind.r_paren?
        args << parse_expression
        while current.kind.comma?
          advance
          args << parse_expression
        end
      end

      unless current.kind.r_paren?
        raise SyntaxError.new("Falta ')' al cerrar la función '#{func_name}' en posición #{current.position}")
      end
      advance # ')'

      min_args, max_args = arity
      if args.size < min_args || args.size > max_args
        raise SyntaxError.new("La función '#{func_name}' recibió #{args.size} argumentos inválidos")
      end

      CallNode.new(func_name, args)
    end
  end

  def self.parse(expression : String) : Node
    tokens = Tokenizer.new(expression).tokenize
    Parser.new(tokens).parse
  end

  def self.validate_syntax(expression : String) : Bool
    parse(expression)
    true
  end

  def self.evaluate(expression : String, context : Hash(String, Float64) = {} of String => Float64) : Float64
    parse(expression).eval(context)
  end
end
