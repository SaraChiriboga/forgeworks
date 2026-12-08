class ProductVersion < BaseModel
  table do
    belongs_to product : Product
    column version_number : Int32 = 1
    column status : String = "draft" # "draft", "published"
    column schema_snapshot : JSON::Any?      # jsonb en PostgreSQL, nulo en draft
    column sha_hash : String?                # nulo en draft, SHA-256 al publicar
    column published_at : Time?
    has_many product_decisions : ProductDecision
    has_many product_variables : ProductVariable
    has_many product_resource_consumptions : ProductResourceConsumption
    has_many rules : Rule
    has_many cost_models : CostModel
    has_many production_stages : ProductionStage
    has_many graph_nodes : GraphNode
    has_many graph_edges : GraphEdge
    has_many test_cases : TestCase
    has_many instances : Instance
  end

  def draft? : Bool
    status == "draft"
  end

  def published? : Bool
    status == "published"
  end
end
