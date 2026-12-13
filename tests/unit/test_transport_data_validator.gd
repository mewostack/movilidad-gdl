extends TestCase
## Validador de documentos de línea: casos válidos e inválidos.

var bounds := AppConfig.data_bounds()


func test_real_line_1_is_valid() -> void:
	assert_no_errors(TransportDataValidator.validate_line_document(TestData.load_line_1_document(), bounds))


func test_small_document_is_valid() -> void:
	assert_no_errors(TransportDataValidator.validate_line_document(TestData.small_line_document(), bounds))


func test_rejects_non_object() -> void:
	assert_error_contains(TransportDataValidator.validate_line_document([1, 2], bounds), "objeto")


func test_rejects_unsupported_schema() -> void:
	var doc := TestData.small_line_document()
	doc["schema_version"] = 99
	assert_error_contains(TransportDataValidator.validate_line_document(doc, bounds), "schema_version")


func test_rejects_missing_station_field() -> void:
	var doc := TestData.small_line_document()
	doc["stations"][1].erase("lat")
	assert_error_contains(TransportDataValidator.validate_line_document(doc, bounds), "falta el campo 'lat'")


func test_rejects_wrong_field_type() -> void:
	var doc := TestData.small_line_document()
	doc["stations"][0]["order"] = "uno"
	assert_error_contains(TransportDataValidator.validate_line_document(doc, bounds), "entero")


func test_rejects_duplicate_ids() -> void:
	var doc := TestData.small_line_document()
	doc["stations"][1]["id"] = doc["stations"][0]["id"]
	assert_error_contains(TransportDataValidator.validate_line_document(doc, bounds), "duplicado")


func test_rejects_out_of_order_stations() -> void:
	var doc := TestData.small_line_document()
	var s: Array = doc["stations"]
	var tmp: Variant = s[0]
	s[0] = s[1]
	s[1] = tmp
	assert_error_contains(TransportDataValidator.validate_line_document(doc, bounds), "order")


func test_rejects_inconsistent_neighbours() -> void:
	var doc := TestData.small_line_document()
	doc["stations"][1]["next_station_id"] = doc["stations"][0]["id"]
	assert_error_contains(TransportDataValidator.validate_line_document(doc, bounds), "next_station_id")


func test_rejects_coordinates_outside_region() -> void:
	var doc := TestData.small_line_document()
	doc["stations"][0]["lat"] = 19.4326  # Ciudad de México
	doc["stations"][0]["lon"] = -99.1332
	assert_error_contains(TransportDataValidator.validate_line_document(doc, bounds), "fuera del área")


func test_rejects_unknown_station_type() -> void:
	var doc := TestData.small_line_document()
	doc["stations"][0]["type"] = "flotante"
	assert_error_contains(TransportDataValidator.validate_line_document(doc, bounds), "no es válido")


func test_rejects_station_of_other_line() -> void:
	var doc := TestData.small_line_document()
	doc["stations"][2]["line_id"] = "L9"
	assert_error_contains(TransportDataValidator.validate_line_document(doc, bounds), "no coincide")


func test_rejects_invalid_color() -> void:
	var doc := TestData.small_line_document()
	doc["line"]["color"] = "verde-ish"
	assert_error_contains(TransportDataValidator.validate_line_document(doc, bounds), "color")


func test_rejects_discontinuous_route() -> void:
	var doc := TestData.small_line_document()
	var sections: Array = doc["route"]["sections"]
	assert_true(sections.size() >= 2, "el trazado real tiene varios tramos")
	sections[1]["coordinates"][0] = [sections[1]["coordinates"][0][0] + 0.001, sections[1]["coordinates"][0][1]]
	assert_error_contains(TransportDataValidator.validate_line_document(doc, bounds), "no es continuo")


func test_rejects_station_far_from_route() -> void:
	var doc := TestData.small_line_document()
	doc["stations"][1]["lon"] = doc["stations"][1]["lon"] + 0.01  # ~1 km al este
	assert_error_contains(TransportDataValidator.validate_line_document(doc, bounds), "del trazado")


func test_rejects_unknown_route_level() -> void:
	var doc := TestData.small_line_document()
	doc["route"]["sections"][0]["level"] = "aereo"
	assert_error_contains(TransportDataValidator.validate_line_document(doc, bounds), "level")


func test_network_index_validation() -> void:
	assert_no_errors(TransportDataValidator.validate_network_index({"schema_version": 1, "lines": [{"id": "L1", "file": "a.json"}]}))
	assert_error_contains(TransportDataValidator.validate_network_index({"schema_version": 1, "lines": []}), "al menos 1")
	assert_error_contains(TransportDataValidator.validate_network_index({"schema_version": 1, "lines": [{"id": "L1", "file": "a.json"}, {"id": "L1", "file": "b.json"}]}), "duplicada")
	assert_error_contains(TransportDataValidator.validate_network_index({"schema_version": 1, "lines": [{"id": "L1", "file": "../x.json"}]}), "carpeta")
