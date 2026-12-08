class Api::TestCases::Delete < ApiAction
  include Api::Auth::RequireAuthToken
  before require_workshop

  delete "/api/test_cases/:test_case_id" do
    tc = TestCaseQuery.new.id(test_case_id.to_i64).preload_product_version.first?
    if tc.nil?
      return json({error: "Escenario no encontrado"}, status: 404)
    end
    product = ProductQuery.new.id(tc.product_version.product_id).first
    if product.workshop_id != current_workshop.id
      return json({error: "Escenario no encontrado"}, status: 404)
    end

    tc.delete
    json({deleted: true})
  end
end
