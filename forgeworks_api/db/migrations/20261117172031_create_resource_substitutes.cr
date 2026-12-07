class CreateResourceSubstitutes::V20261117172031 < Avram::Migrator::Migration::V1
  def migrate
    create table_for(ResourceSubstitute) do
      primary_key id : Int64
      add_timestamps

      # Clave foránea al recurso principal
      add_belongs_to resource : Resource, on_delete: :cascade

      # Clave foránea al recurso alternativo (apuntando a la tabla :resources)
      add_belongs_to substitute : Resource, on_delete: :cascade, references: :resources

      # Factor multiplicador
      add factor : Float64
    end

    # Evitar duplicar la misma pareja en el mismo recurso
    create_index table_for(ResourceSubstitute), [:resource_id, :substitute_id], unique: true
  end

  def rollback
    drop table_for(ResourceSubstitute)
  end
end