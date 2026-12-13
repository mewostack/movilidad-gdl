extends TestCase
## Registro de la red y navegación anterior/siguiente.

var network: TransportNetwork


func before_each() -> void:
	network = TransportRepository.load_network(AppConfig.TRANSPORT_INDEX_PATH, AppConfig.data_bounds()).network


func test_lookup_by_id() -> void:
	var st := network.get_station("L1-09")
	assert_not_null(st)
	assert_eq(st.name, "Juárez")
	assert_null(network.get_station("NO-EXISTE"))


func test_previous_and_next() -> void:
	var juarez := network.get_station("L1-09")
	assert_eq(network.get_previous_station(juarez).name, "Refugio")
	assert_eq(network.get_next_station(juarez).name, "Mexicaltzingo")


func test_termini_have_no_neighbour_outside_line() -> void:
	assert_null(network.get_previous_station(network.get_station("L1-01")))
	assert_null(network.get_next_station(network.get_station("L1-20")))


func test_walk_whole_line_forward() -> void:
	var st := network.get_station("L1-01")
	var count := 1
	while network.get_next_station(st) != null:
		st = network.get_next_station(st)
		count += 1
	assert_eq(count, 20)
	assert_eq(st.name, "Periférico Sur")


func test_line_of_station() -> void:
	assert_eq(network.line_of(network.get_station("L1-05")).id, "L1")


func test_duplicate_line_is_rejected() -> void:
	var line := network.get_line("L1")
	assert_true(network.add_line(line).contains("ya está registrada"))


func test_repository_reports_missing_index() -> void:
	var r := TransportRepository.load_network("res://tests/fixtures/no_existe.json", AppConfig.data_bounds())
	assert_false(r.ok())
	assert_error_contains(r.errors, "No existe")


func test_repository_skips_invalid_line_file() -> void:
	# Un índice que apunta a un JSON roto: se informa el error sin abortar.
	var dir := "user://test_repo"
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(dir.path_join("network.json"), FileAccess.WRITE)
	f.store_string('{"schema_version": 1, "lines": [{"id": "LX", "file": "roto.json"}]}')
	f.close()
	f = FileAccess.open(dir.path_join("roto.json"), FileAccess.WRITE)
	f.store_string("{ roto")
	f.close()
	var r := TransportRepository.load_network(dir.path_join("network.json"), AppConfig.data_bounds())
	assert_false(r.ok())
	assert_true(r.network.is_empty())
	assert_error_contains(r.errors, "JSON inválido")
