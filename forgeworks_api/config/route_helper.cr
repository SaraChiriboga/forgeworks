# This is used when generating URLs for your application
Lucky::RouteHelper.configure do |settings|
  if LuckyEnv.production?
    # Prefer APP_DOMAIN if explicitly configured, otherwise fall back to Render's built-in URL
    base_uri = ENV["APP_DOMAIN"]?
    base_uri = ENV["RENDER_EXTERNAL_URL"]? if base_uri.nil? || base_uri.empty?
    settings.base_uri = (base_uri && !base_uri.empty?) ? base_uri : "http://localhost:#{ENV["PORT"]? || 10000}"
  else
    # Set domain to the default host/port in development/test
    settings.base_uri = "http://localhost:#{Lucky::ServerSettings.port}"
  end
end
