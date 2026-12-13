extends TestCase
## Límites de velocidad por tramo: curvas de la geometría real y tramos
## configurados, y su cumplimiento por los trenes.

const FWD := LineTrack.FORWARD
const BWD := LineTrack.BACKWARD

var proj := AppConfig.create_projection()


## Vía sintética: recta de 300 m, curva de radio `radius` y 90°, recta de 300 m.
func _arc_track(radius: float) -> LineTrack:
	var pts := PackedVector2Array()
	for i in 151:
		pts.append(Vector2(i * 2.0, 0.0))
	var center := Vector2(300.0, radius)
	var steps := int(ceil(PI * 0.5 * radius / 2.0))
	for k in range(1, steps + 1):
		var a := -PI * 0.5 + PI * 0.5 * k / steps
		pts.append(center + Vector2(cos(a), sin(a)) * radius)
	var end := pts[-1]
	for i in range(1, 151):
		pts.append(end + Vector2(0.0, i * 2.0))
	return _track_from_world(pts)


func _track_from_world(pts: PackedVector2Array) -> LineTrack:
	var coords: Array = []
	for p in pts:
		var ll := proj.unproject(p)
		coords.append([ll.x, ll.y])
	var line := TransitLine.new()
	line.id = "X"
	var g := TrackGeometry.new()
	g.id = "V1"
	g.side = TrackGeometry.SIDE_RIGHT
	g.sections.append(RouteSection.from_dict({"level": "superficie", "coordinates": coords}))
	for k in 2:
		var st := Station.new()
		st.id = "S%d" % k
		st.name = st.id
		st.order = k + 1
		var c: Array = coords[0] if k == 0 else coords[-1]
		st.lon = c[0]
		st.lat = c[1]
		line.stations.append(st)
		g.stops.append({"station_id": st.id, "lon": c[0], "lat": c[1]})
	var built := LineTrack.build_from_geometry(line, g, proj)
	assert_no_errors(built.errors)
	return built.track


func _profile(track: LineTrack, direction: int, cap_kmh: float, accel: float, sections: Array[Vector3] = []) -> SpeedProfile:
	return SpeedProfile.build(track, direction, SpeedProfile.curve_radii(track), cap_kmh, accel, sections)


func test_curve_limit_formula() -> void:
	# v = √(a·R), redondeado hacia abajo a múltiplos de 5 km/h.
	assert_eq(SpeedProfile.curve_limit_kmh(150.0, 0.8), 35.0)  # 39.4 km/h
	assert_eq(SpeedProfile.curve_limit_kmh(100.0, 0.8), 30.0)  # 32.2 km/h
	assert_eq(SpeedProfile.curve_limit_kmh(1000.0, 0.8), 100.0)
	assert_eq(SpeedProfile.curve_limit_kmh(5.0, 0.8), SpeedProfile.MIN_CURVE_LIMIT_KMH, "mínimo")
	assert_eq(SpeedProfile.curve_limit_kmh(INF, 0.8), INF, "recta")


func test_straight_track_has_no_restrictions() -> void:
	var pts := PackedVector2Array()
	for i in 400:
		pts.append(Vector2(i * 2.0, i * 0.5))
	var p := _profile(_track_from_world(pts), FWD, 70.0, 0.8)
	assert_eq(p.count(), 0)


func test_arc_gets_one_restriction_covering_it() -> void:
	var track := _arc_track(150.0)
	var p := _profile(track, FWD, 45.0, 0.8)
	assert_eq(p.count(), 1, "una restricción")
	assert_almost_eq(p.limit_mps[0] * 3.6, 35.0, 1e-6)
	assert_eq(p.kinds[0], SpeedProfile.KIND_CURVE)
	var arc_start := 300.0
	var arc_end := 300.0 + PI * 0.5 * 150.0
	assert_true(p.from_x[0] <= arc_start and p.from_x[0] >= arc_start - SpeedProfile.CURVE_WINDOW_M, "empieza antes de la curva: %.1f" % p.from_x[0])
	assert_true(p.to_x[0] >= arc_end and p.to_x[0] <= arc_end + SpeedProfile.CURVE_WINDOW_M, "termina después: %.1f" % p.to_x[0])
	# Con más aceleración lateral admisible el límite sube por encima del crucero.
	assert_eq(_profile(track, FWD, 45.0, 1.5).count(), 0)


func test_backward_profile_mirrors_forward() -> void:
	var track := _arc_track(150.0)
	var f := _profile(track, FWD, 45.0, 0.8)
	var b := _profile(track, BWD, 45.0, 0.8)
	assert_eq(b.count(), 1)
	assert_almost_eq(b.from_x[0], track.length_m - f.to_x[0], 1e-6)
	assert_almost_eq(b.to_x[0], track.length_m - f.from_x[0], 1e-6)


func test_section_limit_applies_between_stations() -> void:
	var track := _arc_track(150.0)
	var p := _profile(track, FWD, 45.0, 1.5, [Vector3(50.0, 200.0, 20.0)])
	assert_eq(p.count(), 1)
	assert_eq(p.kinds[0], SpeedProfile.KIND_SECTION)
	assert_almost_eq(p.limit_mps[0] * 3.6, 20.0, 1e-6)
	assert_almost_eq(p.from_x[0], 50.0, SpeedProfile.SAMPLE_STEP_M)
	assert_almost_eq(p.to_x[0], 200.0, SpeedProfile.SAMPLE_STEP_M)
	assert_eq(p.min_limit(0.0, 40.0), INF)
	assert_almost_eq(p.limit_at(120.0) * 3.6, 20.0, 1e-6)


func test_line_1_profile_is_ordered_and_below_cruise() -> void:
	var rail := TestData.line_1_rail_configured()
	var cruise := TestData.default_operations().cruise_speed_mps()
	for direction in [FWD, BWD]:
		var p := rail.running(direction).profile
		assert_true(p.count() >= 5, "la L1 tiene curvas restrictivas (%d)" % p.count())
		for i in p.count():
			assert_true(p.limit_mps[i] < cruise)
			assert_true(p.to_x[i] > p.from_x[i])
			if i > 0:
				assert_true(p.from_x[i] >= p.to_x[i - 1] - 1e-6, "restricciones ordenadas y disjuntas")


func test_configured_section_limits_on_both_tracks() -> void:
	var cfg := TestData.default_operations()
	var values := cfg.to_values()
	values[OperationsConfig.SECTION_LIMITS_KEY] = [{"from": "L1-05", "to": "L1-04", "max_speed_kmh": 25}]
	assert_no_errors(OperationsConfig.validate_values(values))
	cfg.apply_values(values)
	var rail := TestData.line_1_rail_configured(cfg)
	assert_no_errors(rail.config_errors(cfg))
	for direction in [FWD, BWD]:
		var rt := rail.running(direction)
		var mid := (rt.stop_x[3] + rt.stop_x[4]) * 0.5
		assert_almost_eq(rt.profile.limit_at(mid) * 3.6, 25.0, 1e-6, "tramo L1-04–L1-05")
		assert_eq(rt.profile.count_kind(SpeedProfile.KIND_SECTION), 1)


func test_unknown_station_in_section_limit_is_reported() -> void:
	var cfg := TestData.default_operations()
	var values := cfg.to_values()
	values[OperationsConfig.SECTION_LIMITS_KEY] = [{"from": "L1-05", "to": "L9-99", "max_speed_kmh": 25}]
	cfg.apply_values(values)
	assert_error_contains(TestData.line_1_rail().config_errors(cfg), "L9-99")


func test_section_limit_values_are_validated() -> void:
	var values := TestData.default_operations().to_values()
	values[OperationsConfig.SECTION_LIMITS_KEY] = [{"from": "L1-05", "to": "L1-05", "max_speed_kmh": 25}]
	assert_error_contains(OperationsConfig.validate_values(values), "distintas")
	values[OperationsConfig.SECTION_LIMITS_KEY] = [{"from": "L1-05", "to": "L1-06", "max_speed_kmh": 2}]
	assert_error_contains(OperationsConfig.validate_values(values), "max_speed_kmh")


func test_trains_respect_limits_over_their_whole_length() -> void:
	var sim := TestData.line_1_simulation()
	sim.run_until(TestData.hms(5, 0))
	var cruise := sim.config.cruise_speed_mps()
	var checked := 0
	var restricted := 0
	# 40 min paso a paso: velocidad nunca por encima del límite sobre el tren.
	for i in 24000:
		sim.step()
		for u in sim.fleet.units:
			if u.state != TrainUnit.State.RUNNING:
				continue
			var rt := sim.rail.running(u.direction)
			var x := rt.x_of(u.chainage_m)
			var limit := minf(cruise, rt.profile.min_limit(x - sim.config.train_length_m(u.cars), x))
			assert_true(u.speed_mps <= limit + 0.05, "%s a %.1f km/h con límite %.0f" % [u.id, u.speed_mps * 3.6, limit * 3.6])
			checked += 1
			if limit < cruise and u.speed_mps > 0.0:
				restricted += 1
	assert_true(restricted > 100, "se recorrieron tramos restringidos (%d muestras)" % restricted)


func test_curves_lengthen_the_trip() -> void:
	var base := TestData.default_operations()
	var values := base.to_values()
	values["lateral_acceleration_mps2"] = 1.5
	var loose := base.duplicate_config()
	loose.apply_values(values)
	var t_curves := RailSimulation.measure_one_way_time_s(TestData.line_1_rail_configured(base).running(FWD), base)
	var t_loose := RailSimulation.measure_one_way_time_s(TestData.line_1_rail_configured(loose).running(FWD), loose)
	assert_true(t_curves > t_loose, "las curvas cuestan tiempo (%.0f s vs %.0f s)" % [t_curves, t_loose])
	assert_true(t_curves - t_loose < 300.0)


func test_motion_brakes_before_a_restriction_and_stops_exactly() -> void:
	var x := 0.0
	var v := 0.0
	var speed_at_restriction := -1.0
	for i in 5000:
		var targets := PackedFloat64Array()
		if x < 400.0:
			targets = PackedFloat64Array([400.0 - x, 5.0])
		var cap := 5.0 if x >= 400.0 and x <= 600.0 else 15.0
		var s := TrainMotion.step_constrained(1000.0 - x, v, 0.1, cap, 0.9, 0.9, targets)
		if x < 400.0 and x + s.distance_m >= 400.0:
			speed_at_restriction = s.speed_mps
		x += s.distance_m
		v = s.speed_mps
		assert_true(v <= 15.0 + 1e-9)
		if s.arrived:
			break
	assert_true(speed_at_restriction >= 0.0 and speed_at_restriction <= 5.0 + 0.05, "entra a %.2f m/s" % speed_at_restriction)
	assert_almost_eq(x, 1000.0, 1e-9, "para exactamente en el punto")
	assert_eq(v, 0.0)
