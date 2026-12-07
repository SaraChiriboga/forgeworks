class CreateRulesAndRuleActions::V20261207230500 < Avram::Migrator::Migration::V1
  def migrate
    create table_for(Rule) do
      primary_key id : Int64
      add_timestamps
      add_belongs_to product_version : ProductVersion, on_delete: :cascade
      add name : String
      add priority : Int32, default: 1
      add condition_json : JSON::Any
      add is_active : Bool, default: true
    end

    create table_for(RuleAction) do
      primary_key id : Int64
      add_timestamps
      add_belongs_to rule : Rule, on_delete: :cascade
      add action_type : String
      add params_json : JSON::Any
      add sort_order : Int32, default: 0
    end
  end

  def rollback
    drop table_for(RuleAction)
    drop table_for(Rule)
  end
end
