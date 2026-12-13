extends TestCase
## Capas cartográficas: municipios, vialidad y coherencia con la L1.

const EXPECTED_MUNICIPALITIES := ["guadalajara", "zapopan", "tlaquepaque", "tonala", "tlajomulco"]

var result: MapRepository.LoadResult


func before_each() -> void:
	result = MapRepository.load_map(AppConfig.MUNICIPALITIES_PATH, AppConfig.ROADS_PATH, AppConfig.RAILWAYS_PATH, AppConfig.data_bounds())


func test_loads_without_errors() -> void:
	assert_no_errors(result.errors)
	assert_true(result.usable)


func test_has_the_five_municipalities() -> void:
	assert_eq(result.map_data.municipalities.size(), 5)
	for id in EXPECTED_MUNICIPALITIES:
		assert_not_null(result.map_data.get_municipality(id), "municipio %s" % id)


func test_has_road_hierarchy() -> void:
	for cls in ["motorway", "trunk", "primary", "secondary"]:
		assert_true(result.map_data.roads_by_class.has(cls), "vialidad %s" % cls)
	assert_true(result.map_data.road_count() > 5000)


func test_attribution_mentions_openstreetmap() -> void:
	assert_true(result.map_data.attribution.contains("OpenStreetMap"))


func test_line_1_stations_fall_inside_metropolitan_municipalities() -> void:
	var network := TransportRepository.load_network(AppConfig.TRANSPORT_INDEX_PATH, AppConfig.data_bounds()).network
	for st in network.get_all_stations():
		assert_ne(_municipality_at(st.lon, st.lat), "", "%s dentro de algún municipio" % st.name)


func test_known_station_municipalities() -> void:
	# Juárez está en el centro de Guadalajara; Auditorio, al norte, en Zapopan.
	assert_eq(_municipality_at(-103.35472, 20.67503), "guadalajara")
	assert_eq(_municipality_at(-103.350802, 20.735333), "zapopan")


func test_layer_validation_rejects_bad_geometry() -> void:
	var doc := {"type": "FeatureCollection", "features": [{"type": "Feature", "properties": {"class": "primary"}, "geometry": {"type": "Point", "coordinates": [-103.3, 20.6]}}]}
	assert_error_contains(GeoJsonValidator.validate_feature_collection(doc, "prueba", ["LineString"], ["class"], AppConfig.data_bounds()), "no soportada")


func _municipality_at(lon: float, lat: float) -> String:
	var p := Vector2(lon, lat)
	for m in result.map_data.municipalities:
		for ring: Array in m.rings:
			var poly := PackedVector2Array()
			for pair: Array in ring:
				poly.append(Vector2(pair[0], pair[1]))
			if Geometry2D.is_point_in_polygon(p, poly):
				return m.id
	return ""
