extends TestCase
## Pruebas de integración: la escena principal abre, muestra el mapa y
## responde a clic, zoom y desplazamiento con datos correctos en el panel.

var main: Node


const DEMAND_OVERRIDE_PATH := "user://test_escena/demanda.json"
const OVERRIDE_PATH := "user://test_escena/override.json"


func before_each() -> void:
	OperationsRepository.clear_overrides(OVERRIDE_PATH)
	DemandRepository.clear_overrides(DEMAND_OVERRIDE_PATH)
	main = load("res://scenes/main.tscn").instantiate()
	main.operations_override_path = OVERRIDE_PATH
	main.demand_override_path = DEMAND_OVERRIDE_PATH
	tree.root.add_child(main)


func after_each() -> void:
	main.queue_free()
	OperationsRepository.clear_overrides(OVERRIDE_PATH)
	DemandRepository.clear_overrides(DEMAND_OVERRIDE_PATH)


func _frames(n: int = 3) -> void:
	for i in n:
		await tree.process_frame


func test_scene_opens_without_load_errors() -> void:
	await _frames()
	assert_no_errors(main.load_errors)
	assert_eq(main.network.get_all_stations().size(), 20)
	assert_eq(main.map_data.municipalities.size(), 5)
	assert_true(main.hud.info_panel.overview_view.visible, "panel en vista de línea")


func test_select_station_shows_correct_data() -> void:
	await _frames()
	main.select_station("L1-09")
	var panel: StationInfoPanel = main.hud.info_panel
	assert_true(panel.detail_view.visible)
	assert_eq(panel.station_name_label.text, "Juárez")
	assert_eq(panel.order_label.text, "Estación 9 de 20")
	assert_eq(panel.fields["line"].text, "Línea 1")
	assert_eq(panel.fields["type"].text, "Subterránea")
	assert_eq(panel.fields["lat"].text, "20.675030° N")
	assert_eq(panel.fields["lon"].text, "103.354720° O")
	assert_eq(panel.previous_button.text, "Refugio")
	assert_eq(panel.next_button.text, "Mexicaltzingo")


func test_terminal_station_neighbours() -> void:
	await _frames()
	main.select_station("L1-20")
	var panel: StationInfoPanel = main.hud.info_panel
	assert_eq(panel.station_name_label.text, "Periférico Sur")
	assert_eq(panel.previous_button.text, "Santuario Mártires de Cristo Rey")
	assert_true(panel.next_button.disabled, "sin estación siguiente")
	assert_true(panel.order_label.text.contains("Terminal"))


func test_every_station_is_selectable_by_click() -> void:
	await _frames()
	var map_view: MapView = main.map_view
	for st: Station in main.network.get_all_stations():
		map_view.focus_station(st.id, false)
		await _frames(2)
		var world: Vector2 = map_view.station_layer.get_station_position(st.id)
		_click(map_view.camera.world_to_screen(world))
		await _frames(1)
		assert_eq(main.selected_station_id, st.id, "clic sobre %s" % st.name)
		assert_eq(main.hud.info_panel.station_name_label.text, st.name)


func test_click_on_empty_map_clears_selection() -> void:
	await _frames()
	main.select_station("L1-05")
	_click(Vector2(900, 250))  # zona sin estaciones ni paneles en la vista inicial
	await _frames(1)
	assert_eq(main.selected_station_id, "")
	assert_true(main.hud.info_panel.overview_view.visible)


func test_neighbour_button_navigates() -> void:
	await _frames()
	main.select_station("L1-09")
	main.hud.info_panel.next_button.pressed.emit()
	await _frames(1)
	assert_eq(main.selected_station_id, "L1-10")
	assert_eq(main.hud.info_panel.station_name_label.text, "Mexicaltzingo")


func test_wheel_zoom_and_drag_pan() -> void:
	await _frames()
	var cam: MapCamera = main.map_view.camera
	var z0 := cam.zoom_level()
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = Vector2(500, 450)
	tree.root.push_input(wheel)
	await _frames(1)
	assert_true(cam.zoom_level() > z0, "la rueda acerca el mapa")

	var p0 := cam.position
	_mouse_button(Vector2(500, 450), true)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(600, 500)
	motion.relative = Vector2(100, 50)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	tree.root.push_input(motion)
	_mouse_button(Vector2(600, 500), false)
	await _frames(1)
	assert_true(cam.position.distance_to(p0) > 1.0, "arrastrar desplaza el mapa")
	assert_eq(main.selected_station_id, "", "arrastrar no selecciona")


func test_zoom_buttons_and_home() -> void:
	await _frames()
	var cam: MapCamera = main.map_view.camera
	var home_zoom := cam.zoom_level()
	var home_pos := cam.position
	main.hud.map_controls.get_node("ZoomInButton").pressed.emit()
	await tree.create_timer(0.35).timeout
	assert_true(cam.zoom_level() > home_zoom * 1.3, "botón + acerca")
	main.hud.map_controls.get_node("CenterButton").pressed.emit()
	await tree.create_timer(0.6).timeout
	assert_almost_eq(cam.zoom_level(), home_zoom, home_zoom * 0.01, "centrar restaura el zoom")
	assert_true(cam.position.distance_to(home_pos) < 5.0, "centrar restaura la posición")


func _click(pos: Vector2) -> void:
	_mouse_button(pos, true)
	_mouse_button(pos, false)


func _mouse_button(pos: Vector2, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = pos
	ev.global_position = pos
	tree.root.push_input(ev)
