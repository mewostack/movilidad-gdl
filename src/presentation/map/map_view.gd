class_name MapView
extends Node2D
## Vista del mapa: agrupa las capas y la cámara, y traduce la entrada del
## ratón/teclado/trackpad en navegación y selección de estaciones.
##
## No conoce la UI: comunica la interacción mediante señales.

signal station_clicked(station_id: String)
signal train_clicked(train_id: String)
signal empty_area_clicked
signal pointer_moved(lon_lat: Vector2)
signal view_changed(zoom_level: float)

const WHEEL_ZOOM_FACTOR := 1.2
const BUTTON_ZOOM_FACTOR := 1.6
const KEY_PAN_PX := 120.0
const DRAG_THRESHOLD_PX := 5.0
const FOCUS_MIN_ZOOM := 0.22
## Margen alrededor de los municipios dentro del cual se puede desplazar.
const PAN_MARGIN_M := 5000.0

@onready var base_layer: BaseMapLayer = $BaseMapLayer
@onready var line_layer: TransitLineLayer = $TransitLineLayer
@onready var station_layer: StationLayer = $StationLayer
@onready var train_layer: TrainLayer = $TrainLayer
@onready var camera: MapCamera = $MapCamera

var projection: GeoProjection
## Píxeles de pantalla cubiertos por la UI (izq, arriba, der, abajo).
var _insets := Vector4.ZERO
var _home_rect := Rect2()
var _press_position := Vector2.ZERO
var _pressed := false
var _dragging := false


func _ready() -> void:
	camera.view_changed.connect(_on_camera_view_changed)


func setup(p_projection: GeoProjection, map_data: MapData, network: TransportNetwork, home_bounds: Array) -> void:
	projection = p_projection
	base_layer.setup(map_data, projection)
	line_layer.setup(network.get_lines(), projection)
	station_layer.setup(network.get_all_stations(), network, projection)
	_home_rect = projection.project_bbox(home_bounds[0], home_bounds[1], home_bounds[2], home_bounds[3])
	camera.pan_bounds = _compute_pan_bounds(map_data).grow(PAN_MARGIN_M)
	_on_camera_view_changed()


func set_view_insets(left: float, top: float, right: float, bottom: float) -> void:
	_insets = Vector4(left, top, right, bottom)


## Encuadra el núcleo urbano de la ZMG (vista inicial y botón "centrar").
func go_home(animate: bool = true) -> void:
	fit_rect(_home_rect, animate)


func fit_rect(rect: Rect2, animate: bool = true) -> void:
	var avail := _visible_area_size()
	var z := minf(avail.x / maxf(rect.size.x, 1.0), avail.y / maxf(rect.size.y, 1.0))
	center_on(rect.get_center(), z, animate)


## Centra un punto del mundo en el área visible (descontando la UI).
func center_on(world: Vector2, zoom_level: float, animate: bool = true) -> void:
	var z := clampf(zoom_level, MapCamera.MIN_ZOOM, MapCamera.MAX_ZOOM)
	var offset_px := Vector2((_insets.z - _insets.x) * 0.5, (_insets.w - _insets.y) * 0.5)
	camera.animate_to(world + offset_px / z, z, 0.45 if animate else 0.0)


func focus_station(station_id: String, animate: bool = true) -> void:
	var pos: Variant = station_layer.get_station_position(station_id)
	if pos != null:
		center_on(pos, maxf(camera.zoom_level(), FOCUS_MIN_ZOOM), animate)


func set_selected_station(station_id: String) -> void:
	station_layer.set_selected(station_id)


func setup_trains(rail: RailLine, car_length_m: float) -> void:
	train_layer.setup(rail, car_length_m)


func update_trains(units: Array[TrainUnit], alpha: float) -> void:
	train_layer.update_from(units, alpha)


## Pasajeros sobre el mapa: halos de espera por estación y ocupación de los
## trenes (diccionarios de PassengerInfo; vacíos para ocultarlos).
func update_passengers(stations: Dictionary, trains: Dictionary) -> void:
	station_layer.set_waiting(stations)
	train_layer.set_occupancy(trains)


func set_selected_train(train_id: String) -> void:
	train_layer.set_selected(train_id)


func focus_train(train_id: String, animate: bool = true) -> void:
	var pos: Variant = train_layer.get_train_position(train_id)
	if pos != null:
		center_on(pos, maxf(camera.zoom_level(), FOCUS_MIN_ZOOM), animate)


## Elemento seleccionable más cercano a un punto: {"kind": "station"|"train"|"", "id"}.
func pick_at(world: Vector2) -> Dictionary:
	var station_id := station_layer.station_at(world)
	var train_id := train_layer.train_at(world)
	if station_id.is_empty() and train_id.is_empty():
		return {"kind": "", "id": ""}
	if train_id.is_empty():
		return {"kind": "station", "id": station_id}
	if station_id.is_empty():
		return {"kind": "train", "id": train_id}
	var ds := world.distance_to(station_layer.get_station_position(station_id))
	var dt := world.distance_to(train_layer.get_train_position(train_id))
	return {"kind": "station", "id": station_id} if ds <= dt else {"kind": "train", "id": train_id}


## Zoom mediante botones: hacia el centro del área visible.
func zoom_step(zoom_in: bool) -> void:
	var center := _visible_area_center()
	var factor := BUTTON_ZOOM_FACTOR if zoom_in else 1.0 / BUTTON_ZOOM_FACTOR
	var world := camera.screen_to_world(center)
	var target_zoom := clampf(camera.zoom_level() * factor, MapCamera.MIN_ZOOM, MapCamera.MAX_ZOOM)
	# Mantiene fijo el punto del mundo situado en el centro del área visible.
	var target_center := world - (center - get_viewport_rect().size * 0.5) / target_zoom
	camera.animate_to(target_center, target_zoom, 0.2)


func meters_per_pixel() -> float:
	return 1.0 / camera.zoom_level()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_handle_mouse_button(event)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event)
	elif event is InputEventMagnifyGesture:
		camera.zoom_at_screen_point(event.factor, event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventPanGesture:
		camera.pan_by_screen_delta(-event.delta * 20.0)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed:
		_handle_key(event)


func _handle_mouse_button(event: InputEventMouseButton) -> void:
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			if event.pressed:
				camera.zoom_at_screen_point(WHEEL_ZOOM_FACTOR * maxf(event.factor, 1.0), event.position)
		MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				camera.zoom_at_screen_point(1.0 / (WHEEL_ZOOM_FACTOR * maxf(event.factor, 1.0)), event.position)
		MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
			if event.pressed:
				_pressed = true
				_dragging = false
				_press_position = event.position
			else:
				var was_click := _pressed and not _dragging and event.button_index == MOUSE_BUTTON_LEFT
				_pressed = false
				_dragging = false
				if was_click:
					_click_at(event.position)
		_:
			return
	get_viewport().set_input_as_handled()


func _handle_mouse_motion(event: InputEventMouseMotion) -> void:
	if _pressed:
		if not _dragging and event.position.distance_to(_press_position) > DRAG_THRESHOLD_PX:
			_dragging = true
			camera.pan_by_screen_delta(event.position - _press_position)
		elif _dragging:
			camera.pan_by_screen_delta(event.relative)
	var world := camera.screen_to_world(event.position)
	var hovered := {"kind": "", "id": ""} if _dragging else pick_at(world)
	station_layer.set_hovered(hovered["id"] if hovered["kind"] == "station" else "")
	train_layer.set_hovered(hovered["id"] if hovered["kind"] == "train" else "")
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if not hovered["kind"].is_empty() else (Input.CURSOR_DRAG if _dragging else Input.CURSOR_ARROW))
	if projection:
		pointer_moved.emit(projection.unproject(world))


func _handle_key(event: InputEventKey) -> void:
	match event.keycode:
		KEY_PLUS, KEY_KP_ADD, KEY_EQUAL:
			zoom_step(true)
		KEY_MINUS, KEY_KP_SUBTRACT:
			zoom_step(false)
		KEY_LEFT, KEY_A:
			camera.pan_by_screen_delta(Vector2(KEY_PAN_PX, 0))
		KEY_RIGHT, KEY_D:
			camera.pan_by_screen_delta(Vector2(-KEY_PAN_PX, 0))
		KEY_UP, KEY_W:
			camera.pan_by_screen_delta(Vector2(0, KEY_PAN_PX))
		KEY_DOWN, KEY_S:
			camera.pan_by_screen_delta(Vector2(0, -KEY_PAN_PX))
		KEY_HOME, KEY_C:
			go_home()
		KEY_ESCAPE:
			empty_area_clicked.emit()
		_:
			return
	get_viewport().set_input_as_handled()


func _click_at(screen_point: Vector2) -> void:
	var hit := pick_at(camera.screen_to_world(screen_point))
	match hit["kind"]:
		"station":
			station_clicked.emit(hit["id"])
		"train":
			train_clicked.emit(hit["id"])
		_:
			empty_area_clicked.emit()


func _on_camera_view_changed() -> void:
	var z := camera.zoom_level()
	base_layer.set_zoom(z)
	line_layer.set_zoom(z)
	station_layer.set_zoom(z)
	train_layer.set_zoom(z)
	view_changed.emit(z)


func _visible_area_size() -> Vector2:
	var vp := get_viewport_rect().size
	return Vector2(vp.x - _insets.x - _insets.z, vp.y - _insets.y - _insets.w) * 0.92


func _visible_area_center() -> Vector2:
	var vp := get_viewport_rect().size
	return Vector2((_insets.x + vp.x - _insets.z) * 0.5, (_insets.y + vp.y - _insets.w) * 0.5)


func _compute_pan_bounds(map_data: MapData) -> Rect2:
	var rect := Rect2()
	var first := true
	for m in map_data.municipalities:
		for ring: Array in m.rings:
			for pair: Array in ring:
				var p := projection.project(pair[0], pair[1])
				if first:
					rect = Rect2(p, Vector2.ZERO)
					first = false
				else:
					rect = rect.expand(p)
	return rect if not first else _home_rect
