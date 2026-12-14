extends TestCase
## Escenario de demanda, matriz OD, generación reproducible, perfiles
## horarios, rutas y generador pseudoaleatorio (puntos 2–5 de las pruebas
## de 0.3).


func test_scenario_file_is_valid_and_matches_network() -> void:
	var doc := TestData.demand_document()
	assert_no_errors(DemandScenario.validate_document(doc))
	var net := TransportRepository.load_network(AppConfig.TRANSPORT_INDEX_PATH, AppConfig.data_bounds()).network
	var sc := DemandScenario.from_document(doc)
	assert_no_errors(sc.network_errors(net))
	assert_eq(sc.status, "provisional", "el escenario se identifica como provisional")
	assert_eq(sc.bands.size(), 8, "ocho franjas horarias")
	assert_eq(sc.stations.size(), 20, "las 20 estaciones de la Línea 1")
	for id in ["madrugada", "inicio_servicio", "pico_matutino", "media_manana", "mediodia", "pico_vespertino", "noche", "final_servicio"]:
		assert_true(sc.band_index(id) >= 0, "franja %s" % id)


func test_vehicle_type_catalog_is_valid() -> void:
	var r := VehicleTypeCatalog.load_file(TestData.VEHICLE_TYPES_PATH)
	assert_no_errors(r.errors)
	var car := r.catalog.get_type(TestData.default_operations().vehicle_type_id)
	assert_not_null(car, "la operación referencia un tipo existente")
	assert_true(car.maximum_capacity > car.nominal_capacity, "máxima > nominal")
	assert_eq(car.nominal_for(3), 3 * car.nominal_capacity, "capacidad por vagón")
	var bad := {"schema_version": 1, "vehicle_types": [{"id": "x", "name": "X", "mode": "tren_ligero", "capacity_unit": "vagon",
		"seated": 10, "nominal_capacity": 100, "maximum_capacity": 50}]}
	assert_error_contains(VehicleTypeCatalog.validate_document(bad), "máxima no puede ser menor")


func test_scenario_validation_errors() -> void:
	var doc := TestData.demand_document()
	var bad: Dictionary = doc.duplicate(true)
	bad["time_bands"][1]["start"] = "05:30"
	assert_error_contains(DemandScenario.validate_document(bad), "consecutivas")
	bad = doc.duplicate(true)
	bad["day_profiles"][0]["band_shares"]["pico_matutino"] = 0.5
	assert_error_contains(DemandScenario.validate_document(bad), "deben sumar 1")
	bad = doc.duplicate(true)
	bad["day_profiles"][1]["weekdays"] = [5, 6]
	assert_error_contains(DemandScenario.validate_document(bad), "ya pertenece")
	bad = doc.duplicate(true)
	bad["stations"][0]["profile"] = "inexistente"
	assert_error_contains(DemandScenario.validate_document(bad), "perfil de estación desconocido")
	bad = doc.duplicate(true)
	bad["od_relations"] = [{"from": "L1-03", "to": "L1-03", "trips": 10, "band": "mediodia"}]
	assert_error_contains(DemandScenario.validate_document(bad), "misma estación")
	bad = doc.duplicate(true)
	bad["parameters"]["boarding_policy"] = "aleatoria"
	assert_error_contains(DemandScenario.validate_document(bad), "boarding_policy")
	bad = doc.duplicate(true)
	bad["service_levels"]["vehicle_occupancy"][1]["max_ratio"] = 0.2
	assert_error_contains(DemandScenario.validate_document(bad), "creciente")


func test_od_matrix_totals_and_no_same_station_trips() -> void:
	var sc := TestData.demand_scenario()
	var net := TestData.line_1_service_network()
	var routes := RouteTable.build(net)
	var od := OdMatrix.build(sc, 0, net, routes, 1.0)
	assert_almost_eq(od.total_trips(), sc.day_profiles[0].daily_trips, 1e-6, "la matriz reparte el total del día")
	for i in od.relation_count():
		assert_ne(od.origin[i], od.destination[i], "sin viajes con origen = destino")
	for b in sc.bands.size():
		assert_almost_eq(od.band_trips(b), sc.day_profiles[0].daily_trips * sc.day_profiles[0].shares[b], 1e-6, "franja %s" % sc.bands[b].id)
	var half := OdMatrix.build(sc, 0, net, routes, 0.5)
	assert_almost_eq(half.total_trips(), od.total_trips() * 0.5, 1e-6, "la intensidad escala la demanda")


func test_stations_have_different_weights_and_time_profiles() -> void:
	var sc := TestData.demand_scenario()
	var net := TestData.line_1_service_network()
	var od := OdMatrix.build(sc, 0, net, RouteTable.build(net), 1.0)
	var juarez := net.stop_index("L1-09")
	var urdaneta := net.stop_index("L1-14")
	assert_true(od.trips_to(juarez) > 2.0 * od.trips_to(urdaneta), "no todas las estaciones tienen la misma importancia")
	# Una estación residencial genera más por la mañana y atrae más por la tarde.
	var am := sc.band_index("pico_matutino")
	var pm := sc.band_index("pico_vespertino")
	var am_gen := 0.0
	var pm_gen := 0.0
	var am_attr := 0.0
	var pm_attr := 0.0
	for i in od.relation_count():
		if od.origin[i] == urdaneta:
			am_gen += od.trips[i] if od.band[i] == am else 0.0
			pm_gen += od.trips[i] if od.band[i] == pm else 0.0
		if od.destination[i] == urdaneta:
			am_attr += od.trips[i] if od.band[i] == am else 0.0
			pm_attr += od.trips[i] if od.band[i] == pm else 0.0
	assert_true(am_gen > pm_gen, "residencial: genera más en el pico matutino (%.0f > %.0f)" % [am_gen, pm_gen])
	assert_true(pm_attr > am_attr, "residencial: atrae más en el pico vespertino (%.0f > %.0f)" % [pm_attr, am_attr])


func test_explicit_relations_and_model() -> void:
	var relations := [{"from": "T-A", "to": "T-C", "trips": 120, "band": "mediodia"},
		{"from": "T-D", "to": "T-B", "trips": 30, "band": "noche", "distribution": "uniforme"}]
	var ps := _started(TestData.toy_passengers(relations))
	assert_eq(ps.od.relation_count(), 2, "modelo explícito: sólo las relaciones del escenario")
	assert_almost_eq(ps.od.trips_between(ps.network.stop_index("T-A"), ps.network.stop_index("T-C")), 120.0, 1e-9)
	assert_eq(ps.od.source[0], OdMatrix.SOURCE_EXPLICIT)
	var mixed := _started(TestData.toy_passengers(relations, {}, "gravitacional", 1000.0))
	assert_almost_eq(mixed.od.total_trips(), 1150.0, 1e-6, "gravitacional + relaciones explícitas")


func test_weekday_selects_day_profile() -> void:
	var sc := TestData.demand_scenario()
	assert_eq(PassengerSimulation.iso_weekday("2027-01-04"), 1, "lunes")
	assert_eq(PassengerSimulation.iso_weekday("2027-01-10"), 7, "domingo")
	assert_eq(sc.day_profiles[sc.day_profile_for_weekday(1)].id, "laborable")
	assert_eq(sc.day_profiles[sc.day_profile_for_weekday(6)].id, "sabado")
	assert_eq(sc.day_profiles[sc.day_profile_for_weekday(7)].id, "domingo")


func test_routes_in_both_directions() -> void:
	var net := TestData.line_1_service_network()
	var routes := RouteTable.build(net)
	assert_eq(routes.route_count(), 20 * 19, "una ruta por par de estaciones distintas")
	var a := net.stop_index("L1-01")
	var z := net.stop_index("L1-20")
	var south := routes.route_between(a, z)
	var north := routes.route_between(z, a)
	assert_true(south >= 0 and north >= 0)
	assert_eq(net.pattern_ids[routes.leg_pattern[south]], "L1>L1-20", "hacia Periférico Sur")
	assert_eq(net.pattern_ids[routes.leg_pattern[north]], "L1>L1-01", "hacia Auditorio")
	assert_eq(routes.leg_count(south), 1, "sin transbordos")
	assert_eq(routes.route_stops[south], 19)
	var mid := routes.route_between(net.stop_index("L1-12"), net.stop_index("L1-09"))
	assert_eq(net.pattern_ids[routes.leg_pattern[mid]], "L1>L1-01", "Santa Filomena → Juárez va hacia Auditorio")
	assert_eq(routes.route_between(a, a), -1, "sin ruta de una estación a sí misma")


func test_rng_is_deterministic_and_portable() -> void:
	var r := DeterministicRng.new(42, 0)
	var first := []
	for i in 4:
		first.append(r.next_u32())
	var again := DeterministicRng.new(42, 0)
	for i in 4:
		assert_eq(again.next_u32(), first[i], "misma semilla, misma secuencia")
	var other := DeterministicRng.new(42, 1)
	assert_ne(other.next_u32(), first[0], "otro flujo, otra secuencia")
	for v: int in first:
		assert_between(v, 0, 4294967295, "enteros de 32 bits")
	# Valores de referencia (comprobados con una implementación independiente
	# en Python): una implementación portable debe reproducirlos.
	assert_eq(first, [122309849, 1585491957, 2807436965, 2817732437], "secuencia de referencia de xoshiro128**")


func test_poisson_mean_and_variance() -> void:
	var r := DeterministicRng.new(7, 3)
	for lam in [0.4, 5.0, 80.0]:
		var n := 20000
		var s := 0.0
		var s2 := 0.0
		for i in n:
			var k := r.poisson(lam)
			assert_true(k >= 0)
			s += k
			s2 += k * k
		var mean := s / n
		var variance := s2 / n - mean * mean
		assert_almost_eq(mean, lam, maxf(0.05 * lam, 0.03), "media de Poisson(%s)" % lam)
		assert_almost_eq(variance, lam, maxf(0.08 * lam, 0.05), "varianza de Poisson(%s)" % lam)


func test_generation_is_reproducible_with_fixed_seed() -> void:
	var a := _generated_profile(TestData.demand_config({"seed": 123}))
	var b := _generated_profile(TestData.demand_config({"seed": 123}))
	var c := _generated_profile(TestData.demand_config({"seed": 124}))
	assert_eq(a, b, "misma semilla y parámetros: misma demanda")
	assert_ne(a, c, "otra semilla: otra demanda")


## Pasajeros generados por estación de origen y destino hasta las 08:00
## (sólo el motor de pasajeros, sin trenes).
func _generated_profile(cfg: DemandConfig) -> Array:
	var ps := PassengerSimulation.new(TestData.line_1_service_network(), TestData.demand_scenario(), cfg)
	ps.set_vehicles(PackedStringArray(), PackedInt32Array(), PackedInt32Array())
	ps.reset(TestData.hms(4, 55), "2027-01-04")
	ps.advance_to(TestData.hms(8, 0))
	var out := [ps.generated_total()]
	out.append_array(Array(ps.stats.stop_generated))
	out.append(ps.waiting_by_destination(ps.network.stop_index("L1-09")))
	return out


func test_demand_varies_by_time_band_and_is_not_uniform() -> void:
	var ps := PassengerSimulation.new(TestData.line_1_service_network(), TestData.demand_scenario(), TestData.demand_config())
	ps.set_vehicles(PackedStringArray(), PackedInt32Array(), PackedInt32Array())
	ps.reset(0, "2027-01-04")
	ps.advance_to(SimTime.MS_PER_DAY - 1)
	var h := ps.stats.hourly_generated
	var sc := ps.scenario
	var total := 0
	for v in h:
		total += v
	assert_almost_eq(float(total), 145000.0, 145000.0 * 0.01, "≈ demanda del día (Poisson)")
	assert_eq(h[3], 0, "madrugada sin demanda en el escenario base")
	assert_true(h[7] > 2 * h[10], "pico matutino frente a media mañana (%d vs %d)" % [h[7], h[10]])
	assert_true(h[18] > h[13], "pico vespertino frente a mediodía (%d vs %d)" % [h[18], h[13]])
	# Cada hora recibe lo que fijan las proporciones y distribuciones de
	# sus franjas (dentro del ruido de Poisson).
	var profile := sc.day_profiles[0]
	for hour in 24:
		var expected := 0.0
		for b in sc.bands.size():
			var band := sc.bands[b]
			var span := float(band.end_ms - band.start_ms)
			var x0 := clampf((hour * SimTime.MS_PER_HOUR - band.start_ms) / span, 0.0, 1.0)
			var x1 := clampf(((hour + 1) * SimTime.MS_PER_HOUR - band.start_ms) / span, 0.0, 1.0)
			expected += profile.daily_trips * profile.shares[b] * (DemandScenario.distribution_cdf(band.distribution, x1) - DemandScenario.distribution_cdf(band.distribution, x0))
		assert_almost_eq(float(h[hour]), expected, maxf(5.0 * sqrt(expected), 0.02 * expected) + 1.0, "hora %d" % hour)


func test_origin_and_destination_follow_od_matrix() -> void:
	var ps := _started(PassengerSimulation.new(TestData.line_1_service_network(), TestData.demand_scenario(), TestData.demand_config()), TestData.hms(7, 0))
	var juarez := ps.network.stop_index("L1-09")
	var pm := ps.scenario.band_at(TestData.hms(7, 30))
	# Reparto esperado por destino desde Juárez en el pico matutino.
	var expected := {}
	var band_total := 0.0
	for i in ps.od.relation_count():
		if ps.od.origin[i] == juarez and ps.od.band[i] == pm:
			expected[ps.od.destination[i]] = expected.get(ps.od.destination[i], 0.0) + ps.od.trips[i]
			band_total += ps.od.trips[i]
	assert_false(expected.has(juarez), "la matriz no tiene viajes a la propia estación")
	# Muestras de 07:00 a 08:00 en intervalos de un minuto.
	var seen := {}
	var n := 0
	for m in 60:
		var t0 := TestData.hms(7, m)
		n += ps.generator.sample(juarez, t0, t0 + SimTime.MS_PER_MINUTE)
		for d: int in ps.generator.last_counts:
			seen[d] = seen.get(d, 0) + ps.generator.last_counts[d]
	assert_true(n > 300, "hay demanda en Juárez entre 7 y 8 (%d)" % n)
	assert_false(seen.has(juarez), "nadie viaja a su propia estación")
	for d: int in seen:
		assert_true(expected.has(d), "destino %d presente en la matriz" % d)
	for d: int in expected:
		var p: float = expected[d] / band_total
		var sigma := sqrt(n * p * (1.0 - p))
		assert_almost_eq(float(seen.get(d, 0)), n * p, 5.0 * sigma + 2.0, "destino %s" % ps.network.stop_ids[d])


## Arranca la simulación de pasajeros (sin vehículos) en `start_ms`.
func _started(ps: PassengerSimulation, start_ms: int = 0) -> PassengerSimulation:
	ps.set_vehicles(PackedStringArray(), PackedInt32Array(), PackedInt32Array())
	ps.reset(start_ms, "2027-01-04")
	return ps
