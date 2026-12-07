require "../spec_helper"

describe ExpressionEvaluator do
  describe ".evaluate" do
    it "evalua literales enteros y decimales" do
      ExpressionEvaluator.evaluate("42").should eq(42.0)
      ExpressionEvaluator.evaluate("3.14").should eq(3.14)
      ExpressionEvaluator.evaluate(".5").should eq(0.5)
    end

    it "evalua suma, resta, multiplicacion y division basicas" do
      ExpressionEvaluator.evaluate("10 + 5").should eq(15.0)
      ExpressionEvaluator.evaluate("10 - 3").should eq(7.0)
      ExpressionEvaluator.evaluate("4 * 2.5").should eq(10.0)
      ExpressionEvaluator.evaluate("15 / 4").should eq(3.75)
    end

    it "respeta la precedencia de operadores" do
      ExpressionEvaluator.evaluate("2 + 3 * 4").should eq(14.0)
      ExpressionEvaluator.evaluate("20 - 12 / 3").should eq(16.0)
      ExpressionEvaluator.evaluate("2 * 3 ^ 2").should eq(18.0)
    end

    it "evalua potencias con asociatividad por la derecha" do
      ExpressionEvaluator.evaluate("2 ^ 3 ^ 2").should eq(512.0)
      ExpressionEvaluator.evaluate("2 ^ -2").should eq(0.25)
    end

    it "respeta parentesis simples y anidados" do
      ExpressionEvaluator.evaluate("(2 + 3) * 4").should eq(20.0)
      ExpressionEvaluator.evaluate("((2 + 3) * (4 - 1)) / 3").should eq(5.0)
      ExpressionEvaluator.evaluate("(((1 + 2) * 3) + 1) ^ 2").should eq(100.0)
    end

    it "maneja operadores unarios negativos y positivos" do
      ExpressionEvaluator.evaluate("-5 + 10").should eq(5.0)
      ExpressionEvaluator.evaluate("-(2 + 3) * 2").should eq(-10.0)
      ExpressionEvaluator.evaluate("-2 ^ 2").should eq(-4.0)
      ExpressionEvaluator.evaluate("(-2) ^ 2").should eq(4.0)
      ExpressionEvaluator.evaluate("+7.5").should eq(7.5)
    end

    it "resuelve variables d.* y v.* desde el contexto" do
      ctx = {
        "d.largo_m" => 2.5,
        "d.ancho_m" => 1.2,
        "v.merma"   => 0.15,
      }

      result = ExpressionEvaluator.evaluate("(d.largo_m * d.ancho_m) * (1 + v.merma)", ctx)
      result.should be_close(3.45, 0.0001)
    end

    it "evalua funciones matematicas soportadas" do
      ExpressionEvaluator.evaluate("ceil(2.1)").should eq(3.0)
      ExpressionEvaluator.evaluate("floor(2.9)").should eq(2.0)
      ExpressionEvaluator.evaluate("round(2.6)").should eq(3.0)
      ExpressionEvaluator.evaluate("round(3.14159, 2)").should eq(3.14)
      ExpressionEvaluator.evaluate("abs(-12.5)").should eq(12.5)
      ExpressionEvaluator.evaluate("sqrt(16)").should eq(4.0)
      ExpressionEvaluator.evaluate("min(8, 3, 10)").should eq(3.0)
      ExpressionEvaluator.evaluate("max(8, 3, 10)").should eq(10.0)
    end

    it "combina funciones anidadas con variables" do
      ctx = {"d.largo" => 2.3, "d.ancho" => 1.4}
      ExpressionEvaluator.evaluate("ceil(d.largo * d.ancho) + max(1, 2.5)", ctx).should eq(6.5)
    end

    it "lanza MathError en division por cero" do
      expect_raises(ExpressionEvaluator::MathError, /División por cero/) do
        ExpressionEvaluator.evaluate("10 / (5 - 5)")
      end
    end

    it "lanza MathError en raiz cuadrada de numero negativo" do
      expect_raises(ExpressionEvaluator::MathError, /raíz cuadrada/) do
        ExpressionEvaluator.evaluate("sqrt(-9)")
      end
    end

    it "lanza MathError si falta una variable en el contexto" do
      expect_raises(ExpressionEvaluator::MathError, /d\.inexistente/) do
        ExpressionEvaluator.evaluate("d.inexistente * 2", {} of String => Float64)
      end
    end
  end

  describe ".validate_syntax" do
    it "acepta expresiones validas sin necesidad de contexto" do
      ExpressionEvaluator.validate_syntax("ceil((d.largo * d.ancho) * (1 + v.merma))").should be_true
    end

    it "rechaza expresiones vacias o solo espacios" do
      expect_raises(ExpressionEvaluator::SyntaxError) do
        ExpressionEvaluator.validate_syntax("")
      end

      expect_raises(ExpressionEvaluator::SyntaxError) do
        ExpressionEvaluator.validate_syntax("   ")
      end
    end

    it "rechaza parentesis desbalanceados" do
      expect_raises(ExpressionEvaluator::SyntaxError) do
        ExpressionEvaluator.validate_syntax("(d.largo + 2")
      end

      expect_raises(ExpressionEvaluator::SyntaxError) do
        ExpressionEvaluator.validate_syntax("d.largo + 2)")
      end
    end

    it "rechaza operadores mal ubicados o consecutivos invalidos" do
      expect_raises(ExpressionEvaluator::SyntaxError) do
        ExpressionEvaluator.validate_syntax("2 + * 3")
      end

      expect_raises(ExpressionEvaluator::SyntaxError) do
        ExpressionEvaluator.validate_syntax("d.largo +")
      end
    end

    it "rechaza caracteres no permitidos o intentos de inyeccion" do
      expect_raises(ExpressionEvaluator::SyntaxError) do
        ExpressionEvaluator.validate_syntax("system('ls')")
      end

      expect_raises(ExpressionEvaluator::SyntaxError) do
        ExpressionEvaluator.validate_syntax("d.largo; 1 + 1")
      end
    end

    it "rechaza identificadores sin prefijo d. o v." do
      expect_raises(ExpressionEvaluator::SyntaxError) do
        ExpressionEvaluator.validate_syntax("largo * 2")
      end
    end

    it "rechaza prefijos distintos de d. o v." do
      expect_raises(ExpressionEvaluator::SyntaxError) do
        ExpressionEvaluator.validate_syntax("c.precio * 0.2")
      end
    end

    it "rechaza numeros mal formados y referencias incompletas" do
      expect_raises(ExpressionEvaluator::SyntaxError) do
        ExpressionEvaluator.validate_syntax("1.2.3 + 4")
      end

      expect_raises(ExpressionEvaluator::SyntaxError) do
        ExpressionEvaluator.validate_syntax("d. + 2")
      end
    end

    it "rechaza funciones desconocidas o con aridad incorrecta" do
      expect_raises(ExpressionEvaluator::SyntaxError) do
        ExpressionEvaluator.validate_syntax("sin(1)")
      end

      expect_raises(ExpressionEvaluator::SyntaxError) do
        ExpressionEvaluator.validate_syntax("min(5)")
      end

      expect_raises(ExpressionEvaluator::SyntaxError) do
        ExpressionEvaluator.validate_syntax("ceil(1, 2)")
      end
    end
  end
end
