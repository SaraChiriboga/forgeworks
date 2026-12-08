class Api::TestCases::Create < ApiAction
  include Api::Auth::RequireAuthToken
  before require_workshop

  post "/api/product_versions/:version_id/test_cases" do
    version = ProductVersionQuery.new.id(version_id.to_i64).preload_product.first?
    if version.nil? || version.product.workshop_id != current_workshop.id
      return json({error: "Versión no encontrada"}, status: 404)
    end

    body = params.from_json
    name = body["name"]?.try(&.as_s?) || "Escenario"
    inputs = body["inputs_json"]? || JSON::Any.new({} of String => JSON::Any)
    overrides = body["resource_overrides_json"]? || JSON::Any.new({} of String => JSON::Any)

    SaveTestCase.create(
      product_version_id: version.id,
      name: name,
      inputs_json: inputs,
      resource_overrides_json: overrides
    ) do |op, tc|
      if op.saved? && tc
        json({
          test_case: {
            id:                      tc.id,
            product_version_id:      tc.product_version_id,
            name:                    tc.name,
            inputs_json:             tc.inputs_json,
            resource_overrides_json: tc.resource_overrides_json,
          },
        }, status: 201)
      else
        json({error: "No se pudo guardar el escenario", details: op.errors}, status: 422)
      end
    end
  end
end
