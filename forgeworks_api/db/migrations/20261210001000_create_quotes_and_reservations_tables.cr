class CreateQuotesAndReservationsTables::V20261210001000 < Avram::Migrator::Migration::V1
  def migrate
    create table_for(Quote) do
      primary_key id : Int64
      add_timestamps

      add_belongs_to instance : Instance, on_delete: :cascade
      add total_cost_cents : Int64, default: 0_i64
      add floor_cents : Int64, default: 0_i64
      add target_cents : Int64, default: 0_i64
      add range_low_cents : Int64, default: 0_i64
      add range_high_cents : Int64, default: 0_i64
      add final_price_cents : Int64, default: 0_i64
      add breakdown_json : JSON::Any, default: JSON::Any.new({} of String => JSON::Any)
      add lead_time_days : Int32, default: 1
      add response_status : String, default: "pendiente"
      add rejection_reason : String?
      add responded_at : Time?
    end

    create table_for(Reservation) do
      primary_key id : Int64
      add_timestamps

      add_belongs_to instance : Instance, on_delete: :cascade
      add_belongs_to resource : Resource, on_delete: :restrict
      add_belongs_to lot : ResourceLot?, on_delete: :nullify
      add quantity : Float64, default: 0.0
      add status : String, default: "firme"
    end

    create_index table_for(Reservation), [:resource_id, :status]

    alter table_for(ResourceLot) do
      add expired_notified_at : Time?
    end
  end

  def rollback
    alter table_for(ResourceLot) do
      remove :expired_notified_at
    end

    drop table_for(Reservation)
    drop table_for(Quote)
  end
end
