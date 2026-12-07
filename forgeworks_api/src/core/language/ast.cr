require "json"

module Core::Language
  abstract class Condition
    include JSON::Serializable

    use_json_discriminator "type", {
      "comparison" => Comparison,
      "group"      => Group,
      "not"        => Negation,
    }
  end

  abstract class Expression
    include JSON::Serializable

    use_json_discriminator "type", {
      "literal"    => Literal,
      "ref"        => Ref,
      "arithmetic" => Arithmetic,
      "call"       => Call,
      "if"         => IfExpr,
    }
  end

  class Comparison < Condition
    getter type : String = "comparison"
    getter left : Expression
    getter operator : String
    getter right : Expression
    getter id : String? = nil

    def initialize(@left : Expression, @operator : String, @right : Expression, @id : String? = nil)
    end
  end

  class Group < Condition
    getter type : String = "group"
    getter operator : String
    getter children : Array(Condition)
    getter id : String? = nil

    def initialize(@operator : String, @children : Array(Condition), @id : String? = nil)
    end
  end

  class Negation < Condition
    getter type : String = "not"
    getter child : Condition
    getter id : String? = nil

    def initialize(@child : Condition, @id : String? = nil)
    end
  end

  class Literal < Expression
    getter type : String = "literal"
    getter value : JSON::Any
    getter id : String? = nil

    def initialize(@value : JSON::Any, @id : String? = nil)
    end
  end

  class Ref < Expression
    getter type : String = "ref"
    getter namespace : String
    getter key : String
    getter property : String? = nil
    getter id : String? = nil

    def initialize(@namespace : String, @key : String, @property : String? = nil, @id : String? = nil)
    end

    def full_key : String
      if prop = @property
        "#{@namespace}.#{@key}.#{prop}"
      else
        "#{@namespace}.#{@key}"
      end
    end
  end

  class Arithmetic < Expression
    getter type : String = "arithmetic"
    getter left : Expression
    getter operator : String
    getter right : Expression
    getter id : String? = nil

    def initialize(@left : Expression, @operator : String, @right : Expression, @id : String? = nil)
    end
  end

  class Call < Expression
    getter type : String = "call"
    getter function : String
    getter arguments : Array(Expression)
    getter id : String? = nil

    def initialize(@function : String, @arguments : Array(Expression), @id : String? = nil)
    end
  end

  class IfExpr < Expression
    getter type : String = "if"
    getter condition : Condition
    getter then_expr : Expression
    getter else_expr : Expression
    getter id : String? = nil

    def initialize(@condition : Condition, @then_expr : Expression, @else_expr : Expression, @id : String? = nil)
    end
  end
end
