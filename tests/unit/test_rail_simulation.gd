extends TestCase
## Simulación ferroviaria de la L1 (puntos 1–7, 10 y 11 de la especificación).
## Todas las pruebas avanzan la simulación por pasos: no hay esperas reales.

const FWD := LineTrack.FORWARD
const BWD := LineTrack.BACKWARD


func _events(sim: RailSimulation, kind: String, unit_id: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in sim.events:
		if e["kind"] == kind and (unit_id.is_empty() or e["unit"] == unit_id):
			out.append(e)
	return out


## Primera unidad que sale en `direction` y los eventos de ese viaje.
func _first_trip(sim: RailSimulation, direction: int) -> String:
	for e in _events(sim, RailSimulation.EVENT_DEPARTURE):
		if e["direction"] == direction:
			return e["unit"]
	return ""


# 1. Creación de unidades ------------------------------------------------------

func test_units_are_created_from_config() -> void:
	var sim := TestData.line_1_simulation()
	var units := sim.fleet.units
	assert_eq(units.size(), 16)
	var ids := {}
	for u in units:
		ids[u.id] = true
		assert_eq(u.line_id, "L1")
		assert_eq(u.state, TrainUnit.State.AVAILABLE)
		assert_almost_eq(u.max_speed_mps, 70.0 / 3.6, 1e-6)
		assert_eq(u.dwell_time_s, 25.0)
	assert_eq(ids.size(), 16, "identificadores únicos")
	assert_true(ids.has("L1-T01") and ids.has("L1-T16"))
	assert_eq(sim.fleet.count_available_at(0), 8, "8 en Auditorio")
	assert_eq(sim.fleet.count_available_at(19), 8, "8 en Periférico Sur")


func test_units_follow_fleet_composition() -> void:
	# Composición predeterminada: 10 trenes de 2 vagones y 6 de 3.
	var sim := TestData.line_1_simulation()
	assert_eq(sim.fleet.count_by_cars(), {2: 10, 3: 6})
	assert_eq(sim.config.total_cars(), 38)
	assert_eq(sim.fleet.get_unit("L1-T01").cars, 2, "numerados de menos a más vagones")
	assert_eq(sim.fleet.get_unit("L1-T10").cars, 2)
	assert_eq(sim.fleet.get_unit("L1-T11").cars, 3)
	assert_eq(sim.fleet.get_unit("L1-T16").cars, 3)
	# Cada terminal recibe trenes de ambas composiciones.
	for terminal in [0, 19]:
		var by_cars := {}
		for u in sim.fleet.units:
			if u.station_index == terminal:
				by_cars[u.cars] = by_cars.get(u.cars, 0) + 1
		assert_eq(by_cars, {2: 5, 3: 3}, "reparto en la terminal %d" % terminal)


func test_custom_composition() -> void:
	var sim := TestData.line_1_simulation(TestData.fleet({1: 3, 3: 4}))
	assert_eq(sim.fleet.units.size(), 7)
	assert_eq(sim.config.fleet_size, 7)
	assert_eq(sim.fleet.count_by_cars(), {1: 3, 3: 4})
	assert_eq(sim.config.total_cars(), 15)
	assert_almost_eq(sim.config.train_length_m(3), 90.0, 1e-6)
	# Los vagones se conservan al circular, regular y reutilizar la unidad.
	sim.run_until(TestData.hms(9, 0))
	assert_eq(sim.fleet.count_by_cars(), {1: 3, 3: 4})


func test_odd_fleet_extra_unit_goes_to_far_terminal() -> void:
	var sim := TestData.line_1_simulation(TestData.fleet({2: 5}))
	assert_eq(sim.fleet.count_available_at(0), 2)
	assert_eq(sim.fleet.count_available_at(19), 3)


# 2. Movimiento en ambos sentidos ----------------------------------------------

func test_movement_in_both_directions_follows_track() -> void:
	var sim := TestData.line_1_simulation()
	sim.run_until(TestData.hms(5, 0))
	var last := {}
	var trip := {}
	for i in 180:  # 30 minutos, muestreo cada 10 s
		sim.run_until(sim.clock.time_ms + 10000)
		for u in sim.fleet.units:
			assert_between(u.chainage_m, 0.0, sim.rail.tracks[u.track_index].length_m, "%s dentro de la vía" % u.id)
			if not u.is_in_trip():
				last.erase(u.id)
				continue
			if last.has(u.id) and trip[u.id] == u.trip_id:
				var delta: float = (u.chainage_m - last[u.id]) * u.direction
				assert_true(delta >= -1e-6, "%s no retrocede en su viaje" % u.id)
			last[u.id] = u.chainage_m
			trip[u.id] = u.trip_id
	var forward_moving := 0
	var backward_moving := 0
	for u in sim.fleet.units:
		if u.is_in_trip():
			if u.direction == FWD:
				forward_moving += 1
			else:
				backward_moving += 1
	assert_true(forward_moving > 0 and backward_moving > 0, "circulación en ambos sentidos")


# 3. Llegada a todas las estaciones y 4. permanencia ---------------------------

func _check_full_trip(direction: int) -> void:
	var sim := TestData.line_1_simulation({}, true)
	sim.run_until(TestData.hms(5, 40))
	var unit_id := _first_trip(sim, direction)
	assert_ne(unit_id, "")
	var arrivals := _events(sim, RailSimulation.EVENT_ARRIVAL, unit_id)
	var expected: Array[int] = []
	var idx := sim.rail.origin_index(direction) + direction
	while idx >= 0 and idx < 20:
		expected.append(idx)
		idx += direction
	var visited: Array[int] = []
	for e in arrivals.slice(0, expected.size()):
		visited.append(e["station"])
	assert_eq(visited, expected, "para en todas las estaciones, en orden")
	# Permanencia: la salida de cada estación intermedia es 25 s después de la llegada.
	var station_departures := _events(sim, RailSimulation.EVENT_STATION_DEPARTURE, unit_id)
	assert_eq(station_departures.size(), 18, "18 estaciones intermedias")
	for i in 18:
		assert_eq(station_departures[i]["station"], arrivals[i]["station"])
		assert_eq(station_departures[i]["time_ms"] - arrivals[i]["time_ms"], 25000, "permanencia en %s" % sim.rail.station_names[arrivals[i]["station"]])


func test_full_trip_forward_stops_at_every_station() -> void:
	_check_full_trip(FWD)


func test_full_trip_backward_stops_at_every_station() -> void:
	_check_full_trip(BWD)


func test_dwelling_train_is_stopped_at_station() -> void:
	var sim := TestData.line_1_simulation()
	sim.run_until(TestData.hms(5, 10))
	var seen := 0
	for i in 120:  # 20 min, muestreo cada 10 s
		sim.run_until(sim.clock.time_ms + 10000)
		for u in sim.fleet.units:
			if u.state == TrainUnit.State.DWELLING:
				seen += 1
				assert_eq(u.speed_mps, 0.0)
				assert_eq(u.chainage_m, sim.rail.tracks[u.track_index].station_chainage[u.station_index])
				assert_eq(u.track_index, sim.rail.track_index_for(u.direction), "en la vía de su sentido")
	assert_true(seen > 0, "se observaron trenes detenidos en estación")


# 5. Cambio de sentido en terminales -------------------------------------------

func test_reversal_at_terminal_with_layover() -> void:
	var sim := TestData.line_1_simulation({}, true)
	sim.run_until(TestData.hms(6, 30))
	var unit_id := _first_trip(sim, FWD)
	var ends := _events(sim, RailSimulation.EVENT_TRIP_END, unit_id)
	assert_true(ends.size() >= 1, "completa el viaje")
	var end_e := ends[0]
	assert_eq(end_e["station"], 19, "termina en Periférico Sur")
	assert_eq(end_e["direction"], BWD, "cambia de sentido")
	# Siguiente salida de la unidad: desde Periférico Sur, sentido inverso,
	# no antes de completar la regulación (240 s).
	var next_dep: Dictionary = {}
	for e in _events(sim, RailSimulation.EVENT_DEPARTURE, unit_id):
		if e["time_ms"] > end_e["time_ms"]:
			next_dep = e
			break
	assert_false(next_dep.is_empty(), "inicia el regreso")
	assert_eq(next_dep["station"], 19)
	assert_eq(next_dep["direction"], BWD)
	assert_true(next_dep["time_ms"] - end_e["time_ms"] >= 240000, "respeta la regulación")


func test_layover_then_available() -> void:
	var sim := TestData.line_1_simulation()
	# La unidad que cubre la primera salida desde Auditorio.
	var unit := sim.fleet.take_available(0, FWD)
	sim.run_until(TestData.hms(5, 0) + int(sim.one_way_time_s(FWD) * 1000) + 1000)
	assert_eq(unit.state, TrainUnit.State.LAYOVER)
	assert_eq(unit.station_index, 19)
	sim.run_until(sim.clock.time_ms + 240000)
	assert_true(unit.state == TrainUnit.State.AVAILABLE or unit.state == TrainUnit.State.RUNNING)


# 6. Salidas según la frecuencia -----------------------------------------------

func test_departure_times_from_frequency() -> void:
	var times := ServiceSchedule.departure_times(TestData.hms(5, 0), TestData.hms(23, 0), 360000)
	assert_eq(times.size(), 181)
	assert_eq(times[0], TestData.hms(5, 0))
	assert_eq(times[-1], TestData.hms(23, 0))
	assert_eq(times[1] - times[0], 360000)
	var sim := TestData.line_1_simulation()
	assert_eq(sim.scheduled_departures_count(), 362, "181 por sentido")


func test_departures_happen_at_scheduled_times() -> void:
	var sim := TestData.line_1_simulation({"headway_s": 300}, true)
	sim.run_until(TestData.hms(6, 0))
	for direction in [FWD, BWD]:
		var times: Array[int] = []
		for e in _events(sim, RailSimulation.EVENT_DEPARTURE):
			if e["direction"] == direction:
				times.append(e["time_ms"])
		assert_eq(times.size(), 13, "05:00–06:00 cada 5 min")
		for i in times.size():
			assert_eq(times[i], TestData.hms(5, 0) + i * 300000)
	assert_almost_eq(sim.average_observed_interval_s(), 300.0, 1e-6)


# 7. Administración de unidades ------------------------------------------------

func test_required_units_formula() -> void:
	var sim := TestData.line_1_simulation()
	var t_fwd := sim.one_way_time_s(FWD)
	var t_bwd := sim.one_way_time_s(BWD)
	assert_between(t_fwd, 1800.0, 2200.0, "viaje de ~34 min con los parámetros predeterminados")
	assert_between(t_bwd, 1800.0, 2200.0)
	assert_eq(sim.required_units(), int(ceil((t_fwd + 240.0) / 360.0)) + int(ceil((t_bwd + 240.0) / 360.0)))
	assert_true(sim.is_fleet_sufficient())


func test_sufficient_fleet_covers_all_departures() -> void:
	var sim := TestData.line_1_simulation()
	sim.run_until(TestData.hms(8, 0))
	assert_eq(sim.departures_missed, 0)
	assert_eq(sim.departures_done, 62)


func test_insufficient_fleet_never_creates_units() -> void:
	var sim := TestData.line_1_simulation(TestData.fleet({2: 4}), true)
	assert_false(sim.is_fleet_sufficient())
	sim.run_until(TestData.hms(5, 0))
	for i in 120:
		sim.run_until(sim.clock.time_ms + 60000)
		assert_eq(sim.fleet.units.size(), 4)
		var in_trip := 0
		for u in sim.fleet.units:
			if u.is_in_trip():
				in_trip += 1
		assert_true(in_trip <= 4)
	assert_true(sim.departures_missed > 0, "informa salidas no cubiertas")
	assert_eq(_events(sim, RailSimulation.EVENT_MISSED).size(), sim.departures_missed)
	assert_eq(sim.departures_done + sim.departures_missed, 42, "05:00–07:00, ambos sentidos")


func test_unit_reused_after_trip() -> void:
	var sim := TestData.line_1_simulation({}, true)
	sim.run_until(TestData.hms(7, 0))
	var trips_by_unit := {}
	for e in _events(sim, RailSimulation.EVENT_DEPARTURE):
		trips_by_unit[e["unit"]] = trips_by_unit.get(e["unit"], 0) + 1
	var reused := 0
	for id in trips_by_unit:
		if trips_by_unit[id] > 1:
			reused += 1
	assert_true(reused > 0, "las unidades vuelven a servicio tras su viaje")
	assert_true(trips_by_unit.size() <= 16)


func test_reset_day_restores_initial_state() -> void:
	var sim := TestData.line_1_simulation()
	sim.run_until(TestData.hms(6, 0))
	sim.reset_day()
	assert_eq(sim.clock.formatted_time(), "04:55:00")
	assert_eq(sim.departures_done, 0)
	assert_eq(sim.fleet.count_in_state(TrainUnit.State.AVAILABLE), 16)


func test_apply_config_changes_fleet_and_frequency() -> void:
	var sim := TestData.line_1_simulation()
	var cfg := sim.config.duplicate_config()
	var values := cfg.to_values()
	values.merge(TestData.fleet({3: 10}), true)
	values["headway_s"] = 600
	cfg.apply_values(values)
	sim.apply_config(cfg)
	assert_eq(sim.fleet.units.size(), 10)
	assert_eq(sim.scheduled_departures_count(), 2 * 109)


# 10. Independencia de los FPS ---------------------------------------------------

func _state(sim: RailSimulation) -> Array:
	var out := [sim.clock.time_ms, sim.departures_done]
	for u in sim.fleet.units:
		out.append([u.id, u.state, u.direction, u.chainage_m, u.speed_mps, u.station_index])
	return out


func test_movement_is_independent_of_frame_rate() -> void:
	var a := TestData.line_1_simulation()
	var b := TestData.line_1_simulation()
	for sim in [a, b]:
		sim.clock.set_speed_multiplier(30)
		sim.clock.start()
	for i in 32 * 30:      # 30 s reales a 32 FPS
		a.advance(1.0 / 32.0)
	for i in 128 * 30:     # 30 s reales a 128 FPS
		b.advance(1.0 / 128.0)
	assert_eq(a.clock.time_ms, TestData.hms(4, 55) + 900000, "15 min simulados")
	assert_eq(_state(a), _state(b), "mismo estado con distintos FPS")


func test_irregular_frames_match_reference() -> void:
	var irregular := TestData.line_1_simulation()
	irregular.clock.set_speed_multiplier(30)
	irregular.clock.start()
	var deltas := [0.004, 0.016, 0.033, 0.051, 0.008, 0.1, 0.017]
	var i := 0
	while irregular.clock.time_ms < TestData.hms(5, 20):
		irregular.advance(deltas[i % deltas.size()])
		i += 1
	var reference := TestData.line_1_simulation()
	reference.run_until(irregular.clock.time_ms)
	assert_eq(_state(irregular), _state(reference), "fotogramas irregulares = referencia")


# 11. Sin trenes duplicados ni superpuestos -------------------------------------

func test_no_duplicate_or_overlapping_trains() -> void:
	var sim := TestData.line_1_simulation()
	sim.run_until(TestData.hms(5, 0))
	var min_gap := INF
	for i in 300:  # 2.5 h, muestreo cada 30 s
		sim.run_until(sim.clock.time_ms + 30000)
		var trips := {}
		for u in sim.fleet.units:
			if not u.trip_id.is_empty():
				assert_false(trips.has(u.trip_id), "viaje %s asignado a dos unidades" % u.trip_id)
				trips[u.trip_id] = u.id
		for direction in [FWD, BWD]:
			var positions: Array[float] = []
			for u in sim.fleet.units:
				if u.is_in_trip() and u.direction == direction:
					positions.append(u.chainage_m)
			positions.sort()
			for k in range(1, positions.size()):
				min_gap = minf(min_gap, positions[k] - positions[k - 1])
	assert_true(min_gap > 300.0, "separación mínima entre trenes del mismo sentido: %.0f m" % min_gap)
