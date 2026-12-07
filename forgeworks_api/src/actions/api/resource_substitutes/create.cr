class Api::ResourceSubstitutes::Create < ApiAction
  before require_workshop

  post "/api/resources/:resource_id/substitutes" do
    res = ResourceQuery.new.id(resource_id).workshop_id(current_workshop.id).first?
    sub_id = params.get?(:substitute_id).try(&.to_i64)

    unless res && sub_id
      json({ message: "datos de recurso o sustituto invalidos" }, status: 422)
    else
      SaveResourceSubstitute.create(params, resource_id: res.id, substitute_id: sub_id) do |op, record|
        if record
          json ResourceSubstituteSerializer.new(record), status: 201
        else
          json({ message: "error de validacion", errors: op.errors }, status: 422)
        end
      end
    end
  end
end