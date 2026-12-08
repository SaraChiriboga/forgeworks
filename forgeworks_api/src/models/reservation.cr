class Reservation < BaseModel
  VALID_STATUSES = ["firme", "liberada", "consumida"]

  table :reservations do
    belongs_to instance : Instance
    belongs_to resource : Resource
    belongs_to lot : ResourceLot?

    column quantity : Float64 = 0.0
    column status : String = "firme"
  end
end
