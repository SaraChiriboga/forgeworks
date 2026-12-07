require "../../spec_helper"

describe Core::Language::Evaluator do
  it "evaluates Nivel 1 simple comparison (carpinteria)" do
    ctx = Core::Language::EvaluationContext.new(
      decisions: {"largo_m" => JSON::Any.new(2.5)}
    )
    cond = Core::Language::Comparison.new(
      left: Core::Language::Ref.new("d", "largo_m"),
      operator: ">",
      right: Core::Language::Literal.new(JSON::Any.new(2.0))
    )

    res, trace = Core::Language::Evaluator.evaluate(cond, ctx)
    res.should be_true
    trace.depth.should eq(1)
    trace.error.should be_nil
  end

  it "evaluates Nivel 2 logical group with negation (arreglos florales)" do
    ctx = Core::Language::EvaluationContext.new(
      decisions: {"tamano" => JSON::Any.new("grande")},
      decision_tags: {"ocasion" => ["boda", "formal"]}
    )
    cond = Core::Language::Group.new(
      operator: "y",
      children: [
        Core::Language::Comparison.new(
          left: Core::Language::Ref.new("d", "ocasion", "etiquetas"),
          operator: "contiene",
          right: Core::Language::Literal.new(JSON::Any.new("boda"))
        ).as(Core::Language::Condition),
        Core::Language::Negation.new(
          Core::Language::Comparison.new(
            left: Core::Language::Ref.new("d", "tamano"),
            operator: "=",
            right: Core::Language::Literal.new(JSON::Any.new("pequeno"))
          )
        ).as(Core::Language::Condition),
      ]
    )

    res, trace = Core::Language::Evaluator.evaluate(cond, ctx)
    res.should be_true
    trace.children.size.should eq(2)
  end

  it "evaluates Nivel 3 nested groups with resources and consumo() (carpinteria)" do
    ctx = Core::Language::EvaluationContext.new(
      decisions: {"largo_m" => JSON::Any.new(2.4), "acabado" => JSON::Any.new("manual")},
      variables: {"horas_total" => 10.0},
      resources_available: {"roble" => 5.0},
      resources_free: {"horas_taller" => 6.0},
      resource_consumptions: {"roble" => 4.0}
    )
    cond = Core::Language::Group.new(
      operator: "y",
      children: [
        Core::Language::Comparison.new(
          left: Core::Language::Ref.new("d", "largo_m"),
          operator: ">",
          right: Core::Language::Literal.new(JSON::Any.new(2.0))
        ).as(Core::Language::Condition),
        Core::Language::Group.new(
          operator: "o",
          children: [
            Core::Language::Comparison.new(
              left: Core::Language::Ref.new("r", "roble", "disponible"),
              operator: "<",
              right: Core::Language::Call.new("consumo", [Core::Language::Literal.new(JSON::Any.new("roble")).as(Core::Language::Expression)])
            ).as(Core::Language::Condition),
            Core::Language::Group.new(
              operator: "y",
              children: [
                Core::Language::Comparison.new(
                  left: Core::Language::Ref.new("d", "acabado"),
                  operator: "=",
                  right: Core::Language::Literal.new(JSON::Any.new("manual"))
                ).as(Core::Language::Condition),
                Core::Language::Comparison.new(
                  left: Core::Language::Ref.new("r", "horas_taller", "libre"),
                  operator: "<",
                  right: Core::Language::Ref.new("v", "horas_total")
                ).as(Core::Language::Condition),
              ]
            ).as(Core::Language::Condition),
          ]
        ).as(Core::Language::Condition),
      ]
    )

    res, trace = Core::Language::Evaluator.evaluate(cond, ctx)
    res.should be_true
    trace.node_type.should eq("group")
    trace.children[1].children[1].result.as_bool.should be_true
  end

  it "evaluates Nivel 4 & 5 mutually recursive if() inside operands (crochet)" do
    ctx = Core::Language::EvaluationContext.new(
      decisions: {"hilo" => JSON::Any.new("algodon_premium"), "talla" => JSON::Any.new("L")},
      variables: {"gramos_hilo" => 450.0}
    )

    # v.gramos_hilo > si(d.hilo = "algodon_premium", si(d.talla = "L", 400, 300), 500)
    cond = Core::Language::Comparison.new(
      left: Core::Language::Ref.new("v", "gramos_hilo"),
      operator: ">",
      right: Core::Language::IfExpr.new(
        condition: Core::Language::Comparison.new(
          left: Core::Language::Ref.new("d", "hilo"),
          operator: "=",
          right: Core::Language::Literal.new(JSON::Any.new("algodon_premium"))
        ),
        then_expr: Core::Language::IfExpr.new(
          condition: Core::Language::Comparison.new(
            left: Core::Language::Ref.new("d", "talla"),
            operator: "=",
            right: Core::Language::Literal.new(JSON::Any.new("L"))
          ),
          then_expr: Core::Language::Literal.new(JSON::Any.new(400.0)),
          else_expr: Core::Language::Literal.new(JSON::Any.new(300.0))
        ),
        else_expr: Core::Language::Literal.new(JSON::Any.new(500.0))
      )
    )

    res, trace = Core::Language::Evaluator.evaluate(cond, ctx)
    res.should be_true
    trace.children[1].branch_taken.should eq("then")
    trace.children[1].result.as_f.should eq(400.0)
  end

  it "handles division by zero and missing references safely without crashing" do
    ctx = Core::Language::EvaluationContext.new(
      decisions: {"a" => JSON::Any.new(10.0), "b" => JSON::Any.new(0.0)}
    )
    div_zero = Core::Language::Comparison.new(
      left: Core::Language::Arithmetic.new(
        left: Core::Language::Ref.new("d", "a"),
        operator: "/",
        right: Core::Language::Ref.new("d", "b")
      ),
      operator: ">",
      right: Core::Language::Literal.new(JSON::Any.new(1.0))
    )

    res, trace = Core::Language::Evaluator.evaluate(div_zero, ctx)
    res.should be_false
    trace.error.should eq("División por cero")

    missing = Core::Language::Comparison.new(
      left: Core::Language::Ref.new("d", "inexistente"),
      operator: "=",
      right: Core::Language::Literal.new(JSON::Any.new(1_i64))
    )
    res2, trace2 = Core::Language::Evaluator.evaluate(missing, ctx)
    res2.should be_false
    trace2.error.not_nil!.includes?("d.inexistente").should be_true
  end
end
