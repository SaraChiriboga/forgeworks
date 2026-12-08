require "json"

class ResourceReservationService
  class InsufficientStockError < Exception
    getter resource_id : Int64
    getter resource_name : String
    getter required : Float64
    getter available : Float64

    def initialize(
      @resource_id : Int64,
      @resource_name : String,
      @required : Float64,
      @available : Float64,
    )
      super("Stock insuficiente para '#{resource_name}': se requieren #{required.round(2)}, disponibles #{available.round(2)}.")
    end
  end

  struct ReservationSummary
    getter reservations : Array(Reservation)
    getter reserved_resource_ids : Array(Int64)

    def initialize(@reservations : Array(Reservation), @reserved_resource_ids : Array(Int64))
    end
  end

  # Devuelve el total reservado en estado 'firme' por resource_id en una sola consulta SQL.
  def self.firm_reserved_by_resource(resource_ids : Array(Int64)) : Hash(Int64, Float64)
    result = {} of Int64 => Float64
    return result if resource_ids.empty?

    ids_sql = resource_ids.uniq.join(",")
    AppDatabase.query_all(
      "SELECT resource_id, COALESCE(SUM(quantity), 0)::float8 FROM reservations WHERE resource_id IN (#{ids_sql}) AND status = 'firme' GROUP BY resource_id",
      as: {Int64, Float64}
    ).each do |res_id, total|
      result[res_id] = total
    end
    result
  end

  # Devuelve el total reservado en estado 'firme' por lot_id en una sola consulta SQL.
  def self.firm_reserved_by_lot(lot_ids : Array(Int64)) : Hash(Int64, Float64)
    result = {} of Int64 => Float64
    return result if lot_ids.empty?

    ids_sql = lot_ids.uniq.join(",")
    AppDatabase.query_all(
      "SELECT lot_id, COALESCE(SUM(quantity), 0)::float8 FROM reservations WHERE lot_id IN (#{ids_sql}) AND status = 'firme' GROUP BY lot_id",
      as: {Int64, Float64}
    ).each do |lot_id, total|
      result[lot_id] = total
    end
    result
  end

  # Ejecuta la reserva firme transaccional bloqueando recursos en orden estrictamente ascendente por ID
  # (SELECT ... FROM resources WHERE id IN (...) ORDER BY id ASC FOR UPDATE) para evitar deadlocks y sobreventa.
  # Para perecederos asigna lotes vigentes en orden FEFO (expires_at ASC, id ASC).
  def self.reserve!(
    instance : Instance,
    snapshot : SnapshotLoader::LoadedSnapshot,
    eval_output : SnapshotEvaluator::EvalOutput,
  ) : ReservationSummary
    # 1. Recolectar requerimientos por resource_id (consumos + capacidad de etapas)
    requirements = collect_requirements(snapshot, eval_output)
    return ReservationSummary.new([] of Reservation, [] of Int64) if requirements.empty?

    created_reservations = [] of Reservation
    touched_resource_ids = Set(Int64).new

    AppDatabase.transaction do
      # También incluir posibles sustitutos en el conjunto de bloqueo ordenado por id ASC
      base_ids = requirements.keys.sort
      sub_rows = ResourceSubstituteQuery.new
        .resource_id.in(base_ids)
        .id.asc_order
        .results

      all_lock_ids = (base_ids + sub_rows.map(&.substitute_id)).uniq.sort
      lock_sql = all_lock_ids.join(",")

      # Bloqueo determinista en orden estrictamente ascendente por resource.id
      AppDatabase.query_all(
        "SELECT id FROM resources WHERE id IN (#{lock_sql}) ORDER BY id ASC FOR UPDATE",
        as: Int64
      )

      resources = ResourceQuery.new
        .id.in(all_lock_ids)
        .preload_resource_lots
        .results
      resources_by_id = resources.index_by(&.id)

      # Reservas firmes actuales ya bajo el lock
      reserved_by_res = firm_reserved_by_resource(all_lock_ids)

      # Procesar cada requerimiento en orden determinista de resource_id ASC
      base_ids.each do |res_id|
        needed = requirements[res_id]
        next if needed <= 0.0

        res = resources_by_id[res_id]?
        next unless res

        allocated = try_allocate_resource(instance.id, res, needed, reserved_by_res)
        if allocated
          created_reservations.concat(allocated)
          touched_resource_ids.add(res.id)
          next
        end

        # Intentar sustituto configurado aplicable
        subs = sub_rows.select { |s| s.resource_id == res_id }.sort_by(&.id)
        substituted = false
        subs.each do |sub|
          sub_res = resources_by_id[sub.substitute_id]?
          next unless sub_res && sub_res.is_active
          converted_qty = (needed * sub.factor).round(4)
          next if converted_qty <= 0.0

          if sub_alloc = try_allocate_resource(instance.id, sub_res, converted_qty, reserved_by_res)
            created_reservations.concat(sub_alloc)
            touched_resource_ids.add(sub_res.id)
            substituted = true
            break
          end
        end

        unless substituted
          avail = compute_available_for_resource(res, reserved_by_res[res.id]? || 0.0)
          raise InsufficientStockError.new(res.id, res.name, needed, avail)
        end
      end

      # Registrar evento append-only 'reserva_firme'
      CreateInstanceEvent.create!(
        instance_id: instance.id,
        event_type: "reserva_firme",
        from_node_id: instance.current_node_id,
        to_node_id: instance.current_node_id,
        payload_json: JSON.parse({
          "reservations" => created_reservations.map do |r|
            {
              "id"          => r.id,
              "resource_id" => r.resource_id,
              "lot_id"      => r.lot_id,
              "quantity"    => r.quantity,
              "status"      => r.status,
            }
          end,
        }.to_json),
        trace_json: JSON.parse({
          "locked_resource_ids" => all_lock_ids,
        }.to_json)
      )
    end

    ReservationSummary.new(created_reservations, touched_resource_ids.to_a.sort)
  end

  # Libera todas las reservas firmes de una instancia (por cancelación o reencaminamiento).
  def self.release_for_instance!(instance_id : Int64) : Array(Int64)
    released_resource_ids = Set(Int64).new
    firme_list = ReservationQuery.new.instance_id(instance_id).status("firme").results
    return [] of Int64 if firme_list.empty?

    AppDatabase.transaction do
      firme_list.each do |resv|
        SaveReservation.update!(resv, status: "liberada")
        released_resource_ids.add(resv.resource_id)
      end
    end

    released_resource_ids.to_a.sort
  end

  private def self.collect_requirements(
    snapshot : SnapshotLoader::LoadedSnapshot,
    eval_output : SnapshotEvaluator::EvalOutput,
  ) : Hash(Int64, Float64)
    reqs = {} of Int64 => Float64

    snapshot.consumptions.each do |cons|
      qty = eval_output.evaluated_consumptions[cons.resource_internal_name]? || 0.0
      next if qty <= 0.0
      reqs[cons.resource_id] = (reqs[cons.resource_id]? || 0.0) + qty
    end

    snapshot.stages.each do |st|
      if cid = st.capacity_resource_id
        hours = begin
          ExpressionEvaluator.evaluate(st.hours_expr, eval_output.numeric_env)
        rescue
          0.0
        end
        hours = Math.max(0.0, hours)
        next if hours <= 0.0
        reqs[cid] = (reqs[cid]? || 0.0) + hours
      end
    end

    reqs
  end

  private def self.compute_available_for_resource(res : Resource, already_reserved : Float64) : Float64
    gross = if res.capacidad?
              cap = res.capacity_per_week
              (cap && cap > 0.0) ? cap : 40.0
            else
              res.resource_lots
                .select { |lot| lot.active? && !lot.expired? }
                .sum { |lot| Math.max(0.0, lot.quantity) }
            end
    Math.max(0.0, gross - already_reserved)
  end

  private def self.try_allocate_resource(
    instance_id : Int64,
    res : Resource,
    needed : Float64,
    reserved_by_res : Hash(Int64, Float64),
  ) : Array(Reservation)?
    if res.perecedero?
      # Bloquear lotes vigentes ordenados por expires_at ASC, id ASC (FEFO)
      now = Time.utc
      active_lots = res.resource_lots
        .select { |lot| lot.active? && !lot.expired? }
        .sort do |a, b|
          exp_a = a.expires_at || Time.utc(9999, 12, 31)
          exp_b = b.expires_at || Time.utc(9999, 12, 31)
          cmp = exp_a <=> exp_b
          cmp != 0 ? cmp : (a.id <=> b.id)
        end

      return nil if active_lots.empty?
      lot_ids = active_lots.map(&.id)
      lot_ids_sql = lot_ids.join(",")
      AppDatabase.query_all(
        "SELECT id FROM resource_lots WHERE id IN (#{lot_ids_sql}) ORDER BY COALESCE(expires_at, '9999-12-31'::timestamptz) ASC, id ASC FOR UPDATE",
        as: Int64
      )
      reserved_by_lot = firm_reserved_by_lot(lot_ids)

      # Verificar disponibilidad total entre lotes vigentes
      total_avail = active_lots.sum do |lot|
        Math.max(0.0, lot.quantity - (reserved_by_lot[lot.id]? || 0.0))
      end
      return nil if total_avail + 1e-6 < needed

      remaining = needed
      created = [] of Reservation
      active_lots.each do |lot|
        break if remaining <= 1e-6
        lot_avail = Math.max(0.0, lot.quantity - (reserved_by_lot[lot.id]? || 0.0))
        next if lot_avail <= 1e-6
        take = Math.min(remaining, lot_avail).round(4)
        created << SaveReservation.create!(
          instance_id: instance_id,
          resource_id: res.id,
          lot_id: lot.id,
          quantity: take,
          status: "firme"
        )
        reserved_by_lot[lot.id] = (reserved_by_lot[lot.id]? || 0.0) + take
        reserved_by_res[res.id] = (reserved_by_res[res.id]? || 0.0) + take
        remaining -= take
      end
      created
    else
      avail = compute_available_for_resource(res, reserved_by_res[res.id]? || 0.0)
      return nil if avail + 1e-6 < needed

      resv = SaveReservation.create!(
        instance_id: instance_id,
        resource_id: res.id,
        lot_id: nil,
        quantity: needed.round(4),
        status: "firme"
      )
      reserved_by_res[res.id] = (reserved_by_res[res.id]? || 0.0) + needed
      [resv]
    end
  end
end
