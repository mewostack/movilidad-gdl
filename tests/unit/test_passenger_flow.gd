extends TestCase
## Espera, abordaje, descenso, capacidad, políticas, abandono y orden de los
## eventos, sobre una red mínima (A–B–C–D) con vehículos manejados a mano
## (puntos 6–14 de las pruebas de 0.3).

const S := CohortStore.State
const A := 0
const B := 1
const C := 2
const D := 3
const TO_D := 0  # patrón A→D
const TO_A := 1  # patrón D→A


func _world(overrides: Dictionary = {}, nominal: int = 100, maximum: int = 150) -> PassengerSimulation:
	var ps := TestData.toy_passengers([], overrides)
	ps.set_vehicles(PackedStringArray(["V1", "V2"]), PackedInt32Array([nominal, nominal]), PackedInt32Array([maximum, maximum]))
	ps.reset(0, "2027-01-04")
	ps.set_vehicle_pattern(0, TO_D)
	ps.set_vehicle_pattern(1, TO_D)
	return ps


## El vehículo `v` llega a `stop` en `t` y sale `dwell` ms después.
func _visit(ps: PassengerSimulation, v: int, stop: int, t: int, dwell: int = 0) -> void:
	ps.vehicle_arrival(v, stop, t)
	ps.vehicle_departure(v, stop, t + dwell)
	ps.advance_to(t + dwell)


func _check(ps: PassengerSimulation) -> void:
	assert_eq(ps.conservation_gap(), 0, "conservación de pasajeros")
	assert_no_errors(ps.audit(), "auditoría")


func test_boarding_travel_and_alighting_at_destination() -> void:
	var ps := _world()
	ps.spawn_group(A, C, 30, 0)
	ps.advance_to(0)
	assert_eq(ps.waiting_at(A), 30, "esperan en A")
	_visit(ps, 0, A, 100_000)
	assert_eq(ps.waiting_at(A), 0)
	assert_eq(ps.vehicle_load(0), 30, "a bordo")
	assert_eq(ps.store.state_pax[S.TRAVELING], 30, "viajando tras la salida")
	_visit(ps, 0, B, 200_000, 20_000)
	assert_eq(ps.vehicle_load(0), 30, "no bajan antes de su destino")
	_visit(ps, 0, C, 300_000, 20_000)
	assert_eq(ps.vehicle_load(0), 0, "bajan en su destino")
	assert_eq(ps.completed_total(), 30, "viajes completados")
	assert_eq(ps.stats.stop_alighted[C], 30)
	assert_eq(ps.stats.stop_boarded[A], 30)
	assert_eq(ps.store.alive_cohorts, 0, "los grupos completados se eliminan")
	assert_eq(ps.vehicle_boarded[0], 30)
	assert_eq(ps.vehicle_alighted[0], 30)
	_check(ps)


func test_waiting_time_is_measured_from_platform_arrival() -> void:
	var ps := _world()
	ps.spawn_group(A, D, 10, 60_000)   # llega al andén a los 60 s
	ps.advance_to(30_000)
	ps.spawn_group(A, D, 20, 90_000)   # llega a los 120 s
	_visit(ps, 0, A, 300_000)
	# Esperas: 10 × 240 s + 20 × 180 s = 6000 s → 200 s de media.
	assert_almost_eq(ps.stats.average_wait_s(), 200.0, 1e-6, "espera media")
	assert_almost_eq(ps.stats.stop_average_wait_s(A), 200.0, 1e-6)
	assert_eq(ps.stats.stop_wait_max_ms[A], 240_000, "espera máxima")
	assert_eq(ps.stats.wait_max_ms, 240_000)
	_check(ps)


func test_partial_boarding_splits_group_and_counts_denied() -> void:
	var ps := _world({}, 150, 200)
	ps.spawn_group(A, D, 350, 0)
	ps.advance_to(0)
	_visit(ps, 0, A, 60_000, 25_000)
	assert_eq(ps.vehicle_load(0), 200, "suben 200: la capacidad máxima")
	assert_eq(ps.waiting_at(A), 150, "150 siguen esperando")
	assert_eq(ps.stats.stop_denied[A], 150, "150 no pudieron abordar")
	assert_eq(ps.store.splits, 1, "el grupo se dividió")
	_check(ps)
	_visit(ps, 1, A, 400_000)
	assert_eq(ps.vehicle_load(1), 150, "el siguiente vehículo lleva al resto")
	assert_eq(ps.waiting_at(A), 0)
	_check(ps)


func test_capacity_is_never_exceeded_and_boarding_is_fifo() -> void:
	var ps := _world()  # máximo 150
	ps.spawn_group(A, C, 120, 0)
	ps.advance_to(10_000)
	ps.spawn_group(A, D, 60, 0)
	ps.advance_to(10_000)
	_visit(ps, 0, A, 100_000)
	assert_eq(ps.vehicle_load(0), 150, "lleno hasta la capacidad máxima")
	var left := ps.waiting_by_destination(A)
	assert_eq(left, {D: 30}, "el primero en llegar sube entero; del segundo quedan 30")
	assert_true(ps.vehicle_ratio(0) > 1.0, "por encima de la capacidad nominal")
	assert_eq(ps.scenario.vehicle_levels[ps.vehicle_level(0)].id, "saturada")
	_check(ps)


func test_alighting_frees_capacity_before_boarding() -> void:
	var ps := _world()
	ps.spawn_group(A, B, 150, 0)
	ps.advance_to(0)
	_visit(ps, 0, A, 10_000)
	assert_eq(ps.vehicle_load(0), 150, "lleno al salir de A")
	ps.spawn_group(B, D, 100, 0)
	ps.advance_to(50_000)
	_visit(ps, 0, B, 100_000, 20_000)
	assert_eq(ps.completed_total(), 150, "bajan los 150")
	assert_eq(ps.vehicle_load(0), 100, "y después suben los 100 que esperaban")
	assert_eq(ps.stats.stop_denied[B], 0, "nadie se queda por falta de espacio")
	_check(ps)


func test_proportional_policy_shares_capacity() -> void:
	var ps := _world({"boarding_policy": "proporcional"}, 150, 200)
	ps.spawn_group(A, C, 100, 0)
	ps.advance_to(1_000)
	ps.spawn_group(A, D, 300, 0)
	ps.advance_to(1_000)
	_visit(ps, 0, A, 100_000)
	assert_eq(ps.vehicle_load(0), 200)
	assert_eq(ps.onboard_by_destination(0), {C: 50, D: 150}, "reparto proporcional al tamaño de cada grupo")
	_check(ps)


func test_equivalent_arrivals_merge_into_one_group() -> void:
	var ps := _world({"merge_window_s": 60})
	ps.spawn_group(A, D, 5, 0)
	ps.advance_to(10_000)
	ps.spawn_group(A, D, 7, 0)   # mismo destino, 10 s después: se fusiona
	ps.spawn_group(A, C, 3, 0)   # otro destino: grupo propio
	ps.advance_to(10_000)
	var q := ps.queue_for(A, TO_D)
	assert_eq(ps.store.list_cohorts[q], 2, "dos grupos en el andén")
	assert_eq(ps.store.list_pax[q], 15)
	ps.advance_to(200_000)
	ps.spawn_group(A, D, 4, 0)   # fuera de la ventana de fusión
	ps.advance_to(200_000)
	assert_eq(ps.store.list_cohorts[q], 3)
	assert_eq(ps.store.merges, 1)
	_check(ps)


func test_onboard_groups_with_same_route_merge() -> void:
	var ps := _world()
	ps.spawn_group(A, D, 5, 0)
	ps.advance_to(0)
	ps.vehicle_arrival(0, A, 100_000)
	ps.advance_to(100_000)
	ps.spawn_group(A, D, 6, 0)  # llega durante la parada: sube al salir
	ps.vehicle_departure(0, A, 120_000)
	ps.advance_to(120_000)
	assert_eq(ps.vehicle_load(0), 11)
	assert_eq(ps.store.list_cohorts[ps.queue_count + 0], 1, "un solo grupo a bordo para la misma ruta")
	_check(ps)


func test_waiting_passengers_give_up_after_max_wait() -> void:
	var ps := _world({"max_wait_s": 300})
	ps.spawn_group(A, D, 25, 0)
	ps.advance_to(299_000)
	assert_eq(ps.waiting_total(), 25, "aún esperan")
	ps.advance_to(361_000)
	assert_eq(ps.waiting_total(), 0)
	assert_eq(ps.unserved_total(), 25, "no atendidos tras la espera máxima")
	assert_eq(ps.stats.stop_unserved[A], 25)
	_check(ps)


func test_vehicle_on_other_pattern_does_not_take_passengers() -> void:
	var ps := _world()
	ps.set_vehicle_pattern(1, TO_A)
	ps.spawn_group(B, D, 10, 0)
	ps.advance_to(0)
	_visit(ps, 1, B, 50_000)
	assert_eq(ps.vehicle_load(1), 0, "el vehículo hacia A no lleva pasajeros hacia D")
	assert_eq(ps.waiting_at(B), 10)
	_check(ps)


func test_events_are_processed_in_time_order() -> void:
	var ps := _world()
	ps.record_events = true
	# Se programan en desorden.
	ps.vehicle_arrival(0, C, 500_000)
	ps.vehicle_arrival(0, A, 200_000)
	ps.vehicle_departure(0, A, 230_000)
	ps.vehicle_departure(0, C, 520_000)
	ps.spawn_group(A, C, 8, 0)
	ps.advance_to(400_000)
	assert_true(ps.events.peek_time() > 400_000, "los eventos futuros no se procesan antes de tiempo")
	assert_eq(ps.vehicle_load(0), 8, "el vehículo aún no llega a C")
	ps.advance_to(600_000)
	var last := -1
	var last_kind := -1
	var saw := {}
	for e in ps.event_log:
		var t: int = e[0]
		var k: int = e[1]
		assert_true(t > last or (t == last and k >= last_kind), "orden (instante, tipo) no decreciente")
		last = t
		last_kind = k
		saw[k] = true
	for k in [PassengerSimulation.Kind.GENERATION, PassengerSimulation.Kind.PASSENGER_ARRIVAL, PassengerSimulation.Kind.TRAIN_ARRIVAL,
			PassengerSimulation.Kind.BOARDING, PassengerSimulation.Kind.ALIGHTING, PassengerSimulation.Kind.TRIP_COMPLETION,
			PassengerSimulation.Kind.TRAIN_DEPARTURE]:
		assert_true(saw.has(k), "evento %s procesado" % PassengerSimulation.KIND_NAMES[k])
	assert_eq(ps.completed_total(), 8)
	_check(ps)


func test_station_saturation_levels() -> void:
	var ps := _world()  # capacidad nominal de referencia: 100
	ps.spawn_group(A, D, 30, 0)
	ps.advance_to(0)
	assert_eq(ps.scenario.station_levels[ps.station_level(A)].id, "normal")
	ps.spawn_group(A, D, 220, 0)
	ps.advance_to(0)
	assert_almost_eq(ps.station_ratio(A), 2.5, 1e-9, "250 esperando = 2.5 vehículos")
	assert_eq(ps.scenario.station_levels[ps.station_level(A)].id, "saturada")
	assert_eq(ps.stats.stop_peak_waiting[A], 250)


func test_conservation_under_mixed_random_operations() -> void:
	var ps := _world({"max_wait_s": 600}, 80, 120)
	ps.set_vehicle_pattern(1, TO_A)
	var r := DeterministicRng.new(99, 0)
	var t := 0
	for i in 300:
		t += 20_000
		var o := r.randi_below(4)
		var d := r.randi_below(4)
		if o != d:
			ps.spawn_group(o, d, 1 + r.randi_below(60), r.randi_below(90_000))
		if i % 12 == 0:
			var v := r.randi_below(2)
			var seq := ps.network.pattern_stops[ps.vehicle_pattern[v]]
			for k in seq.size():
				ps.vehicle_arrival(v, seq[k], t + k * 60_000)
				ps.vehicle_departure(v, seq[k], t + k * 60_000 + 15_000)
		ps.advance_to(t)
		if i % 25 == 0:
			_check(ps)
	ps.advance_to(t + 3_600_000)
	_check(ps)
	assert_true(ps.completed_total() > 0 and ps.unserved_total() > 0, "hay viajes completados y abandonos")
	assert_eq(ps.generated_total(), ps.in_access_total() + ps.waiting_total() + ps.onboard_total() + ps.completed_total() + ps.unserved_total())
