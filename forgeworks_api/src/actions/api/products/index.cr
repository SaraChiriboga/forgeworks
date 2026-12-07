class Api::Products::Index < ApiAction
  before require_workshop
  param include_inactive : String?

  get "/api/products" do
    query = ProductQuery.new
      .workshop_id(current_workshop.id)
      .preload_product_versions
      .created_at.desc_order

    unless include_inactive == "true"
      query = query.is_active(true)
    end

    params.get?(:category).try do |cat|
      query = query.category.ilike(cat.strip) unless cat.strip.empty?
    end

    json ProductSerializer.for_collection(query)
  end
end
