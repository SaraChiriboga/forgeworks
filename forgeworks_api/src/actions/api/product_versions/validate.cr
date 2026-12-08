class Api::ProductVersions::Validate < ApiAction
  include Api::Auth::RequireAuthToken
  before require_workshop

  get "/api/product_versions/:version_id/validate" do
    version = ProductVersionQuery.new.id(version_id.to_i64).preload_product.first?
    if version.nil? || version.product.workshop_id != current_workshop.id
      return json({error: "Versión no encontrada"}, status: 404)
    end

    report = PublicationValidator.validate(version.id)
    json(report)
  end
end
