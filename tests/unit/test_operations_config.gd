extends TestCase
## Configuración operativa: validación, composición de la flota y ajustes
## del jugador.

const USER_PATH := "user://test_operaciones/override.json"


func after_each() -> void:
	OperationsRepository.clear_overrides(USER_PATH)


func test_default_config_is_valid() -> void:
	var r := OperationsRepository.load_config(TestData.OPERATIONS_PATH)
	assert_no_errors(r.errors)
	var cfg := r.config
	assert_eq(cfg.line_id, "L1")
	assert_eq(SimTime.format_hm(cfg.service_start_ms), "05:00")
	assert_eq(SimTime.format_hm(cfg.service_end_ms), "23:00")
	assert_eq(cfg.headway_s, 360)
	assert_eq(cfg.fleet_size, 16)
	assert_eq(cfg.trains_by_cars, {2: 10, 3: 6})
	assert_eq(cfg.max_cars_per_train, 3)
	assert_almost_eq(cfg.train_length_m(2), 60.0, 1e-6)
	assert_eq(cfg.running_side, "derecha")
	assert_almost_eq(cfg.lateral_acceleration_mps2, 0.8, 1e-9)
	assert_eq(cfg.max_block_length_m, 500)
	assert_eq(cfg.section_speed_limits, [])


func test_track_parameters_are_validated() -> void:
	var values := TestData.default_operations().to_values()
	values[OperationsConfig.RUNNING_SIDE_KEY] = "centro"
	assert_error_contains(OperationsConfig.validate_values(values), "running_side")
	values = TestData.default_operations().to_values()
	values["max_block_length_m"] = 50
	assert_error_contains(OperationsConfig.validate_values(values), "max_block_length_m")
	values = TestData.default_operations().to_values()
	values["lateral_acceleration_mps2"] = 3.0
	assert_error_contains(OperationsConfig.validate_values(values), "lateral_acceleration_mps2")
	values = TestData.default_operations().to_values()
	values[OperationsConfig.SECTION_LIMITS_KEY] = "rápido"
	assert_error_contains(OperationsConfig.validate_values(values), "section_speed_limits")


func test_old_player_overrides_keep_new_defaults() -> void:
	# Ajustes guardados antes de existir los parámetros de vía.
	DirAccess.make_dir_recursive_absolute(USER_PATH.get_base_dir())
	var f := FileAccess.open(USER_PATH, FileAccess.WRITE)
	f.store_string('{"headway_s": 300}')
	f.close()
	var r := OperationsRepository.load_config(TestData.OPERATIONS_PATH, USER_PATH)
	assert_no_errors(r.errors)
	assert_true(r.has_overrides)
	assert_eq(r.config.headway_s, 300)
	assert_eq(r.config.running_side, "derecha")
	assert_eq(r.config.max_block_length_m, 500)
	OperationsRepository.clear_overrides(USER_PATH)


func test_cars_per_train_lists_every_train() -> void:
	var cfg := TestData.default_operations()
	var cars := cfg.cars_per_train()
	assert_eq(cars.size(), 16)
	assert_eq(cars[0], 2)
	assert_eq(cars[9], 2)
	assert_eq(cars[10], 3)
	assert_eq(cars[15], 3)
	assert_eq(cfg.total_cars(), 38)


func test_composition_serialization_skips_empty_groups() -> void:
	assert_eq(OperationsConfig.composition({3: 6, 1: 0, 2: 10}), [{"cars": 2, "trains": 10}, {"cars": 3, "trains": 6}])


func test_composition_validation() -> void:
	var values := TestData.default_operations().to_values()
	var key := OperationsConfig.COMPOSITION_KEY
	var bad := values.duplicate(true)
	bad[key] = [{"cars": 4, "trains": 2}]
	assert_error_contains(OperationsConfig.validate_values(bad), "entre 1 y 3")
	bad = values.duplicate(true)
	bad[key] = [{"cars": 2, "trains": 0}]
	assert_error_contains(OperationsConfig.validate_values(bad), "entre 1 y 60")
	bad = values.duplicate(true)
	bad[key] = [{"cars": 2, "trains": 40}, {"cars": 3, "trains": 30}]
	assert_error_contains(OperationsConfig.validate_values(bad), "entre 1 y 60")
	bad = values.duplicate(true)
	bad[key] = [{"cars": 2, "trains": 3}, {"cars": 2, "trains": 1}]
	assert_error_contains(OperationsConfig.validate_values(bad), "repetida")
	bad = values.duplicate(true)
	bad[key] = [{"cars": 2, "trains": 2.5}]
	assert_error_contains(OperationsConfig.validate_values(bad), "entero")
	bad = values.duplicate(true)
	bad[key] = 16
	assert_error_contains(OperationsConfig.validate_values(bad), "lista")
	# El máximo de vagones por tren limita la composición.
	bad = values.duplicate(true)
	bad["max_cars_per_train"] = 2
	assert_error_contains(OperationsConfig.validate_values(bad), "entre 1 y 2")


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
	bad["dwell_time_s"] = 3.5
	assert_error_contains(OperationsConfig.validate_values(bad), "entero")
	bad = values.duplicate()
	bad["service_start"] = "5 am"
	assert_error_contains(OperationsConfig.validate_values(bad), "HH:MM")


func test_document_validation() -> void:
	assert_error_contains(OperationsConfig.validate_document([]), "objeto")
	var doc: Dictionary = JsonFileLoader.load_file(TestData.OPERATIONS_PATH).data
	var missing: Dictionary = doc.duplicate(true)
	missing["parameters"].erase("headway_s")
	assert_error_contains(OperationsConfig.validate_document(missing), "headway_s")
	var old: Dictionary = doc.duplicate(true)
	old["schema_version"] = 1
	assert_error_contains(OperationsConfig.validate_document(old), "schema_version")
	var bad_value: Dictionary = doc.duplicate(true)
	bad_value["parameters"]["dwell_time_s"] = -1
	assert_error_contains(OperationsConfig.validate_document(bad_value), "dwell_time_s")


func test_cruise_speed_is_limited_by_max() -> void:
	var cfg := TestData.default_operations()
	assert_almost_eq(cfg.cruise_speed_mps(), 45.0 / 3.6, 1e-6)


func test_player_overrides_round_trip() -> void:
	var cfg := TestData.default_operations()
	var values := cfg.to_values()
	values["headway_s"] = 300
	values.merge(TestData.fleet({1: 4, 3: 16}), true)
	cfg.apply_values(values)
	assert_eq(OperationsRepository.save_overrides(cfg, USER_PATH), "")
	var r := OperationsRepository.load_config(TestData.OPERATIONS_PATH, USER_PATH)
	assert_no_errors(r.errors)
	assert_true(r.has_overrides)
	assert_eq(r.config.headway_s, 300)
	assert_eq(r.config.fleet_size, 20)
	assert_eq(r.config.trains_by_cars, {1: 4, 3: 16})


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
