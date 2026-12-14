extends TestCase
## Pasajeros sobre la simulación ferroviaria de la Línea 1: conservación,
## capacidad, equivalencia entre velocidades, reproducibilidad y ausencia de
## regresiones en la operación de 0.1/0.2 (puntos 3, 4, 10, 15 y 16).


## Huella del estado de los pasajeros: si dos ejecuciones coinciden en todo
## esto, procesaron los mismos eventos con los mismos resultados.
func _digest(w: Dictionary) -> Array:
	var ps: PassengerSimulation = w.passengers
	var sim: RailSimulation = w.sim
	var loads := []
	for v in ps.vehicle_count:
		loads.append(ps.vehicle_load(v))
	return [sim.clock.time_ms, ps.now_ms, ps.generated_total(), ps.in_access_total(), ps.waiting_total(),
		ps.onboard_total(), ps.completed_total(), ps.unserved_total(), ps.events_processed,
		ps.events_by_kind, ps.stats.wait_ms, ps.stats.denied, ps.store.cohorts_created,
		ps.store.merges, ps.store.splits, loads, ps.stop_waiting]


func _rail_state(sim: RailSimulation) -> Array:
	var out := [sim.clock.time_ms, sim.departures_done, sim.departures_missed, sim.block_conflicts]
	for u in sim.fleet.units:
		out.append([u.id, u.state, u.direction, u.chainage_m, u.speed_mps, u.station_index])
	return out


func test_vehicles_take_capacity_from_vehicle_type_and_cars() -> void:
	var w := TestData.line_1_with_passengers(TestData.fleet({2: 10, 3: 6}))
	var ps: PassengerSimulation = w.passengers
	var sim: RailSimulation = w.sim
	var car := TestData.light_rail_car()
	assert_eq(ps.vehicle_count, sim.fleet.units.size(), "un vehículo de pasajeros por tren")
	for i in sim.fleet.units.size():
		var u := sim.fleet.units[i]
		assert_eq(ps.vehicle_names[i], u.id)
		assert_eq(ps.vehicle_nominal[i], car.nominal_for(u.cars), "capacidad nominal por vagones")
		assert_eq(ps.vehicle_maximum[i], car.maximum_for(u.cars), "capacidad máxima por vagones")
	assert_eq(ps.queue_count, 38, "20 estaciones × 2 sentidos, sin cola en la última parada")


func test_morning_conserves_passengers_and_respects_capacity() -> void:
	# Con el doble de demanda, para que haya trenes llenos.
	var w := TestData.line_1_with_passengers({}, {"intensity": 2.0})
	var ps: PassengerSimulation = w.passengers
	var sim: RailSimulation = w.sim
	var over := 0
	var full_seen := false
	var max_onboard_seen := 0
	while sim.clock.time_ms < TestData.hms(8, 30):
		sim.run_until(sim.clock.time_ms + 300_000)
		assert_eq(ps.conservation_gap(), 0, "conservación a las %s" % sim.clock.formatted_time())
		var onboard := 0
		for v in ps.vehicle_count:
			var load := ps.vehicle_load(v)
			onboard += load
			if load > ps.vehicle_maximum[v]:
				over += 1
			if load == ps.vehicle_maximum[v]:
				full_seen = true
		max_onboard_seen = maxi(max_onboard_seen, onboard)
		assert_eq(onboard, ps.onboard_total(), "a bordo = suma de los trenes")
	assert_eq(over, 0, "ningún tren supera su capacidad máxima")
	assert_no_errors(ps.audit(), "auditoría tras la mañana")
	assert_true(full_seen, "hubo trenes llenos (capacidad máxima alcanzada)")
	assert_true(ps.stats.denied > 0, "hubo pasajeros que no pudieron abordar")
	assert_true(ps.completed_total() > 10_000, "viajes completados (%d)" % ps.completed_total())
	assert_true(ps.stats.average_occupancy() > 0.0)
	assert_eq(ps.generated_total(), ps.in_access_total() + ps.waiting_total() + ps.onboard_total() + ps.completed_total() + ps.unserved_total())
	assert_eq(sim.block_conflicts, 0, "los pasajeros no alteran el bloqueo")


func test_equivalent_results_at_every_speed() -> void:
	var target := TestData.hms(6, 0)
	var reference := TestData.line_1_with_passengers()
	(reference.sim as RailSimulation).run_until(target)
	var expected := _digest(reference)
	assert_true(expected[2] > 1000, "hay pasajeros generados")
	var deltas := [1.0 / 60.0, 1.0 / 144.0, 0.05, 1.0 / 30.0, 0.0123]
	for speed: int in [1, 2, 5, 10, 30]:
		var w := TestData.line_1_with_passengers()
		var sim: RailSimulation = w.sim
		sim.clock.set_speed_multiplier(speed)
		sim.clock.start()
		# Fotogramas irregulares a la velocidad elegida; el último tramo,
		# hasta el mismo instante, con pasos exactos.
		var i := 0
		var stop_at: int = target - SimulationClock.STEP_MS * speed * 40
		while sim.clock.time_ms < stop_at:
			sim.advance(deltas[i % deltas.size()])
			i += 1
		sim.run_until(target)
		assert_eq(_digest(w), expected, "resultados a %dx iguales a la referencia" % speed)


func test_same_seed_reproduces_and_other_seed_differs() -> void:
	var target := TestData.hms(6, 30)
	var a := TestData.line_1_with_passengers()
	var b := TestData.line_1_with_passengers()
	var c := TestData.line_1_with_passengers({}, {"seed": 777})
	for w in [a, b, c]:
		(w.sim as RailSimulation).run_until(target)
	assert_eq(_digest(a), _digest(b), "misma semilla, mismos resultados")
	assert_ne(_digest(a), _digest(c), "otra semilla, otra muestra")
	var pa: PassengerSimulation = a.passengers
	var pc: PassengerSimulation = c.passengers
	assert_almost_eq(float(pc.generated_total()), float(pa.generated_total()), 6.0 * sqrt(pa.generated_total()), "misma demanda esperada")


func test_generated_demand_does_not_depend_on_operation() -> void:
	var target := TestData.hms(7, 0)
	var base := TestData.line_1_with_passengers()
	var sparse := TestData.line_1_with_passengers({"headway_s": 900}.merged(TestData.fleet({2: 8})))
	(base.sim as RailSimulation).run_until(target)
	(sparse.sim as RailSimulation).run_until(target)
	var pb: PassengerSimulation = base.passengers
	var psp: PassengerSimulation = sparse.passengers
	assert_eq(psp.generated_total(), pb.generated_total(), "la generación no depende de los trenes")
	assert_eq(psp.stats.stop_generated, pb.stats.stop_generated, "ni por estación")
	assert_true(psp.waiting_total() > pb.waiting_total(), "con menos servicio espera más gente")
	assert_eq(psp.conservation_gap(), 0)


func test_rail_operation_is_unchanged_by_passengers() -> void:
	var target := TestData.hms(7, 0)
	var plain := TestData.line_1_simulation()
	var w := TestData.line_1_with_passengers({}, {"intensity": 3.0})
	plain.run_until(target)
	(w.sim as RailSimulation).run_until(target)
	assert_eq(_rail_state(w.sim), _rail_state(plain), "misma operación con y sin pasajeros")


func test_reset_day_restarts_passengers() -> void:
	var w := TestData.line_1_with_passengers()
	var sim: RailSimulation = w.sim
	var ps: PassengerSimulation = w.passengers
	sim.run_until(TestData.hms(6, 0))
	assert_true(ps.generated_total() > 0)
	sim.reset_day()
	assert_eq(ps.generated_total(), 0, "día nuevo sin pasajeros")
	assert_eq(ps.store.alive_cohorts, 0)
	assert_eq(ps.now_ms, RailDemandAdapter.absolute_ms(sim))
	sim.run_until(TestData.hms(6, 0))
	var again := TestData.line_1_with_passengers()
	(again.sim as RailSimulation).run_until(TestData.hms(6, 0))
	assert_eq(_digest(w), _digest(again), "reiniciar reproduce el mismo día")


func test_passengers_cross_midnight_without_loss() -> void:
	# Sólo pasajeros (sin trenes): el cambio de día conserva a quienes esperan.
	var ps := TestData.toy_passengers([], {}, "gravitacional", 20_000.0)
	ps.set_vehicles(PackedStringArray(), PackedInt32Array(), PackedInt32Array())
	ps.reset(TestData.hms(23, 0), "2027-01-08")  # viernes
	ps.advance_to(TestData.hms(23, 59))
	var waiting := ps.waiting_total()
	assert_true(waiting > 0, "hay gente esperando antes de medianoche")
	ps.advance_to(SimTime.MS_PER_DAY + TestData.hms(0, 1))
	assert_eq(ps.current_day, 1, "día siguiente")
	assert_eq(ps.stats.day_profile_name, ps.scenario.day_profiles[ps.scenario.day_profile_for_weekday(6)].name, "perfil del sábado")
	assert_eq(ps.conservation_gap(), 0)
	assert_no_errors(ps.audit())
