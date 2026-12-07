class Api::ProductDecisions::Delete < ApiAction
  before require_workshop

  delete "/api/product_decisions/:decision_id" do
    decision = ProductDecisionQuery.new.id(decision_id).first?
    unless decision
      return json({message: "decisión no encontrada"}, status: 404)
    end

    version = ProductVersionQuery.new.id(decision.product_version_id).first?
    unless version && ProductQuery.new.id(version.product_id).workshop_id(current_workshop.id).any?
      return json({message: "decisión no encontrada o no pertenece a tu taller"}, status: 404)
    end

    unless version.draft?
      return json({message: "no se pueden eliminar decisiones en una versión publicada"}, status: 422)
    end

    DeleteProductDecision.delete!(decision)
    json({message: "decisión eliminada correctamente"})
  end
end
