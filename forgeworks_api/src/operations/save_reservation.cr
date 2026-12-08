class SaveReservation < Reservation::SaveOperation
  permit_columns :instance_id, :resource_id, :lot_id, :quantity, :status

  before_save do
    validate_inclusion_of status, in: Reservation::VALID_STATUSES
  end
end
