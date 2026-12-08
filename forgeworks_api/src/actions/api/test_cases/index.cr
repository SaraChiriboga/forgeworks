class Api::TestCases::Index < ApiAction
  include Api::Auth::RequireAuthToken
  before require_workshop

  get "/api/product_versions/:version_id/test_cases" do
    version = ProductVersionQuery.new.id(version_id.to_i64).preload_product.first?
    if version.nil? || version.product.workshop_id != current_workshop.id
      return json({error: "Versión no encontrada"}, status: 404)
    end

    cases = TestCaseQuery.new.product_version_id(version.id).id.desc_order.results
    json({
      test_cases: cases.map do |tc|
        {
          id:                      tc.id,
          product_version_id:      tc.product_version_id,
          name:                    tc.name,
          inputs_json:             tc.inputs_json,
          resource_overrides_json: tc.resource_overrides_json,
        }
      end,
    })
  end
end
