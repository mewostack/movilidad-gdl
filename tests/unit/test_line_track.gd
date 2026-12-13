extends TestCase
## Vía referenciada linealmente: construida desde la infraestructura de la L1.

var track: LineTrack
var line: TransitLine
var proj := AppConfig.create_projection()


func before_each() -> void:
	track = TestData.line_1_track()
	line = TransportRepository.load_network(AppConfig.TRANSPORT_INDEX_PATH, AppConfig.data_bounds()).network.get_line("L1")


func test_uses_existing_infrastructure() -> void:
	assert_eq(track.station_count(), 20)
	for i in 20:
		assert_eq(track.station_ids[i], line.stations[i].id)
	assert_almost_eq(track.length_m, line.route_length_m, line.route_length_m * 0.005, "longitud de la vía vs trazado")


func test_station_chainage_is_increasing_and_bounded() -> void:
	assert_almost_eq(track.station_chainage[0], 0.0, 5.0, "Auditorio en el km 0")
	assert_almost_eq(track.station_chainage[19], track.length_m, 5.0, "Periférico Sur al final")
	for i in range(1, 20):
		assert_true(track.station_chainage[i] > track.station_chainage[i - 1])


func test_points_at_stations_match_station_positions() -> void:
	for i in 20:
		var st := line.stations[i]
		var d := track.point_at(track.station_chainage[i]).distance_to(proj.project(st.lon, st.lat))
		assert_true(d < 25.0, "%s: %.1f m" % [st.name, d])


func test_point_at_follows_geometry_not_straight_line() -> void:
	# Entre Washington y Santa Filomena la vía gira: el punto medio del
	# kilometraje no coincide con el punto medio de la recta entre estaciones.
	var a := track.point_at(track.station_chainage[10])
	var b := track.point_at(track.station_chainage[11])
	var mid := track.point_at((track.station_chainage[10] + track.station_chainage[11]) * 0.5)
	assert_true(mid.distance_to((a + b) * 0.5) > 5.0, "el recorrido sigue el trazado curvo")


func test_tangent_is_unit_and_clamped() -> void:
	assert_almost_eq(track.tangent_at(1000.0).length(), 1.0, 1e-4)
	assert_eq(track.point_at(-50.0), track.point_at(0.0))
	assert_eq(track.point_at(track.length_m + 50.0), track.point_at(track.length_m))
