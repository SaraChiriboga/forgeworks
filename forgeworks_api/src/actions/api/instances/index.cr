class Api::Instances::Index < ApiAction
  get "/api/instances" do
    workshop_id = current_user.workshop_id
    unless workshop_id
      return json({ message: "Solo los usuarios de un taller pueden consultar las instancias del taller." }, status: 403)
    end

    query = InstanceQuery.new
      .workshop_id(workshop_id)
      .preload_client
      .preload_product_version(ProductVersionQuery.new.preload_product)
      .preload_quotes
      .updated_at.desc_order

    if status_filter = params.get?(:status)
      unless status_filter.strip.empty?
        query = query.status(status_filter.strip)
      end
    end

    instances = query.results

    if product_filter = params.get?(:product_id).try(&.to_i64?)
      instances = instances.select { |inst| inst.product_version.product_id == product_filter }
    end

    data = instances.map do |inst|
      latest_quote = inst.quotes.max_by?(&.created_at)
      {
        id:                    inst.id,
        status:                inst.status,
        current_node_id:       inst.current_node_id,
        estimated_price_cents: inst.estimated_price_cents,
        estimated_days:        inst.estimated_days,
        product_id:            inst.product_version.product_id,
        product_name:          inst.product_version.product.name,
        version_number:        inst.product_version.version_number,
        client_id:             inst.client_id,
        client_name:           inst.client.name,
        client_email:          inst.client.email,
        quote_status:          latest_quote.try(&.response_status),
        created_at:            inst.created_at,
        updated_at:            inst.updated_at,
      }
    end

    json({ instances: data })
  end
end
