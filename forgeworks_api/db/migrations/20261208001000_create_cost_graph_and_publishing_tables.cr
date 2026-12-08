class CreateCostGraphAndPublishingTables::V20261208001000 < Avram::Migrator::Migration::V1
  def migrate
    create table_for(CostModel) do
      primary_key id : Int64
      add_timestamps
      add_belongs_to product_version : ProductVersion, on_delete: :cascade, unique: true
      add components_json : JSON::Any, default: JSON::Any.new({} of String => JSON::Any)
      add margin_min_bp : Int32, default: 1500
      add margin_target_bp : Int32, default: 3000
      add craft_premium_cents : Int64, default: 0_i64
      add range_band_bp : Int32, default: 1000
      add rounding_step_cents : Int64, default: 100_i64
      add breakdown_visibility : String, default: "summary"
    end

    create table_for(ProductionStage) do
      primary_key id : Int64
      add_timestamps
      add_belongs_to product_version : ProductVersion, on_delete: :cascade
      add_belongs_to capacity_resource : Resource?, on_delete: :nullify
      add name : String
      add hours_expr : String
      add wait_hours_expr : String, default: "0"
      add sort_order : Int32, default: 0
    end

    create table_for(GraphNode) do
      primary_key id : Int64
      add_timestamps
      add_belongs_to product_version : ProductVersion, on_delete: :cascade
      add node_type : String
      add title : String
      add decision_ids_json : JSON::Any, default: JSON::Any.new([] of JSON::Any)
      add stage_id : Int64?
      add config_json : JSON::Any, default: JSON::Any.new({} of String => JSON::Any)
      add pos_x : Float64, default: 0.0
      add pos_y : Float64, default: 0.0
    end

    create table_for(GraphEdge) do
      primary_key id : Int64
      add_timestamps
      add_belongs_to product_version : ProductVersion, on_delete: :cascade
      add source_node_id : Int64
      add target_node_id : Int64
      add label : String?
      add condition_json : JSON::Any?
      add priority : Int32, default: 10
      add is_default : Bool, default: false
    end

    create table_for(TestCase) do
      primary_key id : Int64
      add_timestamps
      add_belongs_to product_version : ProductVersion, on_delete: :cascade
      add name : String
      add inputs_json : JSON::Any, default: JSON::Any.new({} of String => JSON::Any)
      add resource_overrides_json : JSON::Any, default: JSON::Any.new({} of String => JSON::Any)
    end

    alter table_for(ProductVersion) do
      add published_at : Time?
    end

    alter table_for(Product) do
      add published_version_id : Int64?
    end
  end

  def rollback
    alter table_for(Product) do
      remove :published_version_id
    end

    alter table_for(ProductVersion) do
      remove :published_at
    end

    drop table_for(TestCase)
    drop table_for(GraphEdge)
    drop table_for(GraphNode)
    drop table_for(ProductionStage)
    drop table_for(CostModel)
  end
end
