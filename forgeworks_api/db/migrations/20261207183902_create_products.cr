class CreateProducts::V20261207183902 < Avram::Migrator::Migration::V1
  def migrate
    # Learn about migrations at: https://luckyframework.org/guides/database/migrations
    create table_for(Product) do
      primary_key id : Int64
      add_timestamps

      add_belongs_to workshop : Workshop, on_delete: :cascade # workshop_id
      add name : String # name
      add code : String # code
      add category : String # category
      add description : String? # description
      add base_price_cents : Int64 # base_price_cents
      add is_active : Bool, default: true # is_active
    end

    create_index table_for(Product), [:workshop_id, :code], unique: true # el codigo de producto debe ser unico dentro del mismo taller en la db

    create table_for(ProductVersion) do
      primary_key id : Int64
      add_timestamps

      add_belongs_to product : Product, on_delete: :cascade
      add version_number : Int32, default: 1
      add status : String, default: "draft" # "draft", "published"
      add schema_snapshot : JSON::Any?      # jsonb en PostgreSQL, nulo en draft
      add sha_hash : String?                # nulo en draft, SHA-256 al publicar
    end

    create_index table_for(ProductVersion), [:product_id, :version_number], unique: true
  end

  def rollback
    drop table_for(Product)
    drop table_for(ProductVersion)
  end
end
