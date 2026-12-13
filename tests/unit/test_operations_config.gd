extends TestCase
## Configuración operativa: validación, clasificación y ajustes del jugador.

const USER_PATH := "user://test_operaciones/override.json"


func after_each() -> void:
	OperationsRepository.clear_overrides(USER_PATH)


func test_default_config_is_valid_and_classified() -> void:
	var r := OperationsRepository.load_config(TestData.OPERATIONS_PATH)
	assert_no_errors(r.errors)
	var cfg := r.config
	assert_eq(cfg.line_id, "L1")
	assert_eq(SimTime.format_hm(cfg.service_start_ms), "05:00")
	assert_eq(SimTime.format_hm(cfg.service_end_ms), "23:00")
	assert_eq(cfg.headway_s, 360)
	for key in cfg.to_values():
		assert_true(OperationsConfig.CLASSIFICATIONS.has(cfg.classification_of(key)), "clasificación de %s" % key)
		assert_true(not str(cfg.provenance[key]["note"]).is_empty(), "nota de %s" % key)


func test_no_estimated_value_is_labelled_official() -> void:
	# Mientras no haya una fuente primaria de SITEUR, ningún valor es oficial.
	var cfg := TestData.default_operations()
	for key in cfg.provenance:
		assert_ne(cfg.classification_of(key), "oficial_verificado", key)


func test_validation_rejects_bad_values() -> void:
	var values := TestData.default_operations().to_values()
	var bad := values.duplicate()
	bad["service_end"] = "04:00"
	assert_error_contains(OperationsConfig.validate_values(bad), "posterior")
	bad = values.duplicate()
	bad["operating_speed_kmh"] = 90
	assert_error_contains(OperationsConfig.validate_values(bad), "velocidad máxima")
	bad = values.duplicate()
	bad["headway_s"] = 10
	assert_error_contains(OperationsConfig.validate_values(bad), "fuera de rango")
	bad = values.duplicate()
	bad["fleet_size"] = 3.5
	assert_error_contains(OperationsConfig.validate_values(bad), "entero")
	bad = values.duplicate()
	bad["service_start"] = "5 am"
	assert_error_contains(OperationsConfig.validate_values(bad), "HH:MM")


func test_document_validation() -> void:
	assert_error_contains(OperationsConfig.validate_document([]), "objeto")
	var doc: Dictionary = JsonFileLoader.load_file(TestData.OPERATIONS_PATH).data
	doc["parameters"]["dwell_time_s"]["classification"] = "inventado"
	assert_error_contains(OperationsConfig.validate_document(doc), "classification")


func test_cruise_speed_is_limited_by_max() -> void:
	var cfg := TestData.default_operations()
	assert_almost_eq(cfg.cruise_speed_mps(), 45.0 / 3.6, 1e-6)


func test_player_overrides_round_trip() -> void:
	var cfg := TestData.default_operations()
	var values := cfg.to_values()
	values["headway_s"] = 300
	values["fleet_size"] = 20
	cfg.apply_values(values)
	assert_eq(OperationsRepository.save_overrides(cfg, USER_PATH), "")
	var r := OperationsRepository.load_config(TestData.OPERATIONS_PATH, USER_PATH)
	assert_no_errors(r.errors)
	assert_true(r.has_overrides)
	assert_eq(r.config.headway_s, 300)
	assert_eq(r.config.fleet_size, 20)
	assert_eq(r.config.classification_of("headway_s"), "estimado", "conserva la procedencia")


func test_invalid_overrides_are_ignored_with_warning() -> void:
	DirAccess.make_dir_recursive_absolute(USER_PATH.get_base_dir())
	var f := FileAccess.open(USER_PATH, FileAccess.WRITE)
	f.store_string('{"headway_s": -5}')
	f.close()
	var r := OperationsRepository.load_config(TestData.OPERATIONS_PATH, USER_PATH)
	assert_no_errors(r.errors)
	assert_false(r.has_overrides)
	assert_eq(r.config.headway_s, 360)
	assert_eq(r.warnings.size(), 1)
