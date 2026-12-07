class Api::ProductResourceConsumptions::Index < ApiAction
  before require_workshop

  get "/api/product_versions/:product_version_id/resource_consumptions" do
    version = ProductVersionQuery.new.id(product_version_id).first?
    unless version && ProductQuery.new.id(version.product_id).workshop_id(current_workshop.id).any?
      return json({message: "versión de producto no encontrada o no pertenece a tu taller"}, status: 404)
    end

    consumptions = ProductResourceConsumptionQuery.new
      .product_version_id(version.id)
      .id.asc_order
      .results

    resource_ids = consumptions.map(&.resource_id).uniq
    resources_by_id = Hash(Int64, Resource).new
    unless resource_ids.empty?
      ResourceQuery.new.id.in(resource_ids).each do |res|
        resources_by_id[res.id] = res
      end
    end

    rendered = consumptions.map do |c|
      ProductResourceConsumptionSerializer.new(c, resources_by_id[c.resource_id]?).render
    end

    json rendered
  end
end
