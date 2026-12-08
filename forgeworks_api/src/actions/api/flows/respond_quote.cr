class Api::Flows::RespondQuote < ApiAction
  post "/api/flows/:instance_id/quote/respond" do
    parsed = begin
      params.from_json
    rescue
      return json({ message: "Cuerpo JSON inválido" }, status: 400)
    end

    response = parsed["response"]?.try(&.as_s?) || ""
    reason = parsed["reason"]?.try(&.as_s?)

    step = FlowEngineService.respond_quote(
      instance_id: instance_id.to_i64,
      actor: current_user,
      response: response,
      reason: reason
    )

    json(step)
  rescue ex : FlowEngineService::NotFoundError
    json({ message: ex.message }, status: 404)
  rescue ex : FlowEngineService::ForbiddenError
    json({ message: ex.message }, status: 403)
  rescue ex : FlowEngineService::ValidationError
    json({ message: ex.message, errors: ex.errors }, status: 422)
  end
end
