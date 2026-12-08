class Api::Flows::Index < ApiAction
  get "/api/flows" do
    scope = params.get?(:scope)

    query = InstanceQuery.new
      .preload_workshop
      .preload_product_version(ProductVersionQuery.new.preload_product)
      .updated_at.desc_order

    if scope == "workshop" && (wid = current_user.workshop_id)
      query = query.workshop_id(wid)
    else
      query = query.client_id(current_user.id)
    end

    items = query.results.map do |inst|
      ver = inst.product_version
      prod = ver.product
      {
        id:                    inst.id,
        workshop_id:           inst.workshop_id,
        workshop_name:         inst.workshop.name,
        product_id:            prod.id,
        product_name:          prod.name,
        product_code:          prod.code,
        product_version_id:    ver.id,
        version_number:        ver.version_number,
        current_node_id:       inst.current_node_id,
        status:                inst.status,
        estimated_price_cents: inst.estimated_price_cents,
        estimated_days:        inst.estimated_days,
        created_at:            inst.created_at,
        updated_at:            inst.updated_at,
      }
    end

    json({ flows: items })
  end
end
