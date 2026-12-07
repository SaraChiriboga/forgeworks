class Api::Rules::EvaluatePreview < ApiAction
  before require_workshop

  post "/api/product_versions/:version_id/rules/evaluate_preview" do
    version = ProductVersionQuery.new.id(version_id.to_i64).first?
    unless version && ProductQuery.new.id(version.product_id).workshop_id(current_workshop.id).any?
      return json({error: "Versión de producto no encontrada"}, status: 404)
    end

    body = params.from_json
    cond_json = body["condition_json"]?
    return json({error: "condition_json es requerido"}, status: 422) if cond_json.nil?

    begin
      condition = Core::Language::Condition.from_json(cond_json.to_json)
    rescue ex
      return json({error: "AST inválido: #{ex.message}"}, status: 422)
    end

    validation = Core::Language::AstValidator.validate(condition)
    unless validation.valid?
      return json({error: validation.errors.join("; ")}, status: 422)
    end

    ctx_json = body["context"]?.try(&.as_h?) || {} of String => JSON::Any

    decisions = ctx_json["decisions"]?.try(&.as_h?) || {} of String => JSON::Any
    decision_tags = {} of String => Array(String)
    if tags_h = ctx_json["decision_tags"]?.try(&.as_h?)
      tags_h.each do |k, v|
        if arr = v.as_a?
          decision_tags[k] = arr.compact_map(&.as_s?)
        end
      end
    end

    variables = parse_float_hash(ctx_json["variables"]?)
    resources_available = parse_float_hash(ctx_json["resources_available"]?)
    resources_free = parse_float_hash(ctx_json["resources_free"]?)
    resource_consumptions = parse_float_hash(ctx_json["resource_consumptions"]?)
    quotes = ctx_json["quotes"]?.try(&.as_h?) || {} of String => JSON::Any

    context = Core::Language::EvaluationContext.new(
      decisions: decisions,
      decision_tags: decision_tags,
      variables: variables,
      resources_available: resources_available,
      resources_free: resources_free,
      resource_consumptions: resource_consumptions,
      quotes: quotes
    )

    result, trace = Core::Language::Evaluator.evaluate(condition, context)
    json({result: result, trace: JSON.parse(trace.to_json)})
  end

  private def parse_float_hash(val : JSON::Any?) : Hash(String, Float64)
    result = {} of String => Float64
    return result if val.nil?
    if h = val.as_h?
      h.each do |k, v|
        if f = v.as_f?
          result[k] = f
        elsif i = v.as_i64?
          result[k] = i.to_f64
        end
      end
    end
    result
  end
end
