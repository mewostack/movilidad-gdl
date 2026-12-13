extends TestCase
## Datos reales de la Línea 1: estaciones, orden, geografía y trazado.

## Orden oficial (SITEUR) de la Línea 1, según la especificación del proyecto.
const EXPECTED_ORDER := [
	"Auditorio", "Periférico Norte", "Dermatológico", "Atemajac", "División del Norte",
	"Ávila Camacho", "Mezquitán", "Refugio", "Juárez", "Mexicaltzingo", "Washington",
	"Santa Filomena", "Unidad Deportiva", "Urdaneta", "18 de Marzo", "Isla Raza",
	"Patria", "España", "Santuario Mártires de Cristo Rey", "Periférico Sur",
]

var line: TransitLine
var proj := GeoProjection.new(AppConfig.PROJECTION_ORIGIN_LON, AppConfig.PROJECTION_ORIGIN_LAT)


func before_each() -> void:
	var result := TransportRepository.load_network(AppConfig.TRANSPORT_INDEX_PATH, AppConfig.data_bounds())
	assert_no_errors(result.errors, "carga de la red")
	line = result.network.get_line("L1")


func test_line_exists_with_metadata() -> void:
	assert_not_null(line)
	assert_eq(line.name, "Línea 1")
	assert_eq(line.operator, "SITEUR")
	assert_eq(line.mode, "tren_ligero")


func test_has_twenty_stations() -> void:
	assert_eq(line.station_count(), 20)


func test_station_names_in_official_order() -> void:
	for i in EXPECTED_ORDER.size():
		assert_eq(line.stations[i].name, EXPECTED_ORDER[i], "estación %d" % (i + 1))
		assert_eq(line.stations[i].order, i + 1)


func test_termini() -> void:
	assert_eq(line.first_station().name, "Auditorio")
	assert_eq(line.last_station().name, "Periférico Sur")
	assert_true(line.first_station().is_terminal() and line.last_station().is_terminal())
	for i in range(1, 19):
		assert_false(line.stations[i].is_terminal(), "%s no es terminal" % line.stations[i].name)


func test_every_station_has_osm_traceability() -> void:
	for st in line.stations:
		var src := st.source
		assert_true(str(src.get("osm_station", "")).begins_with("w") or str(src.get("osm_station", "")).begins_with("n"), "%s sin id OSM de estación" % st.name)
		assert_true((src.get("osm_stop_positions", []) as Array).size() >= 1, "%s sin stop_position OSM" % st.name)


func test_stations_progress_along_route() -> void:
	# La posición de cada estación sobre el trazado debe crecer con su orden.
	var path := _route_points()
	var prev_measure := -1.0
	for st in line.stations:
		var m := _measure_along(path, proj.project(st.lon, st.lat))
		assert_true(m > prev_measure, "%s debe estar después de la estación anterior en el trazado" % st.name)
		prev_measure = m


func test_stations_lie_on_route() -> void:
	var sections: Array = []
	for s in line.sections:
		sections.append({"coordinates": s.coordinates})
	for st in line.stations:
		assert_true(TransportDataValidator.distance_to_route_m(st.lon, st.lat, sections) < 25.0, "%s a menos de 25 m de la vía" % st.name)


func test_interstation_distances_are_plausible() -> void:
	for i in range(1, line.station_count()):
		var a := line.stations[i - 1]
		var b := line.stations[i]
		assert_between(GeoProjection.haversine_m(a.lon, a.lat, b.lon, b.lat), 300.0, 2000.0, "%s → %s" % [a.name, b.name])


func test_route_length_matches_published_order_of_magnitude() -> void:
	# Longitud publicada de la L1 tras la ampliación a Auditorio: ≈ 16 km.
	assert_between(line.route_length_m, 14500.0, 17500.0, "longitud del trazado (m)")
	var computed := 0.0
	var pts := _route_points()
	for i in range(1, pts.size()):
		computed += pts[i - 1].distance_to(pts[i])
	assert_almost_eq(computed, line.route_length_m, line.route_length_m * 0.02, "longitud declarada vs geometría")


func test_route_has_surface_and_underground_sections() -> void:
	var levels := line.route_levels()
	assert_true(levels.has("superficie"))
	assert_true(levels.has("subterraneo"))


func test_station_type_agrees_with_track_level() -> void:
	# Estación subterránea ⇔ la vía es subterránea en ese punto (y viceversa).
	var map := {"subterranea": "subterraneo", "superficial": "superficie", "deprimida": "deprimido", "elevada": "elevado"}
	for st in line.stations:
		assert_eq(st.source.get("track_level"), map[st.type], "nivel de vía en %s" % st.name)


func test_known_underground_core() -> void:
	# Tramo subterráneo del centro (Av. Federalismo): División del Norte → Washington.
	for i in range(4, 11):
		assert_eq(line.stations[i].type, "subterranea", line.stations[i].name)
	# Av. Colón (Santa Filomena → Santuario Mártires de Cristo Rey): superficie.
	# Periférico Sur no se fija aquí: su tipo depende de la etiqueta de nivel
	# de OSM (ver test_station_type_agrees_with_track_level).
	for i in range(11, 19):
		assert_eq(line.stations[i].type, "superficial", line.stations[i].name)


func _route_points() -> PackedVector2Array:
	var pts := PackedVector2Array()
	for s in line.sections:
		var p := proj.project_coordinates(s.coordinates)
		if not pts.is_empty():
			p = p.slice(1)
		pts.append_array(p)
	return pts


## Distancia a lo largo de la polilínea hasta la proyección de `point`.
func _measure_along(path: PackedVector2Array, point: Vector2) -> float:
	var best_d := INF
	var best_m := 0.0
	var acc := 0.0
	for i in range(1, path.size()):
		var c := Geometry2D.get_closest_point_to_segment(point, path[i - 1], path[i])
		var d := c.distance_to(point)
		if d < best_d:
			best_d = d
			best_m = acc + path[i - 1].distance_to(c)
		acc += path[i - 1].distance_to(path[i])
	return best_m
