class CreateFlowInstancesAndEventsTables::V20261209001000 < Avram::Migrator::Migration::V1
  def migrate
    create table_for(Instance) do
      primary_key id : Int64
      add_timestamps
      add_belongs_to workshop : Workshop, on_delete: :cascade
      add_belongs_to product_version : ProductVersion, on_delete: :restrict
      add_belongs_to client : User, on_delete: :restrict
      add current_node_id : Int64?
      add context_json : JSON::Any, default: JSON::Any.new({} of String => JSON::Any)
      add completed_steps_json : JSON::Any, default: JSON::Any.new([] of JSON::Any)
      add status : String, default: "en_curso"
      add estimated_price_cents : Int64, default: 0_i64
      add estimated_days : Int32, default: 1
    end

    create_index :instances, [:workshop_id, :status]
    create_index :instances, [:client_id, :created_at]

    create table_for(InstanceEvent) do
      primary_key id : Int64
      add_timestamps
      add_belongs_to instance : Instance, on_delete: :cascade
      add event_type : String
      add from_node_id : Int64?
      add to_node_id : Int64?
      add payload_json : JSON::Any, default: JSON::Any.new({} of String => JSON::Any)
      add trace_json : JSON::Any, default: JSON::Any.new({} of String => JSON::Any)
    end

    create_index :instance_events, [:instance_id, :created_at]

    create table_for(InstanceResourceDep) do
      primary_key id : Int64
      add_timestamps
      add_belongs_to instance : Instance, on_delete: :cascade
      add_belongs_to resource : Resource, on_delete: :cascade
    end

    create_index :instance_resource_deps, [:instance_id, :resource_id], unique: true
  end

  def rollback
    drop table_for(InstanceResourceDep)
    drop table_for(InstanceEvent)
    drop table_for(Instance)
  end
end
