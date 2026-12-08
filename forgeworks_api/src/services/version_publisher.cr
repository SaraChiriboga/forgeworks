require "digest/sha256"
require "json"

class VersionPublisher
  struct PublishResult
    include JSON::Serializable

    getter published : Bool
    getter version_id : Int64
    getter version_number : Int32
    getter sha_hash : String?
    getter published_at : Time?
    getter validation : PublicationValidator::ValidationReport

    def initialize(
      @published : Bool,
      @version_id : Int64,
      @version_number : Int32,
      @sha_hash : String?,
      @published_at : Time?,
      @validation : PublicationValidator::ValidationReport,
    )
    end
  end

  def self.publish(version_id : Int64) : PublishResult
    version = ProductVersionQuery.new.id(version_id).preload_product.first
    validation = PublicationValidator.validate(version_id)

    unless validation.valid
      return PublishResult.new(
        published: false,
        version_id: version.id,
        version_number: version.version_number,
        sha_hash: nil,
        published_at: nil,
        validation: validation
      )
    end

    snapshot_json_str = build_canonical_snapshot(version)
    sha_hash = Digest::SHA256.hexdigest(snapshot_json_str)
    snapshot_any = JSON.parse(snapshot_json_str)
    now = Time.utc

    AppDatabase.transaction do
      SaveProductVersion.update!(
        version,
        status: "published",
        schema_snapshot: snapshot_any,
        sha_hash: sha_hash,
        published_at: now
      )

      SaveProduct.update!(
        version.product,
        published_version_id: version.id
      )
    end

    PublishResult.new(
      published: true,
      version_id: version.id,
      version_number: version.version_number,
      sha_hash: sha_hash,
      published_at: now,
      validation: validation
    )
  end

  def self.clone_to_draft(product_id : Int64, source_version_id : Int64? = nil) : ProductVersion
    product = ProductQuery.new.id(product_id).first
    existing_versions = ProductVersionQuery.new.product_id(product_id).version_number.desc_order.results
    next_num = (existing_versions.first?.try(&.version_number) || 0) + 1
    source = if sid = source_version_id
               ProductVersionQuery.new.id(sid).product_id(product_id).first
             else
               existing_versions.first
             end

    new_version : ProductVersion? = nil

    AppDatabase.transaction do
      created = SaveProductVersion.create!(
        product_id: product.id,
        version_number: next_num,
        status: "draft"
      )
      new_version = created

      # Clonar decisiones (remapeo de IDs)
      dec_id_map = {} of Int64 => Int64
      ProductDecisionQuery.new.product_version_id(source.id).sort_order.asc_order.results.each do |d|
        nd = SaveProductDecision.create!(
          product_version_id: created.id,
          key: d.key,
          label: d.label,
          decision_type: d.decision_type,
          unit: d.unit,
          required: d.required,
          sort_order: d.sort_order,
          options_json: d.options_json,
          validation_rules: d.validation_rules
        )
        dec_id_map[d.id] = nd.id
      end

      # Clonar variables
      ProductVariableQuery.new.product_version_id(source.id).eval_order.asc_order.results.each do |v|
        SaveProductVariable.create!(
          product_version_id: created.id,
          key: v.key,
          expression: v.expression,
          description: v.description,
          eval_order: v.eval_order
        )
      end

      # Clonar consumos
      ProductResourceConsumptionQuery.new.product_version_id(source.id).results.each do |c|
        SaveProductResourceConsumption.create!(
          product_version_id: created.id,
          resource_id: c.resource_id,
          expression: c.expression,
          description: c.description
        )
      end

      # Clonar modelo de costos
      if cm = CostModelQuery.new.product_version_id(source.id).first?
        SaveCostModel.create!(
          product_version_id: created.id,
          components_json: cm.components_json,
          margin_min_bp: cm.margin_min_bp,
          margin_target_bp: cm.margin_target_bp,
          craft_premium_cents: cm.craft_premium_cents,
          range_band_bp: cm.range_band_bp,
          rounding_step_cents: cm.rounding_step_cents,
          breakdown_visibility: cm.breakdown_visibility
        )
      end

      # Clonar etapas de producción
      stage_id_map = {} of Int64 => Int64
      ProductionStageQuery.new.product_version_id(source.id).sort_order.asc_order.results.each do |s|
        ns = SaveProductionStage.create!(
          product_version_id: created.id,
          capacity_resource_id: s.capacity_resource_id,
          name: s.name,
          hours_expr: s.hours_expr,
          wait_hours_expr: s.wait_hours_expr,
          sort_order: s.sort_order
        )
        stage_id_map[s.id] = ns.id
      end

      # Clonar reglas + acciones
      RuleQuery.new.product_version_id(source.id).priority.asc_order.preload_rule_actions.results.each do |r|
        nr = SaveRule.create!(
          workshop_id: product.workshop_id,
          product_version_id: created.id,
          name: r.name,
          priority: r.priority,
          is_active: r.is_active,
          condition_json: r.condition_json
        )
        r.rule_actions.sort_by(&.sort_order).each do |a|
          SaveRuleAction.create!(
            rule_id: nr.id,
            action_type: a.action_type,
            params_json: a.params_json,
            sort_order: a.sort_order
          )
        end
      end

      # Clonar nodos + aristas (remapeo de IDs)
      node_id_map = {} of Int64 => Int64
      GraphNodeQuery.new.product_version_id(source.id).id.asc_order.results.each do |n|
        remapped_dec_ids = n.decision_ids.compact_map { |old_id| dec_id_map[old_id]? }.map { |id| JSON::Any.new(id) }
        nn = SaveGraphNode.create!(
          product_version_id: created.id,
          node_type: n.node_type,
          title: n.title,
          decision_ids_json: JSON::Any.new(remapped_dec_ids),
          stage_id: n.stage_id.try { |sid_old| stage_id_map[sid_old]? },
          config_json: n.config_json,
          pos_x: n.pos_x,
          pos_y: n.pos_y
        )
        node_id_map[n.id] = nn.id
      end

      GraphEdgeQuery.new.product_version_id(source.id).id.asc_order.results.each do |e|
        src = node_id_map[e.source_node_id]?
        tgt = node_id_map[e.target_node_id]?
        next unless src && tgt
        SaveGraphEdge.create!(
          product_version_id: created.id,
          source_node_id: src,
          target_node_id: tgt,
          label: e.label,
          condition_json: e.condition_json,
          priority: e.priority,
          is_default: e.is_default
        )
      end
    end

    new_version.not_nil!
  end

  def self.build_canonical_snapshot(version : ProductVersion) : String
    decisions = ProductDecisionQuery.new.product_version_id(version.id).sort_order.asc_order.id.asc_order.results
    variables = ProductVariableQuery.new.product_version_id(version.id).eval_order.asc_order.key.asc_order.results
    consumptions = ProductResourceConsumptionQuery.new.product_version_id(version.id).preload_resource.id.asc_order.results
    cost_model = CostModelQuery.new.product_version_id(version.id).first?
    stages = ProductionStageQuery.new.product_version_id(version.id).sort_order.asc_order.id.asc_order.results
    rules = RuleQuery.new.product_version_id(version.id).priority.asc_order.id.asc_order.preload_rule_actions.results
    nodes = GraphNodeQuery.new.product_version_id(version.id).id.asc_order.results
    edges = GraphEdgeQuery.new.product_version_id(version.id).priority.asc_order.id.asc_order.results

    JSON.build do |json|
      json.object do
        json.field "cost_model" do
          if cm = cost_model
            json.object do
              json.field "breakdown_visibility", cm.breakdown_visibility
              json.field "components_json", cm.components_json
              json.field "craft_premium_cents", cm.craft_premium_cents
              json.field "margin_min_bp", cm.margin_min_bp
              json.field "margin_target_bp", cm.margin_target_bp
              json.field "range_band_bp", cm.range_band_bp
              json.field "rounding_step_cents", cm.rounding_step_cents
            end
          else
            json.null
          end
        end

        json.field "consumptions" do
          json.array do
            consumptions.each do |c|
              json.object do
                json.field "expression", c.expression
                json.field "resource_id", c.resource_id
                json.field "resource_internal_name", c.resource.internal_name
              end
            end
          end
        end

        json.field "decisions" do
          json.array do
            decisions.each do |d|
              json.object do
                json.field "decision_type", d.decision_type
                json.field "id", d.id
                json.field "key", d.key
                json.field "label", d.label
                json.field "options_json", d.options_json
                json.field "required", d.required
                json.field "sort_order", d.sort_order
                json.field "unit", d.unit
                json.field "validation_rules", d.validation_rules
              end
            end
          end
        end

        json.field "graph_edges" do
          json.array do
            edges.each do |e|
              json.object do
                json.field "condition_json", e.condition_json
                json.field "id", e.id
                json.field "is_default", e.is_default
                json.field "label", e.label
                json.field "priority", e.priority
                json.field "source_node_id", e.source_node_id
                json.field "target_node_id", e.target_node_id
              end
            end
          end
        end

        json.field "graph_nodes" do
          json.array do
            nodes.each do |n|
              json.object do
                json.field "config_json", n.config_json
                json.field "decision_ids_json", n.decision_ids_json
                json.field "id", n.id
                json.field "node_type", n.node_type
                json.field "pos_x", n.pos_x
                json.field "pos_y", n.pos_y
                json.field "stage_id", n.stage_id
                json.field "title", n.title
              end
            end
          end
        end

        json.field "product_id", version.product_id
        json.field "production_stages" do
          json.array do
            stages.each do |s|
              json.object do
                json.field "capacity_resource_id", s.capacity_resource_id
                json.field "hours_expr", s.hours_expr
                json.field "id", s.id
                json.field "name", s.name
                json.field "sort_order", s.sort_order
                json.field "wait_hours_expr", s.wait_hours_expr
              end
            end
          end
        end

        json.field "rules" do
          json.array do
            rules.each do |r|
              json.object do
                json.field "actions" do
                  json.array do
                    r.rule_actions.sort_by(&.sort_order).each do |a|
                      json.object do
                        json.field "action_type", a.action_type
                        json.field "params_json", a.params_json
                        json.field "sort_order", a.sort_order
                      end
                    end
                  end
                end
                json.field "condition_json", r.condition_json
                json.field "is_active", r.is_active
                json.field "name", r.name
                json.field "priority", r.priority
              end
            end
          end
        end

        json.field "variables" do
          json.array do
            variables.each do |v|
              json.object do
                json.field "eval_order", v.eval_order
                json.field "expression", v.expression
                json.field "key", v.key
              end
            end
          end
        end

        json.field "version_number", version.version_number
      end
    end
  end
end
