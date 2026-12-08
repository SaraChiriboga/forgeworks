require "json"

class CatalogService
  struct CatalogProductItem
    include JSON::Serializable

    getter id : Int64
    getter workshop_id : Int64
    getter workshop_name : String
    getter workshop_category : String
    getter workshop_location : String
    getter name : String
    getter code : String
    getter category : String
    getter description : String?
    getter published_version_id : Int64
    getter version_number : Int32
    getter published_at : Time?
    getter from_price_cents : Int64
    getter estimated_days : Int32
    getter decisions_count : Int32

    def initialize(
      @id : Int64,
      @workshop_id : Int64,
      @workshop_name : String,
      @workshop_category : String,
      @workshop_location : String,
      @name : String,
      @code : String,
      @category : String,
      @description : String?,
      @published_version_id : Int64,
      @version_number : Int32,
      @published_at : Time?,
      @from_price_cents : Int64,
      @estimated_days : Int32,
      @decisions_count : Int32,
    )
    end
  end

  def self.list_published(
    workshop_id : Int64? = nil,
    category : String? = nil,
    query_text : String? = nil,
  ) : Array(CatalogProductItem)
    q = ProductQuery.new
      .is_active(true)
      .published_version_id.is_not_nil
      .preload_workshop
      .created_at.desc_order

    if wid = workshop_id
      q = q.workshop_id(wid)
    end

    if cat = category
      trimmed = cat.strip
      q = q.category.ilike(trimmed) unless trimmed.empty?
    end

    products = q.results

    if qt = query_text
      needle = qt.strip.downcase
      unless needle.empty?
        products = products.select do |p|
          p.name.downcase.includes?(needle) ||
            (p.description || "").downcase.includes?(needle) ||
            p.category.downcase.includes?(needle) ||
            p.workshop.name.downcase.includes?(needle)
        end
      end
    end

    return [] of CatalogProductItem if products.empty?

    version_ids = products.compact_map(&.published_version_id)
    versions_by_id = {} of Int64 => ProductVersion
    ProductVersionQuery.new.id.in(version_ids).status("published").results.each do |v|
      versions_by_id[v.id] = v
    end

    workshop_ids = products.map(&.workshop_id).uniq
    resources_by_workshop = Hash(Int64, Array(Resource)).new { |h, k| h[k] = [] of Resource }
    ResourceQuery.new.workshop_id.in(workshop_ids).preload_resource_lots.results.each do |r|
      resources_by_workshop[r.workshop_id] << r
    end

    items = [] of CatalogProductItem
    products.each do |prod|
      pub_id = prod.published_version_id
      next unless pub_id
      version = versions_by_id[pub_id]?
      next unless version && version.schema_snapshot

      from_price = prod.base_price_cents
      est_days = 1
      decisions_count = 0

      begin
        snapshot = SnapshotLoader.load(version)
        decisions_count = snapshot.decisions.size
        default_answers = build_min_answers(snapshot)
        eval_out = SnapshotEvaluator.evaluate(snapshot, default_answers, resources_by_workshop[prod.workshop_id])
        if eval_out.cost.piso_cents > 0
          from_price = eval_out.cost.piso_cents
        elsif eval_out.cost.objetivo_cents > 0
          from_price = eval_out.cost.objetivo_cents
        end
        est_days = eval_out.lead_time.estimated_days
      rescue
      end

      items << CatalogProductItem.new(
        id: prod.id,
        workshop_id: prod.workshop_id,
        workshop_name: prod.workshop.name,
        workshop_category: prod.workshop.category,
        workshop_location: prod.workshop.location,
        name: prod.name,
        code: prod.code,
        category: prod.category,
        description: prod.description,
        published_version_id: version.id,
        version_number: version.version_number,
        published_at: version.published_at,
        from_price_cents: from_price,
        estimated_days: est_days,
        decisions_count: decisions_count
      )
    end

    items
  end

  # Construye respuestas mínimas de referencia (ej. valor `min` para números, primera opción para opciones)
  # para estimar el precio "Desde $" y el plazo base del catálogo.
  private def self.build_min_answers(snapshot : SnapshotLoader::LoadedSnapshot) : Hash(String, JSON::Any)
    answers = {} of String => JSON::Any
    snapshot.decisions.each do |dec|
      case dec.decision_type
      when "numero"
        min_v = dec.validation_rules.try(&.as_h?).try { |h| h["min"]? }.try { |v| AnswerValidator.parse_number(v) } || 1.0
        answers[dec.key] = JSON::Any.new(min_v)
      when "opciones"
        if first_opt = dec.parsed_options.first?
          answers[dec.key] = JSON::Any.new(first_opt.clave)
        end
      end
    end
    answers
  end
end
