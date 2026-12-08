class Api::Flows::Show < ApiAction
  get "/api/flows/:instance_id" do
    step_node_id = params.get?(:step_node_id).try(&.to_i64?)

    begin
      step = FlowEngineService.show(instance_id.to_i64, current_user, step_node_id: step_node_id)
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
