class ResourceSubstituteSerializer < BaseSerializer
  def initialize(@substitute_rel : ResourceSubstitute)
  end

  def render
    sustituto = ResourceQuery.new.id(@substitute_rel.substitute_id).first?

    {
      id: @substitute_rel.id,
      resource_id: @substitute_rel.resource_id,
      substitute_id: @substitute_rel.substitute_id,
      substitute_name: sustituto.try(&.name) || "Desconocido",
      substitute_internal_name: sustituto.try(&.internal_name) || "",
      substitute_unit: sustituto.try(&.unit) || "",
      factor: @substitute_rel.factor,
      created_at: @substitute_rel.created_at.to_s("%Y-%m-%d %H:%M:%S")
    }
  end
end