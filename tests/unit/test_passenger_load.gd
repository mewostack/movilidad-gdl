extends TestCase
## Pruebas de carga: un día completo de la Línea 1 con 10 000, 50 000 y
## 100 000 pasajeros generados sobre un servicio sintético (sin la simulación
## ferroviaria, para medir sólo el modelo de pasajeros). Comprueban la
## conservación y la capacidad, e imprimen las mediciones (tiempo, memoria,
## grupos activos y eventos). Para el día integrado con trenes, véase
## tools/benchmark_passengers.gd.

const BASE_DAILY_TRIPS := 145_000.0  # perfil laborable del escenario


func _run_day(target_pax: int) -> Dictionary:
	var mem0 := OS.get_static_memory_usage()
	var cfg := TestData.demand_config({"intensity": target_pax / BASE_DAILY_TRIPS})
	var ps := PassengerSimulation.new(TestData.line_1_service_network(), TestData.demand_scenario(), cfg)
	var service := SyntheticService.new(ps)
	var t0 := Time.get_ticks_usec()
	service.start(0, "2027-01-04")
	var peak_mem := 0
	var over_capacity := 0
	var gaps := 0
	for h in range(1, 25):
		ps.advance_to(mini(h * SimTime.MS_PER_HOUR, SimTime.MS_PER_DAY - 1))
		peak_mem = maxi(peak_mem, OS.get_static_memory_usage() - mem0)
		if ps.conservation_gap() != 0:
			gaps += 1
		for v in ps.vehicle_count:
			if ps.vehicle_load(v) > ps.vehicle_maximum[v]:
				over_capacity += 1
	var elapsed_ms := (Time.get_ticks_usec() - t0) / 1000.0
	var result := {
		"ps": ps,
		"elapsed_ms": elapsed_ms,
		"peak_mem": peak_mem,
		"gaps": gaps,
		"over_capacity": over_capacity,
	}
	print("           carga %6d pax: generados %d · completados %d · no atendidos %d · %.0f ms · memoria +%.2f MiB · grupos pico %d · creados %d · eventos %d" % [
		target_pax, ps.generated_total(), ps.completed_total(), ps.unserved_total(), elapsed_ms,
		peak_mem / 1048576.0, ps.store.peak_alive_cohorts, ps.store.cohorts_created, ps.events_processed])
	return result


func _check(r: Dictionary, target_pax: int) -> void:
	var ps: PassengerSimulation = r.ps
	assert_eq(r.gaps, 0, "conservación en cada hora")
	assert_eq(r.over_capacity, 0, "capacidad máxima respetada")
	assert_no_errors(ps.audit(), "auditoría al final del día")
	assert_almost_eq(float(ps.generated_total()), float(target_pax), 5.0 * sqrt(target_pax) + 0.002 * target_pax, "pasajeros generados")
	assert_eq(ps.generated_total(), ps.in_access_total() + ps.waiting_total() + ps.onboard_total() + ps.completed_total() + ps.unserved_total())
	assert_true(ps.completed_total() > 0.95 * ps.generated_total(), "la gran mayoría completa su viaje")
	# Los grupos activos se mantienen muy por debajo de los pasajeros: no hay
	# un objeto por pasajero.
	assert_true(ps.store.peak_alive_cohorts < ps.generated_total() / 10, "grupos activos acotados (%d)" % ps.store.peak_alive_cohorts)


func test_load_10k_passengers() -> void:
	_check(_run_day(10_000), 10_000)


func test_load_50k_passengers() -> void:
	_check(_run_day(50_000), 50_000)


func test_load_100k_passengers() -> void:
	_check(_run_day(100_000), 100_000)
