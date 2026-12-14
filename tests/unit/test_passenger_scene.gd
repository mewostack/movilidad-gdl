extends TestCase
## Integración de los pasajeros en la escena principal (v0.3): la escena
## crea la simulación de pasajeros acoplada a los trenes y la interfaz
## muestra indicadores, fichas, mapa, estadísticas y configuración de la
## demanda con datos coherentes con el núcleo.

const OVERRIDE_PATH := "user://test_pasajeros/operacion.json"
const DEMAND_OVERRIDE_PATH := "user://test_pasajeros/demanda.json"

var main: Node
var _previous_root_size: Vector2i


func before_each() -> void:
	OperationsRepository.clear_overrides(OVERRIDE_PATH)
	DemandRepository.clear_overrides(DEMAND_OVERRIDE_PATH)
	_previous_root_size = tree.root.size
	tree.root.size = Vector2i(1600, 900)
	main = load("res://scenes/main.tscn").instantiate()
	main.operations_override_path = OVERRIDE_PATH
	main.demand_override_path = DEMAND_OVERRIDE_PATH
	tree.root.add_child(main)


func after_each() -> void:
	main.queue_free()
	OperationsRepository.clear_overrides(OVERRIDE_PATH)
	DemandRepository.clear_overrides(DEMAND_OVERRIDE_PATH)
	tree.root.size = _previous_root_size


func _frames(n: int = 3) -> void:
	for i in n:
		await tree.process_frame


func _advance_to(ms: int) -> void:
	var sim: RailSimulation = main.simulation
	sim.run_until(ms)
	main.map_view.update_trains(sim.fleet.units, 0.0)
	main._refresh_panels()
	await _frames(1)


func test_scene_creates_passengers_coupled_to_trains() -> void:
	await _frames()
	assert_no_errors(main.load_errors)
	var ps: PassengerSimulation = main.passengers
	assert_not_null(ps, "la escena crea la simulación de pasajeros")
	assert_eq(ps.vehicle_count, main.simulation.fleet.units.size(), "un vehículo por tren")
	assert_eq(ps.network.stop_count(), 20)
	assert_eq(ps.now_ms, RailDemandAdapter.absolute_ms(main.simulation), "mismo reloj que los trenes")
	var kpis: PassengerKpiView = main.hud.info_panel.passenger_kpis
	assert_true(kpis.visible, "indicadores de pasajeros en el panel general")
	assert_eq(kpis.values["generated"].text, "0", "antes del servicio no hay pasajeros")
	assert_eq(kpis.values["day_demand"].text, PassengerInfo.format_count(int(round(ps.stats.expected_day_demand))))


func test_overview_station_and_train_panels_show_passengers() -> void:
	await _frames()
	await _advance_to(TestData.hms(8, 0))
	var ps: PassengerSimulation = main.passengers
	var hud: Hud = main.hud
	var kpis: PassengerKpiView = hud.info_panel.passenger_kpis
	assert_true(ps.stats.generated > 1000, "hay demanda a las 8:00")
	assert_eq(kpis.values["generated"].text, PassengerInfo.format_count(ps.stats.generated))
	assert_eq(kpis.values["waiting"].text, PassengerInfo.format_count(ps.waiting_total()))
	assert_eq(kpis.values["in_transit"].text, PassengerInfo.format_count(ps.onboard_total()))
	assert_eq(kpis.values["completed"].text, PassengerInfo.format_count(ps.stats.completed))

	# Estación con más gente esperando.
	var busiest := 0
	for s in ps.network.stop_count():
		if ps.waiting_at(s) > ps.waiting_at(busiest):
			busiest = s
	var station_id := ps.network.stop_ids[busiest]
	main.select_station(station_id)
	main._refresh_panels()
	await _frames(1)
	var view: StationPassengersView = hud.info_panel.station_passengers
	assert_true(view.visible, "sección de pasajeros en la ficha")
	assert_eq(view.waiting_label.text, PassengerInfo.format_count(ps.waiting_at(busiest)))
	var by_dir := 0
	for r in view.direction_list.rows:
		by_dir += int(r["value"])
	assert_eq(by_dir, ps.waiting_at(busiest), "la espera por sentido suma el total")
	var by_dest := 0
	for r in view.destination_list.rows:
		by_dest += int(r["value"])
	assert_eq(by_dest, ps.waiting_at(busiest), "la espera por destino suma el total")
	assert_eq(view.fields["served"].text, PassengerInfo.format_count(ps.stats.stop_boarded[busiest]))

	# Tren con más pasajeros a bordo.
	var loaded := 0
	for v in ps.vehicle_count:
		if ps.vehicle_load(v) > ps.vehicle_load(loaded):
			loaded = v
	assert_true(ps.vehicle_load(loaded) > 0, "hay trenes con pasajeros")
	main.select_train(ps.vehicle_names[loaded])
	await _frames(1)
	var tv: TrainInfoView = hud.info_panel.train_view
	assert_true(tv.passengers_box.visible, "sección de pasajeros en la ficha del tren")
	assert_eq(tv.passenger_fields["onboard"].text, PassengerInfo.format_count(ps.vehicle_load(loaded)))
	assert_almost_eq(tv.occupancy_meter.value, float(ps.vehicle_load(loaded)), 0.5)
	assert_eq(int(tv.occupancy_meter.scale_max), ps.vehicle_maximum[loaded], "la barra llega a la capacidad máxima")
	assert_eq(int(tv.occupancy_meter.marker), ps.vehicle_nominal[loaded], "la marca está en la capacidad nominal")


func test_map_shows_waiting_halos_and_train_occupancy() -> void:
	await _frames()
	await _advance_to(TestData.hms(7, 30))
	var ps: PassengerSimulation = main.passengers
	var stations: Dictionary = main.map_view.station_layer._waiting
	assert_eq(stations.size(), 20, "un marcador por estación")
	for s in ps.network.stop_count():
		assert_eq(stations[ps.network.stop_ids[s]]["waiting"], ps.waiting_at(s))
	var trains: Dictionary = main.map_view.train_layer._occupancy
	assert_eq(trains.size(), ps.vehicle_count)
	for v in ps.vehicle_count:
		assert_almost_eq(trains[ps.vehicle_names[v]]["fill"], float(ps.vehicle_load(v)) / ps.vehicle_maximum[v], 1e-9)


func test_statistics_dialog_shows_hourly_series() -> void:
	await _frames()
	await _advance_to(TestData.hms(9, 0))
	var hud: Hud = main.hud
	var ps: PassengerSimulation = main.passengers
	(hud.info_panel.passenger_kpis.find_child("StatisticsButton", true, false) as Button).pressed.emit()
	await _frames(1)
	var dlg: StatisticsDialog = hud.statistics_dialog
	assert_true(dlg.visible, "se abre el panel de estadísticas")
	assert_eq(dlg.demand_chart.series.size(), 2, "demanda y transportados")
	var total := 0.0
	for v: float in dlg.demand_chart.series[0]["values"]:
		total += v
	assert_almost_eq(total, float(ps.stats.generated), 0.5, "la demanda por hora suma la demanda del día")
	var transported := 0.0
	for v: float in dlg.demand_chart.series[1]["values"]:
		transported += v
	assert_almost_eq(transported, float(ps.stats.boarded), 0.5)
	assert_eq(dlg.demand_list.rows.size(), StatisticsDialog.TOP_STATIONS)
	assert_true(dlg.demand_list.rows[0]["value"] >= dlg.demand_list.rows[1]["value"], "ordenadas de mayor a menor")
	assert_eq(dlg.trips_bar.total(), ps.stats.completed + ps.onboard_total() + ps.waiting_total() + ps.in_access_total() + ps.stats.unserved)
	assert_true(dlg.scenario_label.text.contains("provisional"), "el escenario se identifica como provisional")
	assert_true(dlg.demand_chart._get_tooltip(dlg.demand_chart.plot_rect().get_center()).contains("Demanda"), "ayuda emergente con valores")


func test_demand_settings_are_applied_saved_and_restored() -> void:
	await _frames()
	var hud: Hud = main.hud
	hud.configure_requested.emit()
	var dlg: ServiceConfigDialog = hud.config_dialog
	assert_true(dlg.visible)
	assert_true((dlg.find_child("DemandSection", true, false) as Control).visible, "sección de demanda en el diálogo")
	var demand := dlg.current_demand_values()
	assert_almost_eq(float(demand["intensity"]), main.passengers.config.intensity, 1e-9)
	dlg.set_value("demand_intensity", 200)
	dlg.set_value("demand_max_wait", 20)
	dlg.apply_button.pressed.emit()
	await _frames(1)
	var ps: PassengerSimulation = main.passengers
	assert_almost_eq(ps.config.intensity, 2.0, 1e-9, "intensidad aplicada")
	assert_eq(ps.config.max_wait_s, 1200, "espera máxima aplicada")
	assert_almost_eq(ps.stats.expected_day_demand, 2.0 * 145_000.0, 1.0, "la demanda del día se duplica")
	assert_true(FileAccess.file_exists(DEMAND_OVERRIDE_PATH), "los ajustes de demanda se guardan")
	assert_eq(main.simulation.clock.formatted_time(), "04:55:00", "aplicar reinicia el día")

	main.restore_default_operations()
	assert_false(FileAccess.file_exists(DEMAND_OVERRIDE_PATH), "restaurar borra los ajustes de demanda")
	assert_almost_eq(main.passengers.config.intensity, 1.0, 1e-9)
	assert_almost_eq(main.passengers.stats.expected_day_demand, 145_000.0, 1.0)
	hud.config_dialog.hide()


func test_passenger_info_formatting() -> void:
	assert_eq(PassengerInfo.format_count(0), "0")
	assert_eq(PassengerInfo.format_count(999), "999")
	assert_eq(PassengerInfo.format_count(145000), "145,000")
	assert_eq(PassengerInfo.format_count(1234567), "1,234,567")
	assert_eq(PassengerInfo.level_color(0, 4), PassengerInfo.LEVEL_COLORS[0])
	assert_eq(PassengerInfo.level_color(3, 4), PassengerInfo.LEVEL_COLORS[3])
	assert_eq(HourlyChart.nice_max(0.0), 1.0)
	assert_eq(HourlyChart.nice_max(7.0), 10.0)
	assert_eq(HourlyChart.nice_max(1800.0), 2000.0)
	assert_eq(HourlyChart.nice_max(230.0), 250.0)
	assert_eq(HourlyChart.nice_max(5.0), 5.0)
	assert_eq(HourlyChart.grid_divisions(5.0), 5, "marcas de 1 en 1")
	assert_eq(HourlyChart.grid_divisions(2000.0), 4, "marcas de 500 en 500")
	assert_eq(HourlyChart.grid_divisions(250.0), 5, "marcas de 50 en 50")
