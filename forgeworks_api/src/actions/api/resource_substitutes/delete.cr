class Api::ResourceSubstitutes::Delete < ApiAction
  before require_workshop

  delete "/api/resource_substitutes/:id" do
    rel = ResourceSubstituteQuery.new.id(id).first?
    if rel
      # verificar pertenencia al taller
      padre = ResourceQuery.new.id(rel.resource_id).workshop_id(current_workshop.id).first?
      if padre
        rel.delete
        json({ message: "sustituto desvinculado exitosamente" })
      else
        json({ message: "acceso no autorizado" }, status: 403)
      end
    else
      json({ message: "sustituto no encontrado" }, status: 404)
    end
  end
end