# endpoint para actualizar datos de un taller
class Api::Workshops::Update < ApiAction
  before require_workshop

  put "/api/workshops/:workshop_id" do
    parsed_id = workshop_id.to_i64?
    # verificar que solo el admin de su propio taller pueda editarlo
    if parsed_id.nil? || current_user.workshop_id != parsed_id || !current_user.admin?
      json({ message: "no tienes permiso para editar este taller" }, status: 403)
    else
      workshop = WorkshopQuery.new.id(parsed_id).first?
      if workshop.nil?
        json({ message: "taller no encontrado" }, status: 404)
      else
        SaveWorkshop.update(workshop, params) do |operation, updated_workshop|
          if updated_workshop
            json WorkshopSerializer.new(updated_workshop)
          else
            json({ message: "error de validacion al actualizar taller", errors: operation.errors }, status: 422)
          end
        end
      end
    end
  end
end

