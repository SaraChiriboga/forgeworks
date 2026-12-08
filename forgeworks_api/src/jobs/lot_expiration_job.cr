class LotExpirationJob
  # Detecta lotes perecederos cuya fecha expires_at <= Time.utc que aún no fueron notificados,
  # los marca como expirados y dispara ReroutingService para cada recurso afectado.
  def self.run(now : Time = Time.utc) : Int32
    expired_lots = ResourceLotQuery.new
      .status("active")
      .expires_at.is_not_nil
      .expires_at.lte(now)
      .expired_notified_at.is_nil
      .results

    return 0 if expired_lots.empty?

    affected_resource_ids = Set(Int64).new
    expired_lots.each do |lot|
      SaveResourceLot.update!(
        lot,
        status: "expired",
        expired_notified_at: now
      )
      affected_resource_ids.add(lot.resource_id)
    end

    affected_resource_ids.each do |res_id|
      ReroutingService.recalculate_for_resource(res_id, "lote_caducado")
    end

    expired_lots.size
  end
end
