extends TestCase
## Pruebas de integración de la operación (v0.2): la escena principal crea la
## simulación, los controles de tiempo la gobiernan, los trenes se dibujan y
## se pueden seleccionar, y la configuración del servicio se aplica.
##
## Para no depender del tiempo real, la simulación se adelanta con
## run_until() mientras el reloj está en pausa.

const DEMAND_OVERRIDE_PATH := "user://test_operacion/demanda.json"
const OVERRIDE_PATH := "user://test_operacion/override.json"

var main: Node
var _previous_root_size: Vector2i


func before_each() -> void:
	OperationsRepository.clear_overrides(OVERRIDE_PATH)
	DemandRepository.clear_overrides(DEMAND_OVERRIDE_PATH)
	# En modo headless la ventana mide 64×64; se usa un tamaño realista para
	# que los paneles no cubran el mapa al simular clics.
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


## Adelanta la simulación (en pausa) y redibuja los trenes y paneles.
func _advance_to(ms: int) -> void:
	var sim: RailSimulation = main.simulation
	sim.run_until(ms)
	main.map_view.update_trains(sim.fleet.units, 0.0)
	main._refresh_panels()
	await _frames(1)


func _first_unit(direction: int, state: int) -> TrainUnit:
	for u: TrainUnit in main.simulation.fleet.units:
		if u.direction == direction and u.state == state:
			return u
	return null


func test_scene_creates_paused_simulation_before_service() -> void:
	await _frames()
	assert_no_errors(main.load_errors)
	var sim: RailSimulation = main.simulation
	assert_not_null(sim, "la escena crea la simulación")
	assert_false(sim.clock.running, "arranca en pausa")
	assert_eq(sim.clock.formatted_time(), "04:55:00")
	assert_eq(sim.fleet.units.size(), sim.config.fleet_size)
	assert_eq(sim.fleet.count_in_state(TrainUnit.State.AVAILABLE), sim.config.fleet_size, "antes del servicio todas disponibles")
	var hud: Hud = main.hud
	assert_eq(hud.time_controls.time_label.text, "04:55:00")
	assert_true(hud.time_controls.state_badge.text.contains("PAUSA"))
	assert_eq(hud.operations_panel.values["total"].text, str(sim.config.fleet_size))
	assert_eq(hud.operations_panel.values["composition"].text, "10 × 2 vag. · 6 × 3 vag.")
	assert_eq(hud.operations_panel.values["cars"].text, "38")
	assert_eq(hud.operations_panel.values["running"].text, "0 en marcha")
	assert_eq(hud.operations_panel.values["departures"].text, "0 / %d" % sim.scheduled_departures_count())
	assert_false(hud.operations_panel.warning_label.visible, "la flota predeterminada alcanza")


func test_time_controls_drive_the_clock() -> void:
	await _frames()
	var sim: RailSimulation = main.simulation
	var tc: TimeControls = main.hud.time_controls
	tc.play_button.pressed.emit()
	assert_true(sim.clock.running, "Play inicia")
	assert_true(tc.state_badge.text.contains("EN MARCHA"))
	tc.speed_buttons[30].pressed.emit()
	assert_eq(sim.clock.speed_multiplier, 30)
	assert_true(tc.state_badge.text.contains("30x"))
	var t0: int = sim.clock.time_ms
	await _frames(5)
	assert_true(sim.clock.time_ms > t0, "el reloj avanza en marcha")
	tc.pause_button.pressed.emit()
	assert_false(sim.clock.running, "Pausa detiene")
	var t1: int = sim.clock.time_ms
	await _frames(5)
	assert_eq(sim.clock.time_ms, t1, "en pausa el reloj no avanza")
	tc.restart_button.pressed.emit()
	assert_eq(sim.clock.formatted_time(), "04:55:00", "Reiniciar vuelve al inicio del día")
	assert_eq(sim.clock.speed_multiplier, 30, "reiniciar conserva el multiplicador")


func test_keyboard_shortcuts() -> void:
	await _frames()
	var sim: RailSimulation = main.simulation
	_key(KEY_SPACE)
	assert_true(sim.clock.running, "Espacio reanuda")
	_key(KEY_3)
	assert_eq(sim.clock.speed_multiplier, 5, "tecla 3 = 5x")
	_key(KEY_SPACE)
	assert_false(sim.clock.running, "Espacio pausa")


func test_trains_are_drawn_on_track_in_both_directions() -> void:
	await _frames()
	await _advance_to(TestData.hms(7, 0, 0))
	var layer: TrainLayer = main.map_view.train_layer
	var sim: RailSimulation = main.simulation
	var visible := 0
	for u: TrainUnit in sim.fleet.units:
		var pos: Variant = layer.get_train_position(u.id)
		if not u.is_visible_on_track():
			continue
		visible += 1
		assert_not_null(pos, "%s visible tiene posición" % u.id)
		# Con alpha = 0 se dibuja en la posición del inicio del paso, sobre su
		# vía real (centrado detrás del frente) y desplazado hacia el exterior
		# lo que indique el zoom.
		var at := sim.rail.display_position(u, u.previous_chainage_m)
		var track: LineTrack = sim.rail.tracks[at["track"]]
		var center := clampf(at["chainage"] - u.direction * u.cars * sim.config.car_length_m * 0.5, 0.0, track.length_m)
		var px: float = 1.0 / main.map_view.camera.zoom_level()
		var dist := (pos as Vector2).distance_to(track.point_at(center))
		assert_almost_eq(dist, layer.outward_offset(px), 0.01 * px + 1e-3, "%s sobre su vía" % u.id)
		if u.is_in_trip() and at["track"] == u.track_index:
			assert_eq(u.track_index, sim.rail.track_index_for(u.direction), "%s en la vía de su sentido" % u.id)
	assert_true(visible > 0, "hay trenes visibles a las 07:00")
	assert_not_null(_first_unit(LineTrack.FORWARD, TrainUnit.State.RUNNING), "trenes hacia Periférico Sur")
	assert_not_null(_first_unit(LineTrack.BACKWARD, TrainUnit.State.RUNNING), "trenes hacia Auditorio")


func test_click_on_train_selects_it_and_shows_live_data() -> void:
	await _frames()
	await _advance_to(TestData.hms(7, 0, 0))
	var unit := _first_unit(LineTrack.FORWARD, TrainUnit.State.RUNNING)
	var map_view: MapView = main.map_view
	map_view.focus_train(unit.id, false)
	await _frames(2)
	var world: Vector2 = map_view.train_layer.get_train_position(unit.id)
	_click(map_view.camera.world_to_screen(world))
	await _frames(1)
	assert_eq(main.selected_train_id, unit.id, "clic sobre el tren lo selecciona")
	var panel: StationInfoPanel = main.hud.info_panel
	assert_true(panel.is_showing_train(), "el panel muestra el tren")
	var view: TrainInfoView = panel.train_view
	assert_eq(view.title_label.text, "Tren %s" % unit.id)
	assert_eq(view.fields["direction"].text, "Hacia Periférico Sur")
	assert_eq(view.fields["trip"].text, unit.trip_id)
	var names: PackedStringArray = main.simulation.rail.station_names
	assert_eq(view.fields["next"].text, names[unit.next_station_index])

	# Datos en vivo: al avanzar la simulación cambia la información del panel.
	var before: String = view.fields["eta"].text + view.fields["next"].text + view.fields["state"].text
	await _advance_to(main.simulation.clock.time_ms + 45_000)
	var after: String = view.fields["eta"].text + view.fields["next"].text + view.fields["state"].text
	assert_ne(after, before, "el panel se actualiza con la simulación")


func test_selecting_station_clears_train_selection() -> void:
	await _frames()
	await _advance_to(TestData.hms(7, 0, 0))
	var unit := _first_unit(LineTrack.BACKWARD, TrainUnit.State.RUNNING)
	main.select_train(unit.id)
	assert_eq(main.selected_train_id, unit.id)
	main.select_station("L1-09")
	assert_eq(main.selected_train_id, "", "seleccionar estación libera el tren")
	assert_false(main.hud.info_panel.is_showing_train())
	assert_eq(main.hud.info_panel.station_name_label.text, "Juárez")


func test_train_info_describes_each_state() -> void:
	await _frames()
	var sim: RailSimulation = main.simulation
	var line: TransitLine = main.simulated_line
	await _advance_to(TestData.hms(7, 0, 0))
	var fwd := _first_unit(LineTrack.FORWARD, TrainUnit.State.RUNNING)
	var info := TrainInfoView.describe(sim, fwd, line)
	assert_eq(info["fields"]["direction"], "Hacia Periférico Sur")
	assert_eq(info["fields"]["route"], "Auditorio → Periférico Sur")
	assert_eq(info["fields"]["composition"], "%d vagones · %d m" % [fwd.cars, fwd.cars * 30])
	assert_true((info["fields"]["speed"] as String).ends_with("km/h"))
	assert_true((info["fields"]["eta"] as String).ends_with("min"))
	assert_eq(info["color"], MapStyle.train_color(LineTrack.FORWARD))
	var bwd := _first_unit(LineTrack.BACKWARD, TrainUnit.State.RUNNING)
	info = TrainInfoView.describe(sim, bwd, line)
	assert_eq(info["fields"]["direction"], "Hacia Auditorio")
	assert_eq(info["fields"]["route"], "Periférico Sur → Auditorio")
	assert_eq(info["color"], MapStyle.train_color(LineTrack.BACKWARD))

	# En regulación ya no hay viaje: sin origen/destino ni llegada estimada.
	var layover: TrainUnit = null
	var t := sim.clock.time_ms
	while layover == null and t < TestData.hms(8, 0, 0):
		t += 10_000
		sim.run_until(t)
		for u: TrainUnit in sim.fleet.units:
			if u.state == TrainUnit.State.LAYOVER:
				layover = u
	assert_not_null(layover, "algún tren entra en regulación")
	info = TrainInfoView.describe(sim, layover, line)
	assert_true((info["fields"]["state"] as String).begins_with("Regulación en"))
	assert_eq(info["fields"].get("route", "—"), "—")
	assert_eq(info["fields"]["eta"], "—")
	assert_eq(info["fields"]["trip"], "Sin viaje asignado")


func test_config_dialog_applies_and_persists_overrides() -> void:
	await _frames()
	var hud: Hud = main.hud
	hud.operations_panel.find_child("ConfigureButton", true, false).pressed.emit()
	await _frames(1)
	var dialog: ServiceConfigDialog = hud.config_dialog
	assert_true(dialog.visible, "Configurar servicio abre el diálogo")
	dialog.set_value("headway_s", 10.0)  # minutos en el formulario
	# El usuario define cuántos trenes hay de cada número de vagones.
	assert_not_null(dialog.find_child("Input_cars_3", true, false), "fila de trenes de 3 vagones")
	dialog.set_value("cars_1", 2)
	dialog.set_value("cars_2", 0)
	dialog.set_value("cars_3", 6)
	assert_eq(dialog.fleet_total_label.text, "Total: 8 trenes · 20 vagones")
	assert_false(dialog.apply_button.disabled)
	dialog.apply_button.pressed.emit()
	await _frames(1)
	assert_false(dialog.visible, "el diálogo se cierra al aplicar")
	var sim: RailSimulation = main.simulation
	assert_eq(sim.config.headway_s, 600)
	assert_eq(sim.config.fleet_size, 8)
	assert_eq(sim.fleet.units.size(), 8, "la flota se recrea con el nuevo tamaño")
	assert_eq(sim.fleet.count_by_cars(), {1: 2, 3: 6}, "la flota tiene la composición elegida")
	assert_eq(hud.operations_panel.values["composition"].text, "2 × 1 vag. · 6 × 3 vag.")
	assert_eq(sim.clock.formatted_time(), "04:55:00", "aplicar reinicia el día")
	assert_eq(hud.operations_panel.values["headway"].text, "cada 10:00 min")
	assert_true(FileAccess.file_exists(OVERRIDE_PATH), "los ajustes se guardan fuera del código")

	# Una nueva instancia carga los ajustes guardados.
	var second: Node = load("res://scenes/main.tscn").instantiate()
	second.operations_override_path = OVERRIDE_PATH
	second.demand_override_path = DEMAND_OVERRIDE_PATH
	tree.root.add_child(second)
	await _frames(1)
	assert_eq(second.simulation.config.headway_s, 600)
	assert_eq(second.simulation.config.fleet_size, 8)
	assert_eq(second.simulation.config.trains_by_cars, {1: 2, 3: 6})
	second.queue_free()

	main.restore_default_operations()
	assert_false(FileAccess.file_exists(OVERRIDE_PATH), "restaurar borra los ajustes")
	assert_eq(sim.config.headway_s, TestData.default_operations().headway_s)
	assert_eq(sim.fleet.units.size(), TestData.default_operations().fleet_size)
	assert_eq(sim.fleet.count_by_cars(), {2: 10, 3: 6})


func test_config_dialog_rejects_invalid_values() -> void:
	await _frames()
	var dialog: ServiceConfigDialog = main.hud.config_dialog
	main.hud.open_config_dialog(main.simulation.rail, main.simulation.config)
	dialog.set_value("operating_speed_kmh", 90)  # mayor que la máxima (70)
	assert_true(dialog.apply_button.disabled, "no se puede aplicar un valor inválido")
	assert_ne(dialog.error_label.text, "")
	dialog.set_value("operating_speed_kmh", 45)
	for cars in [1, 2, 3]:
		dialog.set_value("cars_%d" % cars, 0)
	assert_true(dialog.apply_button.disabled, "la flota no puede quedar vacía")
	assert_true(dialog.error_label.text.contains("entre 1 y 60"))


func test_hold_button_stops_train_and_followers_see_signals() -> void:
	await _frames()
	await _advance_to(TestData.hms(6, 0, 0))
	var unit := _first_unit(LineTrack.FORWARD, TrainUnit.State.RUNNING)
	main.select_train(unit.id)
	await _frames(1)
	var view: TrainInfoView = main.hud.info_panel.train_view
	assert_false(view.hold_button.disabled, "un tren en viaje se puede retener")
	assert_true(view.fields["limit"].text.ends_with(")"), "muestra el límite vigente")
	assert_true(view.fields["track"].text.begins_with("V"), "muestra su vía")
	view.hold_button.pressed.emit()
	await _frames(1)
	assert_true(unit.incident_remaining_s > 0.0)
	assert_true(view.fields["state"].text.begins_with("Retenido por incidencia"))
	await _advance_to(main.simulation.clock.time_ms + 100_000)
	assert_eq(unit.speed_mps, 0.0, "detenido por la incidencia")
	var panel: OperationsPanel = main.hud.operations_panel
	assert_ne(panel.values["blocks"].text, "—")
	assert_ne(panel.values["limits"].text, "—")


func test_config_dialog_changes_running_side_and_blocks() -> void:
	await _frames()
	var dialog: ServiceConfigDialog = main.hud.config_dialog
	main.hud.open_config_dialog(main.simulation.rail, main.simulation.config)
	dialog.set_value("max_block_length_m", 300)
	var values := dialog.current_values()
	assert_eq(values["max_block_length_m"], 300)
	assert_eq(values[OperationsConfig.RUNNING_SIDE_KEY], "derecha")
	assert_true(dialog.summary_label.text.contains("hacia Periférico Sur"))
	assert_no_errors(main.apply_operations_values(values))
	assert_eq(main.simulation.config.max_block_length_m, 300)
	assert_true(main.simulation.rail.running(LineTrack.FORWARD).block_count() > 43)


func test_insufficient_fleet_is_reported_to_player() -> void:
	await _frames()
	var values: Dictionary = main.simulation.config.to_values()
	values.merge(TestData.fleet({2: 4}), true)
	assert_no_errors(main.apply_operations_values(values))
	await _advance_to(TestData.hms(7, 0, 0))
	var panel: OperationsPanel = main.hud.operations_panel
	assert_true(panel.warning_label.visible, "aviso de flota insuficiente")
	assert_true(panel.warning_label.text.contains("Flota insuficiente"))
	assert_true(panel.warning_label.text.contains("no cubiertas"))
	var sim: RailSimulation = main.simulation
	assert_true(sim.fleet.units.size() == 4, "nunca se crean unidades extra")


func _key(keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = true
	tree.root.push_input(ev)


func _click(pos: Vector2) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		tree.root.push_input(ev)
