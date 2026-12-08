class Api::Simulator::Sweep < ApiAction
  include Api::Auth::RequireAuthToken
  before require_workshop

  post "/api/product_versions/:version_id/sweep" do
    version = ProductVersionQuery.new.id(version_id.to_i64).preload_product.first?
    if version.nil? || version.product.workshop_id != current_workshop.id
      return json({error: "Versión no encontrada"}, status: 404)
    end

    body = params.from_json
    base_inputs = {} of String => JSON::Any
    if raw_inputs = body["inputs"]?.try(&.as_h?)
      raw_inputs.each { |k, v| base_inputs[k] = v }
    end

    overrides = {} of String => Float64
    if raw_ov = body["resource_overrides"]?.try(&.as_h?)
      raw_ov.each do |k, v|
        if f = v.as_f? || v.as_i?.try(&.to_f64)
          overrides[k] = f
        end
      end
    end

    report = CombinationSweepService.run(version.id, base_inputs, overrides)
    json(report)
  end
end
