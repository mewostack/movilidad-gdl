extends TestCase
## Doble vía de la L1: dos ejes reales (OpenStreetMap), uno por sentido.

const FWD := LineTrack.FORWARD
const BWD := LineTrack.BACKWARD

var bounds := AppConfig.data_bounds()


func test_line_has_two_real_tracks() -> void:
	var line := TestData.line_1()
	assert_eq(line.tracks.size(), 2)
	assert_not_null(line.track_on_side(TrackGeometry.SIDE_RIGHT), "vía derecha")
	assert_not_null(line.track_on_side(TrackGeometry.SIDE_LEFT), "vía izquierda")
	for g in line.tracks:
		assert_eq(g.stops.size(), 20, "una parada por estación en %s" % g.id)
		for i in 20:
			assert_eq(g.stops[i]["station_id"], line.stations[i].id)


func test_tracks_have_similar_length_and_increasing_stations() -> void:
	var rail := TestData.line_1_rail()
	assert_eq(rail.tracks.size(), 2)
	for t in rail.tracks:
		assert_between(t.length_m, 15800.0, 16100.0, "longitud de %s" % t.id)
		assert_eq(t.station_count(), 20)
		assert_almost_eq(t.station_chainage[0], 0.0, 1.0, "%s empieza en Auditorio" % t.id)
		assert_almost_eq(t.station_chainage[19], t.length_m, 1.0, "%s termina en Periférico Sur" % t.id)
		for i in range(1, 20):
			assert_true(t.station_chainage[i] > t.station_chainage[i - 1])
	assert_almost_eq(rail.tracks[0].length_m, rail.tracks[1].length_m, 20.0)


func test_tracks_are_separate_and_on_their_side() -> void:
	var rail := TestData.line_1_rail()
	var right := rail.tracks[0] if rail.tracks[0].side == TrackGeometry.SIDE_RIGHT else rail.tracks[1]
	var left := rail.tracks[1] if right == rail.tracks[0] else rail.tracks[0]
	var min_gap := INF
	var wrong_side := 0
	var samples := 0
	var s := 100.0
	while s < right.length_m - 100.0:
		var p := right.point_at(s)
		var q := _closest_on(left, p)
		min_gap = minf(min_gap, p.distance_to(q))
		# Mirando hacia Periférico Sur, la vía derecha queda a la derecha.
		var t := right.tangent_at(s)
		var to_right := Vector2(-t.y, t.x)
		if (p - q).dot(to_right) <= 0.0:
			wrong_side += 1
		samples += 1
		s += 100.0
	assert_true(min_gap > 1.0, "las vías nunca se confunden (mín. %.2f m)" % min_gap)
	assert_true(wrong_side <= samples / 50, "la vía derecha queda a la derecha (%d/%d muestras)" % [wrong_side, samples])


func _closest_on(track: LineTrack, p: Vector2) -> Vector2:
	var pts := track.points()
	var best := Vector2.ZERO
	var best_d := INF
	for i in range(1, pts.size()):
		var c := Geometry2D.get_closest_point_to_segment(p, pts[i - 1], pts[i])
		var d := c.distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = c
	return best


func test_running_side_selects_track_per_direction() -> void:
	var cfg := TestData.default_operations()
	var rail := TestData.line_1_rail_configured(cfg)
	assert_eq(rail.tracks[rail.track_index_for(FWD)].side, TrackGeometry.SIDE_RIGHT, "por la derecha: hacia Periférico Sur en la vía derecha")
	assert_ne(rail.track_index_for(FWD), rail.track_index_for(BWD), "cada sentido por su vía")
	var values := cfg.to_values()
	values[OperationsConfig.RUNNING_SIDE_KEY] = "izquierda"
	cfg.apply_values(values)
	var left := TestData.line_1_rail_configured(cfg)
	assert_eq(left.tracks[left.track_index_for(FWD)].side, TrackGeometry.SIDE_LEFT)
	assert_eq(left.track_index_for(BWD), rail.track_index_for(FWD))


func test_running_coordinate_starts_at_origin_terminal() -> void:
	var rail := TestData.line_1_rail_configured()
	for direction in [FWD, BWD]:
		var rt := rail.running(direction)
		var order := rt.station_order()
		assert_eq(order[0], rail.origin_index(direction))
		assert_almost_eq(rt.stop_x[order[0]], 0.0, 1.0)
		assert_almost_eq(rt.stop_x[order[-1]], rt.length_m, 1.0)
		for k in range(1, order.size()):
			assert_true(rt.stop_x[order[k]] > rt.stop_x[order[k - 1]], "x creciente en el sentido de marcha")
		assert_almost_eq(rt.chainage_of(rt.x_of(1234.5)), 1234.5, 1e-9)


func test_trains_run_on_the_track_of_their_direction() -> void:
	var sim := TestData.line_1_simulation()
	sim.run_until(TestData.hms(5, 0))
	var seen := {FWD: 0, BWD: 0}
	for i in 60:
		sim.run_until(sim.clock.time_ms + 30000)
		for u in sim.fleet.units:
			if u.is_in_trip():
				assert_eq(u.track_index, sim.rail.track_index_for(u.direction), "%s en la vía de su sentido" % u.id)
				seen[u.direction] += 1
			elif u.platform >= 0:
				assert_eq(u.track_index, u.platform, "%s en la vía de su andén" % u.id)
	assert_true(seen[FWD] > 0 and seen[BWD] > 0)


func test_stations_use_stop_position_of_each_track() -> void:
	var rail := TestData.line_1_rail()
	var line := TestData.line_1()
	var proj := AppConfig.create_projection()
	for k in 2:
		var g := line.tracks[k]
		for i in 20:
			var stop: Dictionary = g.stops[i]
			var d := rail.tracks[k].point_at(rail.tracks[k].station_chainage[i]).distance_to(proj.project(stop["lon"], stop["lat"]))
			assert_true(d < 1.0, "%s, %s: %.2f m" % [g.id, line.stations[i].name, d])


# --- Validación de route.tracks ------------------------------------------------

func test_validator_accepts_real_tracks() -> void:
	assert_no_errors(TransportDataValidator.validate_line_document(TestData.load_line_1_document(), bounds))


func test_validator_requires_two_tracks() -> void:
	var doc := TestData.load_line_1_document().duplicate(true)
	doc["route"]["tracks"].pop_back()
	assert_error_contains(TransportDataValidator.validate_line_document(doc, bounds), "exactamente 2 vías")


func test_validator_rejects_same_side_twice() -> void:
	var doc := TestData.load_line_1_document().duplicate(true)
	doc["route"]["tracks"][1]["side"] = doc["route"]["tracks"][0]["side"]
	assert_error_contains(TransportDataValidator.validate_line_document(doc, bounds), "ya hay una vía")


func test_validator_rejects_stops_out_of_order() -> void:
	var doc := TestData.load_line_1_document().duplicate(true)
	var stops: Array = doc["route"]["tracks"][0]["stops"]
	var tmp: Variant = stops[3]
	stops[3] = stops[4]
	stops[4] = tmp
	assert_error_contains(TransportDataValidator.validate_line_document(doc, bounds), "mismo orden")


func test_validator_rejects_stop_away_from_its_track() -> void:
	var doc := TestData.load_line_1_document().duplicate(true)
	var stop: Dictionary = doc["route"]["tracks"][0]["stops"][5]
	stop["lon"] = stop["lon"] + 0.0003  # ~31 m al este (la L1 corre de norte a sur)
	assert_error_contains(TransportDataValidator.validate_line_document(doc, bounds), "de su vía")


func test_rail_line_requires_tracks() -> void:
	var line := TestData.line_1()
	line.tracks.clear()
	var built := RailLine.build(line, AppConfig.create_projection())
	assert_null(built.rail)
	assert_error_contains(built.errors, "dos vías")
