class Api::Flows::Create < ApiAction
  post "/api/flows" do
    body = params.from_json
    product_id = body["product_id"]?.try(&.as_i64?) || body["product_id"]?.try(&.as_i?.try(&.to_i64))
    unless product_id
      return json({ message: "Debes indicar product_id para iniciar un encargo." }, status: 422)
    end

    begin
      step = FlowEngineService.start(product_id, current_user)
      return json(step, status: 201)
    rescue ex : FlowEngineService::NotFoundError
      return json({ message: ex.message }, status: 404)
    rescue ex : FlowEngineService::ValidationError
      return json({ message: ex.message, errors: ex.errors }, status: 422)
    rescue ex : SnapshotLoader::SnapshotError
      return json({ message: ex.message }, status: 422)
    end
  end
end
