# src/handlers/cors_handler.cr
require "http/server"

class CORSHandler
  include HTTP::Handler

  def call(context)
    origin = context.request.headers["Origin"]? || "*"
    context.response.headers["Access-Control-Allow-Origin"] = origin
    context.response.headers["Vary"] = "Origin"
    context.response.headers["Access-Control-Allow-Credentials"] = "true"
    context.response.headers["Access-Control-Allow-Methods"] = "POST, GET, PUT, PATCH, DELETE, OPTIONS"
    context.response.headers["Access-Control-Allow-Headers"] = "DNT,User-Agent,X-Requested-With,If-Modified-Since,Cache-Control,Content-Type,Range,Authorization,Accept,Last-Event-ID"
    context.response.headers["Access-Control-Expose-Headers"] = "Content-Type,Cache-Control,X-Accel-Buffering"

    # If this is an OPTIONS call, respond with just the needed headers and
    # respond with an empty response.
    if context.request.method == "OPTIONS"
      context.response.status = HTTP::Status::NO_CONTENT
      context.response.headers["Access-Control-Max-Age"] = "#{20.days.total_seconds.to_i}"
      context.response.headers["Content-Type"] = "text/plain"
      context.response.headers["Content-Length"] = "0"
      context
    else
      call_next(context)
    end
  end
end