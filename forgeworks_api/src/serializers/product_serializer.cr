class ProductSerializer < BaseSerializer
  def initialize(@product : Product)
  end

  def render
    versions = @product.product_versions.sort_by(&.version_number).reverse
    latest = versions.first?

    {
      id:               @product.id,
      workshop_id:      @product.workshop_id,
      name:             @product.name,
      code:             @product.code,
      category:         @product.category,
      description:      @product.description,
      base_price_cents: @product.base_price_cents,
      is_active:        @product.is_active,
      status:           latest.try(&.status) || "draft",
      versions_count:   versions.size,
      versions:         versions.map do |v|
        {
          id:             v.id,
          version_number: v.version_number,
          status:         v.status,
          sha_hash:       v.sha_hash,
          created_at:     v.created_at,
        }
      end,
      created_at: @product.created_at,
      updated_at: @product.updated_at,
    }
  end
end