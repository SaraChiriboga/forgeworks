class Jobs::ExpireLots < LuckyTask::Task
  summary "Marca lotes perecederos vencidos y reencamina instancias activas afectadas (RF-31)"

  def call
    count = LotExpirationJob.run
    puts "LotExpirationJob completado: #{count} lote(s) caducado(s) procesado(s)."
  end
end
