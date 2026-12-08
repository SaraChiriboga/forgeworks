class Quote < BaseModel
  VALID_RESPONSE_STATUSES = ["pendiente", "aceptada", "rechazada", "ajuste_solicitado"]

  table :quotes do
    belongs_to instance : Instance

    column total_cost_cents : Int64 = 0_i64
    column floor_cents : Int64 = 0_i64
    column target_cents : Int64 = 0_i64
    column range_low_cents : Int64 = 0_i64
    column range_high_cents : Int64 = 0_i64
    column final_price_cents : Int64 = 0_i64
    column breakdown_json : JSON::Any
    column lead_time_days : Int32 = 1
    column response_status : String = "pendiente"
    column rejection_reason : String?
    column responded_at : Time?
  end
end
