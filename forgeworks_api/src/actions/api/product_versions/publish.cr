class Api::ProductVersions::Publish < ApiAction
  include Api::Auth::RequireAuthToken
  before require_workshop

  post "/api/product_versions/:version_id/publish" do
    version = ProductVersionQuery.new.id(version_id.to_i64).preload_product.first?
    if version.nil? || version.product.workshop_id != current_workshop.id
      return json({error: "Versión no encontrada"}, status: 404)
    end

    unless version.draft?
      return json({error: "Esta versión ya fue publicada"}, status: 422)
    end

    result = VersionPublisher.publish(version.id)
    if result.published
      json(result, status: 200)
    else
      json(result, status: 422)
    end
  end
end
