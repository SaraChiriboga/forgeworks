require "./app"

Habitat.raise_if_missing_settings!

if LuckyEnv.development?
  Avram::Migrator::Runner.new.ensure_migrated!
  Avram::SchemaEnforcer.ensure_correct_column_mappings!
end

app_server = AppServer.new
puts "Listening on http://#{app_server.host}:#{app_server.port}"

# Job periódico en segundo plano para caducidad de lotes perecederos (RF-31)
stop_expiration_job = Atomic(Bool).new(false)
spawn do
  until stop_expiration_job.get
    begin
      expired = LotExpirationJob.run
      puts "[LotExpirationJob] #{expired} lote(s) caducado(s) procesado(s)" if expired > 0
    rescue ex
      STDERR.puts "[LotExpirationJob] Error ejecutando revisión de caducidad: #{ex.message}"
    end
    60.times do
      break if stop_expiration_job.get
      sleep 1.second
    end
  end
end

Signal::INT.trap do
  stop_expiration_job.set(true)
  app_server.close
end

Signal::TERM.trap do
  stop_expiration_job.set(true)
  app_server.close
end

app_server.listen
