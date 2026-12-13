extends Node
## Controlador principal: carga los datos, construye la vista del mapa y la
## interfaz, y coordina la selección de estaciones.
##
## Es la única pieza que conoce a la vez el mapa y la UI; ambos se comunican
## a través de él mediante señales.

@onready var map_view: MapView = $MapView
@onready var hud: Hud = $Hud

var network: TransportNetwork
var map_data: MapData
var selected_station_id := ""
## Errores de carga (vacío si todo fue correcto). Útil para pruebas.
var load_errors := PackedStringArray()


func _ready() -> void:
	get_window().title = "%s v%s" % [AppConfig.GAME_TITLE, AppConfig.version()]
	var bounds := AppConfig.data_bounds()
	var map_result := MapRepository.load_map(AppConfig.MUNICIPALITIES_PATH, AppConfig.ROADS_PATH, AppConfig.RAILWAYS_PATH, bounds)
	var transport_result := TransportRepository.load_network(AppConfig.TRANSPORT_INDEX_PATH, bounds)
	map_data = map_result.map_data
	network = transport_result.network
	load_errors.append_array(map_result.errors)
	load_errors.append_array(transport_result.errors)
	for e in load_errors:
		push_error(e)

	map_view.setup(AppConfig.create_projection(), map_data, network, AppConfig.HOME_VIEW_BOUNDS)
	hud.setup(network, map_data)
	_connect_signals()
	_apply_insets()
	map_view.go_home(false)

	if not load_errors.is_empty():
		var blocking := not map_result.usable or network.is_empty()
		hud.show_errors(load_errors, blocking)


func select_station(station_id: String, focus: bool = false) -> void:
	var station := network.get_station(station_id)
	if station == null:
		push_warning("Estación desconocida: %s" % station_id)
		return
	selected_station_id = station_id
	map_view.set_selected_station(station_id)
	hud.show_station(station)
	if focus:
		map_view.focus_station(station_id)


func clear_selection() -> void:
	selected_station_id = ""
	map_view.set_selected_station("")
	hud.show_overview()


func _connect_signals() -> void:
	map_view.station_clicked.connect(func(id: String) -> void: select_station(id))
	map_view.empty_area_clicked.connect(clear_selection)
	map_view.pointer_moved.connect(hud.set_pointer_lon_lat)
	map_view.view_changed.connect(func(_z: float) -> void: hud.set_meters_per_pixel(map_view.meters_per_pixel()))
	hud.station_requested.connect(func(id: String) -> void: select_station(id, true))
	hud.center_station_requested.connect(func(id: String) -> void: map_view.focus_station(id))
	hud.overview_requested.connect(clear_selection)
	hud.zoom_in_requested.connect(func() -> void: map_view.zoom_step(true))
	hud.zoom_out_requested.connect(func() -> void: map_view.zoom_step(false))
	hud.home_requested.connect(func() -> void: map_view.go_home())
	hud.layout_changed.connect(_apply_insets)
	hud.set_meters_per_pixel(map_view.meters_per_pixel())


func _apply_insets() -> void:
	var i := hud.map_insets()
	map_view.set_view_insets(i.x, i.y, i.z, i.w)
