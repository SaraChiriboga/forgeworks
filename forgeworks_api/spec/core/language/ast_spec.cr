require "../../spec_helper"

describe Core::Language::Condition do
  it "serializes and deserializes Nivel 1 through Nivel 5 ASTs (round-trip JSON)" do
    ast = Core::Language::Group.new(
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
            Core::Language::Comparison.new(
              left: Core::Language::Ref.new("v", "horas_total"),
              operator: ">",
              right: Core::Language::IfExpr.new(
                condition: Core::Language::Comparison.new(
                  left: Core::Language::Ref.new("d", "acabado"),
                  operator: "=",
                  right: Core::Language::Literal.new(JSON::Any.new("manual"))
                ),
                then_expr: Core::Language::Literal.new(JSON::Any.new(8.0)),
                else_expr: Core::Language::Literal.new(JSON::Any.new(12.0))
              )
            ).as(Core::Language::Condition),
          ]
        ).as(Core::Language::Condition),
      ]
    )

    json = ast.to_json
    parsed = Core::Language::Condition.from_json(json)
    parsed.to_json.should eq(json)

    validation = Core::Language::AstValidator.validate(parsed)
    validation.valid?.should be_true
    validation.max_depth.should be <= 10
    validation.node_count.should be <= 200
  end

  it "rejects trees deeper than 10 levels" do
    node : Core::Language::Condition = Core::Language::Comparison.new(
      left: Core::Language::Ref.new("d", "x"),
      operator: "=",
      right: Core::Language::Literal.new(JSON::Any.new(1_i64))
    )
    10.times do
      node = Core::Language::Negation.new(node)
    end

    result = Core::Language::AstValidator.validate(node)
    result.valid?.should be_false
    result.errors.any?(&.includes?("profundidad")).should be_true
  end

  it "rejects trees exceeding 200 nodes" do
    children = [] of Core::Language::Condition
    70.times do |i|
      children << Core::Language::Comparison.new(
        left: Core::Language::Ref.new("d", "campo_#{i}"),
        operator: "=",
        right: Core::Language::Literal.new(JSON::Any.new(i.to_i64))
      )
    end
    root = Core::Language::Group.new("y", children)

    result = Core::Language::AstValidator.validate(root)
    result.valid?.should be_false
    result.node_count.should be > 200
    result.errors.any?(&.includes?("nodos")).should be_true
  end

  it "extracts all d.*, v.*, r.*, c.* and consumo() references" do
    ast = Core::Language::Group.new(
      operator: "y",
      children: [
        Core::Language::Comparison.new(
          left: Core::Language::Ref.new("d", "ocasion", "etiquetas"),
          operator: "contiene",
          right: Core::Language::Literal.new(JSON::Any.new("boda"))
        ).as(Core::Language::Condition),
        Core::Language::Comparison.new(
          left: Core::Language::Ref.new("r", "rosas", "disponible"),
          operator: "<",
          right: Core::Language::Call.new("consumo", [Core::Language::Literal.new(JSON::Any.new("rosas")).as(Core::Language::Expression)])
        ).as(Core::Language::Condition),
        Core::Language::Comparison.new(
          left: Core::Language::Ref.new("v", "subtotal"),
          operator: ">=",
          right: Core::Language::Ref.new("c", "total_cents")
        ).as(Core::Language::Condition),
      ]
    )

    refs = Core::Language::AstReferenceExtractor.extract(ast)
    refs.decisions.should eq(Set{"ocasion"})
    refs.resources.should eq(Set{"rosas"})
    refs.variables.should eq(Set{"subtotal"})
    refs.quotes.should eq(Set{"total_cents"})
  end
end
