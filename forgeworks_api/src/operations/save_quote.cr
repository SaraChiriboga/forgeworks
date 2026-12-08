class SaveQuote < Quote::SaveOperation
  permit_columns :instance_id,
    :total_cost_cents,
    :floor_cents,
    :target_cents,
    :range_low_cents,
    :range_high_cents,
    :final_price_cents,
    :breakdown_json,
    :lead_time_days,
    :response_status,
    :rejection_reason,
    :responded_at

  before_save do
    validate_inclusion_of response_status, in: Quote::VALID_RESPONSE_STATUSES
  end
end
