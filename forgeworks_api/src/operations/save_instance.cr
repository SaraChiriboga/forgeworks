class SaveInstance < Instance::SaveOperation
  permit_columns :workshop_id,
    :product_version_id,
    :client_id,
    :current_node_id,
    :context_json,
    :completed_steps_json,
    :status,
    :estimated_price_cents,
    :estimated_days

  before_save do
    validate_required workshop_id, product_version_id, client_id, status
    validate_inclusion_of status, in: Instance::VALID_STATUSES
  end
end
