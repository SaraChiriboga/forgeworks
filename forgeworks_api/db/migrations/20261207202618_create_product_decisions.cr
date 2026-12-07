class CreateProductDecisions::V20261207202618 < Avram::Migrator::Migration::V1
  def migrate
    # Learn about migrations at: https://luckyframework.org/guides/database/migrations
    create table_for(ProductDecision) do
      primary_key id : Int64
      add_timestamps

      add_belongs_to product_version : ProductVersion, on_delete: :cascade # product_version_id
      add key : String # key
      add label : String # label
      add decision_type : String # decision_type
      add unit : String? # unit
      add required : Bool, default: true # required
      add options_json : JSON::Any? # options_json
      add validation_rules : JSON::Any? # validation_rules
      add sort_order : Int32, default: 0 # sort_order
    end

    create_index table_for(ProductDecision), [:product_version_id, :key], unique: true
  end

  def rollback
    drop table_for(ProductDecision)
  end
end
