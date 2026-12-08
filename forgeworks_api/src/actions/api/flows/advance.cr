class Api::Flows::Advance < ApiAction
  post "/api/flows/:instance_id/advance" do
    body = params.from_json

    answers_map = {} of String => JSON::Any
    if raw_ans = body["answers"]?.try(&.as_h?)
      raw_ans.each { |k, v| answers_map[k] = v }
    end

    step_node_id = body["step_node_id"]?.try(&.as_i64?) || body["step_node_id"]?.try(&.as_i?.try(&.to_i64))

    begin
      step = FlowEngineService.advance(
        instance_id: instance_id.to_i64,
        submitted_answers: answers_map,
        actor: current_user,
        step_node_id: step_node_id
      )
      return json(step, status: 200)
    rescue ex : FlowEngineService::NotFoundError
      return json({ message: ex.message }, status: 404)
    rescue ex : FlowEngineService::ForbiddenError
      return json({ message: ex.message }, status: 403)
    rescue ex : FlowEngineService::ValidationError
      return json({ message: ex.message, errors: ex.errors }, status: 422)
    end
  end
end
