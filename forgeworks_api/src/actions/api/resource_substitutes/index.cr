class Api::ResourceSubstitutes::Index < ApiAction
  before require_workshop

  get "/api/resources/:resource_id/substitutes" do
    res = ResourceQuery.new.id(resource_id).workshop_id(current_workshop.id).first?
    if res
      substitutes = ResourceSubstituteQuery.new.resource_id(res.id).created_at.asc_order
      json ResourceSubstituteSerializer.for_collection(substitutes)
    else
      json({ message: "recurso no encontrado en tu taller" }, status: 404)
    end
  end
end