class Api::Catalog::Index < ApiAction
  get "/api/catalog/products" do
    wid = params.get?(:workshop_id).try(&.to_i64?)
    cat = params.get?(:category)
    q = params.get?(:q)

    items = CatalogService.list_published(
      workshop_id: wid,
      category: cat,
      query_text: q
    )

    json({ products: items })
  end
end
