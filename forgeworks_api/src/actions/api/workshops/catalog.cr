class Api::Workshops::Catalog < ApiAction
  get "/api/workshops/:workshop_id/catalog" do
    workshop = WorkshopQuery.new.id(workshop_id.to_i64).first?
    unless workshop
      return json({ message: "Taller no encontrado" }, status: 404)
    end

    items = CatalogService.list_published(
      workshop_id: workshop.id,
      category: params.get?(:category),
      query_text: params.get?(:q)
    )

    json({
      workshop: {
        id:          workshop.id,
        name:        workshop.name,
        category:    workshop.category,
        location:    workshop.location,
        description: workshop.description,
      },
      products: items,
    })
  end
end
