require "json"

class CostService
  struct BreakdownItem
    include JSON::Serializable

    getter category : String
    getter label : String
    getter amount_cents : Int64

    def initialize(@category : String, @label : String, @amount_cents : Int64)
    end
  end

  struct CostResult
    include JSON::Serializable

    getter costo_total_cents : Int64
    getter piso_cents : Int64
    getter objetivo_cents : Int64
    getter rango_bajo_cents : Int64
    getter rango_alto_cents : Int64
    getter adjustments_cents : Int64
    getter breakdown_visibility : String
    getter desglose : Array(BreakdownItem)

    def initialize(
      @costo_total_cents : Int64,
      @piso_cents : Int64,
      @objetivo_cents : Int64,
      @rango_bajo_cents : Int64,
      @rango_alto_cents : Int64,
      @adjustments_cents : Int64,
      @breakdown_visibility : String,
      @desglose : Array(BreakdownItem),
    )
    end
  end

  def self.round_to_step(amount_cents : Int64, step_cents : Int64) : Int64
    return amount_cents if step_cents <= 1
    half = step_cents // 2
    ((amount_cents + half) // step_cents) * step_cents
  end

  def self.apply_bp(base_cents : Int64, bp : Int32) : Int64
    (base_cents * bp.to_i64) // 10_000_i64
  end

  def self.calculate(
    cost_model : CostModel | SnapshotLoader::SnapshotCostModel | Nil,
    consumptions : Hash(String, Float64),
    resources_by_name : Hash(String, Resource),
    total_stage_hours : Float64,
    triggered_actions : Array(RuleEngineService::TriggeredAction) = [] of RuleEngineService::TriggeredAction,
  ) : CostResult
    desglose = [] of BreakdownItem

    materials_cents = 0_i64
    consumptions.each do |res_name, qty|
      next if qty <= 0.0
      if res = resources_by_name[res_name]?
        next if res.capacidad?
        item_cents = (qty * res.cost_cents.to_f64).round.to_i64
        materials_cents += item_cents
        desglose << BreakdownItem.new("material", res.name, item_cents)
      end
    end

    comps = cost_model.try(&.components_json.as_h?) || {} of String => JSON::Any
    fixed_cents = comps["fixed_cost_cents"]?.try(&.as_i64?) || 0_i64
    labor_rate_cents = comps["labor_rate_cents_per_hour"]?.try(&.as_i64?) || 0_i64
    indirect_bp = comps["indirect_cost_bp"]?.try(&.as_i?) || 0

    labor_cents = (total_stage_hours * labor_rate_cents.to_f64).round.to_i64
    desglose << BreakdownItem.new("mano_obra", "Mano de obra (#{total_stage_hours.round(2)}h)", labor_cents) if labor_cents > 0
    desglose << BreakdownItem.new("fijo", "Costos fijos", fixed_cents) if fixed_cents > 0

    extras_cents = 0_i64
    if extra_arr = comps["extra_components"]?.try(&.as_a?)
      extra_arr.each do |entry|
        if h = entry.as_h?
          lbl = h["name"]?.try(&.as_s?) || "Extra"
          amt = h["amount_cents"]?.try(&.as_i64?) || 0_i64
          if amt != 0
            extras_cents += amt
            desglose << BreakdownItem.new("extra", lbl, amt)
          end
        end
      end
    end

    direct_cost = materials_cents + labor_cents + fixed_cents + extras_cents
    indirect_cents = apply_bp(direct_cost, indirect_bp)
    desglose << BreakdownItem.new("indirecto", "Costos indirectos (#{indirect_bp / 100.0}%)", indirect_cents) if indirect_cents > 0

    costo_total = direct_cost + indirect_cents

    margin_min_bp = cost_model.try(&.margin_min_bp) || 1500
    margin_target_bp = cost_model.try(&.margin_target_bp) || 3000
    craft_premium = cost_model.try(&.craft_premium_cents) || 0_i64
    range_band_bp = cost_model.try(&.range_band_bp) || 1000
    rounding_step = cost_model.try(&.rounding_step_cents) || 100_i64
    visibility = cost_model.try(&.breakdown_visibility) || "summary"

    piso_raw = costo_total + apply_bp(costo_total, margin_min_bp)
    objetivo_raw = costo_total + apply_bp(costo_total, margin_target_bp) + craft_premium

    adjustments_cents = 0_i64
    triggered_actions.each do |act|
      next unless act.action_type == "ajustar_precio"
      if p = act.params_json.as_h?
        act_label = p["label"]?.try(&.as_s?).presence || act.rule_name
        mode = p["mode"]?.try(&.as_s?)
        if mode == "fixed_cents"
          if amt = p["amount"]?.try(&.as_i64?) || p["amount"]?.try(&.as_f?).try(&.round.to_i64)
            adjustments_cents += amt
            desglose << BreakdownItem.new("regla", "Ajuste (#{act_label})", amt)
          end
        elsif mode == "percent_bp"
          if bp = p["amount"]?.try(&.as_i?) || p["amount"]?.try(&.as_i64?).try(&.to_i32)
            delta = apply_bp(objetivo_raw, bp)
            adjustments_cents += delta
            desglose << BreakdownItem.new("regla", "Ajuste #{bp / 100.0}% (#{act_label})", delta)
          end
        elsif cents = p["monto_cents"]?.try(&.as_i64?)
          adjustments_cents += cents
          desglose << BreakdownItem.new("regla", "Ajuste (#{act_label})", cents)
        elsif pct = p["porcentaje"]?.try(&.as_f?) || p["porcentaje"]?.try(&.as_i?)
          delta = apply_bp(objetivo_raw, (pct.to_f64 * 100.0).round.to_i32)
          adjustments_cents += delta
          desglose << BreakdownItem.new("regla", "Ajuste #{pct}% (#{act_label})", delta)
        elsif monto = p["monto"]?.try(&.as_f?) || p["monto"]?.try(&.as_i?)
          cents_val = (monto.to_f64 * 100.0).round.to_i64
          adjustments_cents += cents_val
          desglose << BreakdownItem.new("regla", "Ajuste (#{act_label})", cents_val)
        end
      end
    end

    piso = round_to_step(Math.max(0_i64, piso_raw + adjustments_cents), rounding_step)
    objetivo = round_to_step(Math.max(piso, objetivo_raw + adjustments_cents), rounding_step)
    band_delta = apply_bp(objetivo, range_band_bp)
    rango_bajo = round_to_step(Math.max(piso, objetivo - band_delta), rounding_step)
    rango_alto = round_to_step(objetivo + band_delta, rounding_step)

    CostResult.new(
      costo_total_cents: costo_total,
      piso_cents: piso,
      objetivo_cents: objetivo,
      rango_bajo_cents: rango_bajo,
      rango_alto_cents: rango_alto,
      adjustments_cents: adjustments_cents,
      breakdown_visibility: visibility,
      desglose: desglose
    )
  end
end
