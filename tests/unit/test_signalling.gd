extends TestCase
## Señalización de bloqueo fijo, andenes de terminal e incidencias.

const FWD := LineTrack.FORWARD
const BWD := LineTrack.BACKWARD


func _events(sim: RailSimulation, kind: String, unit_id: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in sim.events:
		if e["kind"] == kind and (unit_id.is_empty() or e["unit"] == unit_id):
			out.append(e)
	return out


## Primer tren en marcha en `direction` cuyo frente está entre `from_x` y `to_x`.
func _running_unit(sim: RailSimulation, direction: int, from_x: float, to_x: float) -> TrainUnit:
	var rt := sim.rail.running(direction)
	for u in sim.fleet.units:
		if u.is_in_trip() and u.direction == direction:
			var x := rt.x_of(u.chainage_m)
			if x >= from_x and x <= to_x:
				return u
	return null


## Comprueba con las posiciones (sin usar la tabla interna) que ningún
## cantón está ocupado por dos trenes.
func _assert_blocks_exclusive(sim: RailSimulation) -> void:
	for direction in [FWD, BWD]:
		var rt := sim.rail.running(direction)
		var owner := {}
		for u in sim.fleet.units:
			if not u.is_in_trip() or u.direction != direction:
				continue
			var x := rt.x_of(u.chainage_m)
			var span := rt.blocks_between(x - sim.config.train_length_m(u.cars), x)
			for b in range(span.x, span.y + 1):
				assert_false(owner.has(b), "cantón %d de %d compartido por %s y %s" % [b, direction, owner.get(b, ""), u.id])
				owner[b] = u.id


# --- Disposición de señales ----------------------------------------------------

func test_block_layout() -> void:
	var cfg := TestData.default_operations()
	var rail := TestData.line_1_rail_configured(cfg)
	for direction in [FWD, BWD]:
		var rt := rail.running(direction)
		assert_eq(rt.signal_x[0], 0.0, "el primer cantón sale de la terminal")
		for k in rt.block_count():
			var length := rt.block_end(k) - rt.block_start(k)
			assert_true(length > 0.0 and length <= cfg.max_block_length_m + 1e-6, "cantón %d: %.0f m" % [k, length])
		assert_almost_eq(rt.block_end(rt.block_count() - 1), rt.length_m, 1e-9, "el último cantón llega a la terminal")
		# Señal de salida 10 m por delante de cada estación intermedia.
		var order := rt.station_order()
		for k in range(1, order.size() - 1):
			var expected := rt.stop_x[order[k]] + RunningTrack.SIGNAL_OFFSET_M
			var found := false
			for sx in rt.signal_x:
				if absf(sx - expected) < 1e-6:
					found = true
			assert_true(found, "señal de salida de %s" % rail.station_names[order[k]])
			assert_eq(rt.block_at(rt.stop_x[order[k]]), rt.block_at(expected) - 1, "el andén queda antes de su señal")


func test_shorter_blocks_mean_more_signals() -> void:
	var cfg := TestData.default_operations()
	var values := cfg.to_values()
	values["max_block_length_m"] = 200
	var fine := cfg.duplicate_config()
	fine.apply_values(values)
	var a := TestData.line_1_rail_configured(cfg).running(FWD).block_count()
	var b := TestData.line_1_rail_configured(fine).running(FWD).block_count()
	assert_true(b > a, "%d cantones con 200 m frente a %d con 500 m" % [b, a])
	assert_true(a >= 19, "al menos un cantón por interestación")


# --- Incidencias y bloqueo -------------------------------------------------------

func test_hold_only_applies_to_trains_in_trip() -> void:
	var sim := TestData.line_1_simulation()
	assert_false(sim.hold_unit("L1-T01", 60.0), "tren en terminal")
	assert_false(sim.hold_unit("NO-EXISTE", 60.0))
	sim.run_until(TestData.hms(5, 1))
	var u := _running_unit(sim, FWD, 0.0, 99999.0)
	assert_true(sim.hold_unit(u.id, 60.0))


func test_held_train_stops_followers_at_signals() -> void:
	var sim := TestData.line_1_simulation({}, true)
	sim.run_until(TestData.hms(5, 15))
	# Tren hacia Periférico Sur en mitad de la línea: se retiene 15 min.
	var leader := _running_unit(sim, FWD, 1500.0, 99999.0)
	assert_not_null(leader)
	assert_true(sim.hold_unit(leader.id, 900.0))
	var rt := sim.rail.running(FWD)
	var follower_held := false
	var stopped_leader_x := -1.0
	for i in 9000:  # 15 min, paso a paso
		sim.step()
		if i % 5 == 0:
			_assert_blocks_exclusive(sim)
		for u in sim.fleet.units:
			if u.held_at_signal and u.direction == FWD and u != leader:
				follower_held = true
				assert_eq(u.speed_mps, 0.0)
				# Se detiene ante la señal del cantón ocupado, nunca dentro de él.
				var x := rt.x_of(u.chainage_m)
				if rt.is_last_block(rt.block_at(x)):
					continue
				var next_signal := rt.block_start(rt.block_at(x) + 1)
				assert_almost_eq(next_signal - x, RunningTrack.SIGNAL_OFFSET_M, 0.05, "%s a 10 m de la señal" % u.id)
		if leader.speed_mps == 0.0 and stopped_leader_x < 0.0 and leader.state == TrainUnit.State.RUNNING:
			stopped_leader_x = rt.x_of(leader.chainage_m)
	assert_true(follower_held, "algún tren se detuvo en señal")
	assert_eq(sim.block_conflicts, 0)
	assert_true(_events(sim, RailSimulation.EVENT_SIGNAL_STOP).size() > 0)
	# Pasada la incidencia, la línea se recupera.
	sim.run_until(sim.clock.time_ms + 1_800_000)
	assert_eq(sim.fleet.count_held_at_signal(), 0, "sin trenes detenidos 30 min después")
	assert_eq(sim.block_conflicts, 0)


func test_departure_waits_while_first_block_is_occupied() -> void:
	var sim := TestData.line_1_simulation({}, true)
	sim.run_until(TestData.hms(5, 0, 10))
	var first := _running_unit(sim, FWD, 0.0, 200.0)
	assert_not_null(first, "primer tren saliendo de Auditorio")
	assert_eq(sim.rail.running(FWD).block_at(sim.rail.running(FWD).x_of(first.chainage_m)), 0)
	assert_true(sim.hold_unit(first.id, 480.0))
	sim.run_until(TestData.hms(5, 6, 30))
	assert_eq(sim.departures_delayed, 1, "la salida de las 05:06 espera")
	assert_eq(sim.pending_departures_count(), 1)
	assert_eq(_events(sim, RailSimulation.EVENT_DEPARTURE_HELD).size(), 1)
	sim.run_until(TestData.hms(5, 11))
	var times: Array[int] = []
	for e in _events(sim, RailSimulation.EVENT_DEPARTURE):
		if e["direction"] == FWD:
			times.append(e["time_ms"])
	assert_eq(times.size(), 2)
	assert_true(times[1] > TestData.hms(5, 8, 10), "sale cuando el primer cantón queda libre")
	assert_eq(sim.departures_missed, 0, "retenida, no cancelada")
	assert_eq(sim.block_conflicts, 0)


# --- Andenes de terminal -------------------------------------------------------

func _assert_platforms(sim: RailSimulation) -> void:
	for terminal in [0, 19]:
		var used := {}
		for u in sim.fleet.units:
			var at_platform: bool = u.platform >= 0 and u.station_index == terminal and \
				(u.state == TrainUnit.State.LAYOVER or u.state == TrainUnit.State.AVAILABLE)
			if at_platform:
				assert_false(used.has(u.platform), "andén %d de la terminal %d ocupado dos veces" % [u.platform, terminal])
				used[u.platform] = true
				assert_eq(u.track_index, u.platform)
				assert_almost_eq(u.chainage_m, sim.rail.platform_chainage(terminal, u.platform), 1e-9)
		assert_true(used.size() <= FleetManager.PLATFORMS_PER_TERMINAL)


func test_initial_trains_on_platforms_and_depot() -> void:
	var sim := TestData.line_1_simulation()
	_assert_platforms(sim)
	for terminal in [0, 19]:
		var on_platform := 0
		for u in sim.fleet.units:
			if u.station_index == terminal and u.platform >= 0:
				on_platform += 1
		assert_eq(on_platform, 2, "dos trenes en andén en la terminal %d" % terminal)
	assert_eq(sim.fleet.count_in_depot(), 12, "el resto en cochera")
	# Primero salen los trenes de andén.
	var first := sim.fleet.take_available(0, FWD)
	assert_true(first.platform >= 0)
	assert_eq(first.platform, sim.rail.track_index_for(FWD), "el de la vía de salida")


func test_arrival_waits_for_a_free_platform() -> void:
	# Regulación de 25 min con salidas cada 6 min: los dos andenes se llenan
	# de trenes en regulación y el siguiente espera en la señal de entrada.
	var sim := TestData.line_1_simulation({"terminal_layover_s": 1500}, true)
	sim.run_until(TestData.hms(5, 30))
	var waited := false
	for i in 3600:  # 60 min, muestreo cada segundo
		for k in 10:
			sim.step()
		_assert_platforms(sim)
		for u in sim.fleet.units:
			if u.held_at_signal and u.next_station_index == sim.rail.destination_index(u.direction):
				var rt := sim.rail.running(u.direction)
				var x := rt.x_of(u.chainage_m)
				if rt.is_last_block(rt.block_at(x) + 1) and u.reserved_platform < 0:
					waited = true
	assert_true(waited, "un tren esperó andén en la señal de entrada")
	assert_eq(sim.block_conflicts, 0)


func test_ready_trains_go_to_depot_to_free_platforms() -> void:
	# El servicio acaba a las 05:30: los trenes que siguen llegando liberan
	# andenes enviando a cochera a los que ya están listos.
	var sim := TestData.line_1_simulation({"service_end": "05:30"}, true)
	sim.run_until(TestData.hms(7, 0))
	assert_true(_events(sim, RailSimulation.EVENT_STABLED).size() > 0, "hubo trenes enviados a cochera")
	assert_true(sim.fleet.all_in_terminals(), "toda la flota terminó su viaje")
	assert_eq(sim.fleet.count_in_state(TrainUnit.State.AVAILABLE), 16)
	_assert_platforms(sim)
	assert_eq(sim.fleet.count_held_at_signal(), 0)


func test_crossing_into_other_platform_reserves_departure_block() -> void:
	var sim := TestData.line_1_simulation({"terminal_layover_s": 600}, true)
	var crossed := 0
	sim.run_until(TestData.hms(5, 0))
	for i in 9000:  # 90 min, muestreo cada segundo
		for k in 10:
			sim.step()
		for u in sim.fleet.units:
			if u.is_in_trip() and u.reserved_platform >= 0 and u.reserved_platform != u.track_index:
				crossed += 1
				var occ := sim.block_occupancy(-u.direction)
				assert_eq(occ[0], u.id, "%s reserva el primer cantón de salida" % u.id)
	assert_true(crossed > 0, "algún tren entró por el andén de la otra vía")
	assert_eq(sim.block_conflicts, 0)


func test_incidents_are_deterministic() -> void:
	var runs: Array = []
	for r in 2:
		var sim := TestData.line_1_simulation()
		sim.run_until(TestData.hms(5, 20))
		var u := _running_unit(sim, BWD, 2000.0, 99999.0)
		sim.hold_unit(u.id, 400.0)
		sim.run_until(TestData.hms(6, 0))
		var state := [sim.departures_done, sim.departures_delayed]
		for unit in sim.fleet.units:
			state.append([unit.id, unit.state, unit.chainage_m, unit.speed_mps, unit.held_at_signal, unit.platform])
		runs.append(state)
	assert_eq(runs[0], runs[1])
