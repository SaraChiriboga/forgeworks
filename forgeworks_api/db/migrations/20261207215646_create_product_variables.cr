class CreateProductVariables::V20261207215646 < Avram::Migrator::Migration::V1
  def migrate
    # Learn about migrations at: https://luckyframework.org/guides/database/migrations
    create table_for(ProductVariable) do
      primary_key id : Int64
      add_timestamps

      add_belongs_to product_version : ProductVersion, on_delete: :cascade
      add key : String
      add expression : String
      add description : String?
      add eval_order : Int32, default: 0
    end
    create_index table_for(ProductVariable), [:product_version_id, :key], unique: true 
  end

  def rollback
    drop table_for(ProductVariable)
  end
end
