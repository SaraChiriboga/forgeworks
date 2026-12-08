require "json"

class CombinationSweepService
  MAX_COMBINATIONS = 64

  struct SweepCase
    include JSON::Serializable

    getter inputs : Hash(String, JSON::Any)
    getter reached_end : Bool
    getter visited_node_ids : Array(Int64)
    getter objetivo_cents : Int64
    getter estimated_days : Int32
    getter warnings_count : Int32
    getter errors : Array(String)

    def initialize(
      @inputs : Hash(String, JSON::Any),
      @reached_end : Bool,
      @visited_node_ids : Array(Int64),
      @objetivo_cents : Int64,
      @estimated_days : Int32,
      @warnings_count : Int32,
      @errors : Array(String),
    )
    end
  end

  struct SweepReport
    include JSON::Serializable

    getter total_combinations : Int32
    getter reached_end_count : Int32
    getter error_cases_count : Int32
    getter covered_node_ids : Array(Int64)
    getter total_nodes : Int32
    getter cases : Array(SweepCase)

    def initialize(
      @total_combinations : Int32,
      @reached_end_count : Int32,
      @error_cases_count : Int32,
      @covered_node_ids : Array(Int64),
      @total_nodes : Int32,
      @cases : Array(SweepCase),
    )
    end
  end

  def self.run(
    version_id : Int64,
    base_inputs : Hash(String, JSON::Any) = {} of String => JSON::Any,
    resource_overrides : Hash(String, Float64) = {} of String => Float64,
  ) : SweepReport
    decisions = ProductDecisionQuery.new.product_version_id(version_id).sort_order.asc_order.results
    total_nodes = GraphNodeQuery.new.product_version_id(version_id).select_count.to_i32

    option_decisions = decisions.select { |d| d.decision_type == "opciones" }
    combos = [base_inputs.dup]

    option_decisions.each do |dec|
      opts = dec.options_json.try(&.as_a?).try(&.compact_map { |o| o["clave"]?.try(&.as_s?) }) || [] of String
      next if opts.empty?

      next_combos = [] of Hash(String, JSON::Any)
      combos.each do |c|
        opts.each do |opt_key|
          break if next_combos.size >= MAX_COMBINATIONS
          dup_c = c.dup
          dup_c[dec.key] = JSON::Any.new(opt_key)
          next_combos << dup_c
        end
        break if next_combos.size >= MAX_COMBINATIONS
      end
      combos = next_combos unless next_combos.empty?
    end

    # Completar numéricos con valor mínimo o 1 si faltan
    decisions.each do |dec|
      next unless dec.decision_type == "numero"
      default_val = dec.validation_rules.try(&.as_h?).try(&.["min"]?).try { |v| v.as_f? || v.as_i?.try(&.to_f64) } || 1.0
      combos.each do |c|
        c[dec.key] ||= JSON::Any.new(default_val)
      end
    end

    cases = [] of SweepCase
    covered = Set(Int64).new
    reached_end_count = 0
    error_cases_count = 0

    combos.each do |combo|
      sim = SimulatorService.run(version_id, combo, resource_overrides)
      ids = sim.visited_path.map(&.node_id)
      ids.each { |id| covered.add(id) }
      reached_end = sim.visited_path.any? { |n| n.node_type == "fin" }
      reached_end_count += 1 if reached_end
      error_cases_count += 1 unless sim.errors.empty?

      cases << SweepCase.new(
        inputs: combo,
        reached_end: reached_end,
        visited_node_ids: ids,
        objetivo_cents: sim.cost.objetivo_cents,
        estimated_days: sim.lead_time.estimated_days,
        warnings_count: sim.warnings.size,
        errors: sim.errors
      )
    end

    SweepReport.new(
      total_combinations: cases.size,
      reached_end_count: reached_end_count,
      error_cases_count: error_cases_count,
      covered_node_ids: covered.to_a,
      total_nodes: total_nodes,
      cases: cases
    )
  end
end
