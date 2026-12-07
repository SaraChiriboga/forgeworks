class CreateProductResourceConsumptions::V20261207224800 < Avram::Migrator::Migration::V1
  def migrate
    create table_for(ProductResourceConsumption) do
      primary_key id : Int64
      add_timestamps

      add_belongs_to product_version : ProductVersion, on_delete: :cascade
      add_belongs_to resource : Resource, on_delete: :restrict
      add expression : String
      add description : String?
    end

    create_index table_for(ProductResourceConsumption), [:product_version_id, :resource_id]
  end

  def rollback
    drop table_for(ProductResourceConsumption)
  end
end
