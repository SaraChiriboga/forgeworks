class ResourceSubstitute < BaseModel
  table do
    column factor : Float64

    belongs_to resource : Resource
    belongs_to substitute : Resource
  end
end

