require "../spec_helper"

describe DependencyGraphResolver do
  describe ".extract_tokens" do
    it "extrae decisiones d.* y variables v.* sin duplicados" do
      tokens = DependencyGraphResolver.extract_tokens(
        "(d.largo_m * d.ancho_m) + v.merma + v.merma * 0.15 + d.largo_m"
      )

      tokens.decisions.should eq(["largo_m", "ancho_m"])
      tokens.variables.should eq(["merma"])
      tokens.forbidden.should be_empty
    end

    it "no confunde decimales ni identificadores con prefijos d. o v." do
      tokens = DependencyGraphResolver.extract_tokens("1.5 * d.alto + mi_v.ignorado + 2.75")

      tokens.decisions.should eq(["alto"])
      tokens.variables.should be_empty
      tokens.forbidden.should be_empty
    end

    it "detecta referencias prohibidas c.precio y otras c.*" do
      tokens = DependencyGraphResolver.extract_tokens("v.area * 2 + c.precio * 0.1")

      tokens.forbidden.should eq(["c.precio"])
    end
  end

  describe ".resolve" do
    it "resuelve un grafo vacio correctamente" do
      res = DependencyGraphResolver.resolve({} of String => String)

      res.order.should be_empty
      res.eval_orders.should be_empty
    end

    it "resuelve un grafo lineal en orden topologico correcto" do
      vars = {
        "costo_base" => "v.volumen * 40",
        "volumen"    => "v.area * d.espesor_m",
        "area"       => "d.largo_m * d.ancho_m",
      }

      res = DependencyGraphResolver.resolve(vars)

      res.order.should eq(["area", "volumen", "costo_base"])
      res.eval_orders.should eq({"area" => 0, "volumen" => 1, "costo_base" => 2})
      res.decision_refs["area"].should eq(["largo_m", "ancho_m"])
      res.dependencies["volumen"].should eq(["area"])
    end

    it "resuelve un grafo en diamante respetando todas las dependencias" do
      vars = {
        "total"  => "v.barniz + v.lija",
        "barniz" => "v.area * 0.25",
        "lija"   => "v.area * 0.5",
        "area"   => "d.largo * d.ancho",
      }

      res = DependencyGraphResolver.resolve(vars)

      res.order.first.should eq("area")
      res.order.last.should eq("total")
      res.eval_orders["area"].should be < res.eval_orders["barniz"]
      res.eval_orders["area"].should be < res.eval_orders["lija"]
      res.eval_orders["barniz"].should be < res.eval_orders["total"]
      res.eval_orders["lija"].should be < res.eval_orders["total"]
    end

    it "soporta referencias repetidas a la misma variable en una expresion" do
      vars = {
        "base"  => "d.largo * 2",
        "doble" => "v.base + v.base * 0.5",
      }

      res = DependencyGraphResolver.resolve(vars)

      res.order.should eq(["base", "doble"])
    end

    it "detecta un ciclo directo (autorreferencia)" do
      vars = {
        "a" => "v.a + 1",
      }

      expect_raises(DependencyGraphResolver::CyclicDependencyError, /v\.a -> v\.a/) do
        DependencyGraphResolver.resolve(vars)
      end
    end

    it "detecta un ciclo indirecto de dos variables" do
      vars = {
        "a" => "v.b + 10",
        "b" => "v.a * 2",
      }

      expect_raises(DependencyGraphResolver::CyclicDependencyError, /v\.a -> v\.b -> v\.a/) do
        DependencyGraphResolver.resolve(vars)
      end
    end

    it "detecta un ciclo de tres variables mezclado con nodos validos" do
      vars = {
        "ok" => "d.largo * 2",
        "x"  => "v.y + v.ok",
        "y"  => "v.z + 1",
        "z"  => "v.x + 1",
      }

      expect_raises(DependencyGraphResolver::CyclicDependencyError, /Dependencia circular detectada/) do
        DependencyGraphResolver.resolve(vars)
      end
    end

    it "rechaza referencias a c.precio" do
      vars = {
        "margen" => "c.precio * 0.2",
      }

      expect_raises(DependencyGraphResolver::ForbiddenReferenceError, /c\.precio/) do
        DependencyGraphResolver.resolve(vars)
      end
    end

    it "rechaza referencias a variables inexistentes en modo estricto" do
      vars = {
        "volumen" => "v.area_inexistente * d.alto",
      }

      expect_raises(DependencyGraphResolver::UnknownVariableError, /v\.area_inexistente/) do
        DependencyGraphResolver.resolve(vars)
      end
    end
  end
end
