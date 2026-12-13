extends TestCase
## Lógica pura de la presentación: selección, escala y guiones.


func test_picker_returns_nearest_within_radius() -> void:
	var positions := {"a": Vector2(0, 0), "b": Vector2(10, 0), "c": Vector2(100, 0)}
	assert_eq(StationPicker.pick(positions, Vector2(7, 1), 20.0), "b")
	assert_eq(StationPicker.pick(positions, Vector2(2, 0), 20.0), "a")


func test_picker_returns_empty_when_out_of_radius() -> void:
	assert_eq(StationPicker.pick({"a": Vector2.ZERO}, Vector2(50, 0), 10.0), "")
	assert_eq(StationPicker.pick({}, Vector2.ZERO, 10.0), "")


func test_scale_bar_nice_lengths() -> void:
	assert_eq(ScaleBar.nice_length(1234.0), 1000.0)
	assert_eq(ScaleBar.nice_length(2500.0), 2000.0)
	assert_eq(ScaleBar.nice_length(7300.0), 5000.0)
	assert_eq(ScaleBar.nice_length(95.0), 50.0)


func test_dash_polyline_alternates() -> void:
	var dashes := MapStyle.dash_polyline(PackedVector2Array([Vector2(0, 0), Vector2(30, 0)]), 5.0, 5.0)
	assert_eq(dashes.size(), 6, "3 guiones = 6 puntos")
	assert_eq(dashes[0], Vector2(0, 0))
	assert_eq(dashes[1], Vector2(5, 0))
	assert_eq(dashes[2], Vector2(10, 0))


func test_dash_polyline_continues_across_vertices() -> void:
	# El patrón no se reinicia en cada vértice.
	var dashes := MapStyle.dash_polyline(PackedVector2Array([Vector2(0, 0), Vector2(3, 0), Vector2(3, 7)]), 5.0, 5.0)
	assert_eq(dashes[0], Vector2(0, 0))
	assert_eq(dashes[1], Vector2(3, 0))
	assert_eq(dashes[2], Vector2(3, 0))
	assert_eq(dashes[3], Vector2(3, 2))


func test_vocabulary_labels() -> void:
	assert_eq(TransportVocabulary.station_type_label("subterranea"), "Subterránea")
	assert_eq(TransportVocabulary.station_type_label("desconocido"), "Sin información")
	assert_eq(TransportVocabulary.route_level_label("superficie"), "Superficie")
