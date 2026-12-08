class Api::ProductVersions::Clone < ApiAction
  include Api::Auth::RequireAuthToken
  before require_workshop

  post "/api/products/:product_id/versions/clone" do
    product = ProductQuery.new.id(product_id.to_i64).workshop_id(current_workshop.id).first?
    if product.nil?
      return json({error: "Producto no encontrado"}, status: 404)
    end

    body = params.from_json rescue JSON::Any.new({} of String => JSON::Any)
    source_id = body["source_version_id"]?.try(&.as_i64?)
    cloned = VersionPublisher.clone_to_draft(product.id, source_id)

    json({
      version: {
        id:             cloned.id,
        product_id:     cloned.product_id,
        version_number: cloned.version_number,
        status:         cloned.status,
        sha_hash:       cloned.sha_hash,
        published_at:   cloned.published_at,
      },
    }, status: 201)
  end
end
