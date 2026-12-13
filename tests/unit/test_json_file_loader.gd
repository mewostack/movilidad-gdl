extends TestCase
## Cargador JSON: errores descriptivos sin abortar.


func test_missing_file_reports_error() -> void:
	var r := JsonFileLoader.load_file("res://tests/fixtures/no_existe.json")
	assert_false(r.ok)
	assert_true(r.error.contains("No existe"), r.error)


func test_invalid_syntax_reports_line() -> void:
	var r := JsonFileLoader.load_file("res://tests/fixtures/invalid_syntax.json")
	assert_false(r.ok)
	assert_true(r.error.contains("JSON inválido"), r.error)


func test_empty_text_is_error() -> void:
	assert_false(JsonFileLoader.parse_text("   ").ok)


func test_valid_text() -> void:
	var r := JsonFileLoader.parse_text('{"a": [1, 2]}')
	assert_true(r.ok)
	assert_eq(r.data["a"].size(), 2)


func test_all_data_files_are_valid_json() -> void:
	for path in [AppConfig.TRANSPORT_INDEX_PATH, TestData.LINE_1_PATH, AppConfig.MUNICIPALITIES_PATH, AppConfig.ROADS_PATH, AppConfig.RAILWAYS_PATH]:
		var r := JsonFileLoader.load_file(path)
		assert_true(r.ok, "%s: %s" % [path, r.error])
