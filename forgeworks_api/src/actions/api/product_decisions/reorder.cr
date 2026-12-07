class Api::ProductDecisions::Reorder < ApiAction
  before require_workshop

  put "/api/product_versions/:product_version_id/decisions/reorder" do
    version = ProductVersionQuery.new.id(product_version_id).first?
    unless version && ProductQuery.new.id(version.product_id).workshop_id(current_workshop.id).any?
      return json({message: "versión de producto no encontrada o no pertenece a tu taller"}, status: 404)
    end

    unless version.draft?
      return json({message: "no se pueden reordenar decisiones en una versión publicada"}, status: 422)
    end

    ordered_ids = params.from_json["ordered_ids"]?.try(&.as_a?).try(&.compact_map(&.as_i64?))
    unless ordered_ids && !ordered_ids.empty?
      return json({message: "debes enviar un arreglo 'ordered_ids' con los IDs de las decisiones"}, status: 422)
    end

    AppDatabase.transaction do
      ordered_ids.each_with_index do |dec_id, idx|
        if decision = ProductDecisionQuery.new.id(dec_id).product_version_id(version.id).first?
          SaveProductDecision.update!(decision, sort_order: idx.to_i32)
        end
      end
    end

    decisions = ProductDecisionQuery.new
      .product_version_id(version.id)
      .sort_order.asc_order
      .id.asc_order

    json ProductDecisionSerializer.for_collection(decisions)
  end
end
