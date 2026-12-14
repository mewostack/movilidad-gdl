extends Node
## Controlador principal: carga los datos, construye la vista del mapa, la
## interfaz, la simulación ferroviaria y la de pasajeros, y coordina la
## selección de estaciones y trenes.
##
## Es la única pieza que conoce a la vez el mapa, la UI y la simulación;
## todos se comunican a través de él mediante señales.

## Frecuencia de refresco de los paneles de texto (Hz). Los trenes se
## redibujan en cada fotograma.
const PANEL_REFRESH_HZ := 10.0
## Duración de la retención por incidencia que el jugador puede provocar (s).
const INCIDENT_HOLD_S := 120.0

@onready var map_view: MapView = $MapView
@onready var hud: Hud = $Hud
@onready var runner: SimulationRunner = $SimulationRunner

var network: TransportNetwork
var map_data: MapData
var simulation: RailSimulation
var simulated_line: TransitLine
## Pasajeros de la línea simulada (null si la demanda no pudo cargarse: el
## juego sigue funcionando sin pasajeros).
var passengers: PassengerSimulation
var demand_adapter: RailDemandAdapter
var selected_station_id := ""
var selected_train_id := ""
## Ruta de los ajustes del jugador (modificable antes de _ready, p. ej. en pruebas).
var operations_override_path := AppConfig.OPERATIONS_OVERRIDE_PATH
var demand_override_path := AppConfig.DEMAND_OVERRIDE_PATH
## Errores de carga (vacío si todo fue correcto). Útil para pruebas.
var load_errors := PackedStringArray()
var load_warnings := PackedStringArray()
var _panel_timer := 0.0


func _ready() -> void:
	get_window().title = "%s v%s" % [AppConfig.GAME_TITLE, AppConfig.version()]
	var bounds := AppConfig.data_bounds()
	var map_result := MapRepository.load_map(AppConfig.MUNICIPALITIES_PATH, AppConfig.ROADS_PATH, AppConfig.RAILWAYS_PATH, bounds)
	var transport_result := TransportRepository.load_network(AppConfig.TRANSPORT_INDEX_PATH, bounds)
	map_data = map_result.map_data
	network = transport_result.network
	load_errors.append_array(map_result.errors)
	load_errors.append_array(transport_result.errors)

	map_view.setup(AppConfig.create_projection(), map_data, network, AppConfig.HOME_VIEW_BOUNDS)
	hud.setup(network, map_data)
	_setup_simulation()
	for e in load_errors:
		push_error(e)
	for w in load_warnings:
		push_warning(w)
	_connect_signals()
	_apply_insets()
	map_view.go_home(false)
	_refresh_panels()

	if not load_errors.is_empty():
		var blocking := not map_result.usable or network.is_empty()
		hud.show_errors(load_errors, blocking)


func _process(delta: float) -> void:
	_panel_timer += delta
	if _panel_timer >= 1.0 / PANEL_REFRESH_HZ:
		_panel_timer = 0.0
		_refresh_panels()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo) or simulation == null:
		return
	match event.keycode:
		KEY_SPACE:
			runner.toggle()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			runner.set_speed(SimulationClock.SPEED_MULTIPLIERS[event.keycode - KEY_1])
		_:
			return
	get_viewport().set_input_as_handled()


# --- Selección -----------------------------------------------------------------

func select_station(station_id: String, focus: bool = false) -> void:
	var station := network.get_station(station_id)
	if station == null:
		push_warning("Estación desconocida: %s" % station_id)
		return
	_clear_train_selection()
	selected_station_id = station_id
	map_view.set_selected_station(station_id)
	hud.show_station(station)
	if focus:
		map_view.focus_station(station_id)


func select_train(train_id: String, focus: bool = false) -> void:
	if simulation == null or simulation.fleet.get_unit(train_id) == null:
		push_warning("Tren desconocido: %s" % train_id)
		return
	selected_station_id = ""
	map_view.set_selected_station("")
	selected_train_id = train_id
	map_view.set_selected_train(train_id)
	_refresh_train_panel()
	if focus:
		map_view.focus_train(train_id)


func clear_selection() -> void:
	selected_station_id = ""
	map_view.set_selected_station("")
	_clear_train_selection()
	hud.show_overview()


func _clear_train_selection() -> void:
	selected_train_id = ""
	map_view.set_selected_train("")


# --- Simulación ----------------------------------------------------------------

func _setup_simulation() -> void:
	simulated_line = network.get_line(AppConfig.SIMULATED_LINE_ID)
	if simulated_line == null:
		load_errors.append("Operación: no existe la línea %s" % AppConfig.SIMULATED_LINE_ID)
		return
	var rail_result := RailLine.build(simulated_line, map_view.projection)
	load_errors.append_array(rail_result.errors)
	var ops := OperationsRepository.load_config(AppConfig.OPERATIONS_PATH, operations_override_path)
	load_errors.append_array(ops.errors)
	load_warnings.append_array(ops.warnings)
	if rail_result.rail == null or ops.config == null:
		return
	var rail_errors := rail_result.rail.config_errors(ops.config)
	if not rail_errors.is_empty() and ops.has_overrides:
		# Ajustes del jugador incompatibles con la línea: se usan los predeterminados.
		load_warnings.append("Ajustes del jugador ignorados: %s" % "; ".join(rail_errors))
		ops = OperationsRepository.load_config(AppConfig.OPERATIONS_PATH)
		rail_errors = rail_result.rail.config_errors(ops.config)
	if not rail_errors.is_empty():
		load_errors.append_array(rail_errors)
		return
	simulation = RailSimulation.new(rail_result.rail, ops.config)
	_setup_passengers()
	map_view.setup_trains(simulation.rail, ops.config.car_length_m)
	runner.setup(simulation)


## Escenario de demanda, tipos de vehículo y simulación de pasajeros
## acoplada a la ferroviaria. Un error aquí no impide operar los trenes.
func _setup_passengers() -> void:
	var catalog_result := VehicleTypeCatalog.load_file(AppConfig.VEHICLE_TYPES_PATH)
	var demand := DemandRepository.load_scenario(AppConfig.DEMAND_PATH, demand_override_path)
	var errors := PackedStringArray()
	errors.append_array(catalog_result.errors)
	errors.append_array(demand.errors)
	load_warnings.append_array(demand.warnings)
	if demand.scenario:
		errors.append_array(demand.scenario.network_errors(network))
	var vehicle: VehicleType = null
	if catalog_result.catalog:
		vehicle = catalog_result.catalog.get_type(simulation.config.vehicle_type_id)
		if vehicle == null:
			errors.append("Operación: tipo de vehículo desconocido '%s'" % simulation.config.vehicle_type_id)
	if not errors.is_empty():
		for e in errors:
			load_errors.append("Pasajeros: %s" % e)
		return
	var lines: Array[TransitLine] = [simulated_line]
	passengers = PassengerSimulation.new(ServiceNetwork.from_lines(lines), demand.scenario, demand.config)
	demand_adapter = RailDemandAdapter.new(passengers, simulation, vehicle)
	hud.setup_passenger_legend(demand.scenario)


## Cambia los parámetros de demanda y los guarda. Se aplican al reiniciar
## el día (`restart` lo reinicia ahora).
func apply_demand_values(values: Dictionary, restart: bool = false) -> PackedStringArray:
	var errors := DemandConfig.validate_values(values)
	if not errors.is_empty() or passengers == null:
		return errors
	var cfg := passengers.config.duplicate_config()
	cfg.apply_values(values)
	var save_error := DemandRepository.save_overrides(cfg, demand_override_path)
	if not save_error.is_empty():
		push_warning(save_error)
	passengers.apply_config(cfg)
	if restart:
		runner.reset_day()
	return errors


## Aplica nuevos parámetros (desde el diálogo), los guarda y reinicia el día.
func apply_operations_values(values: Dictionary) -> PackedStringArray:
	var errors := OperationsConfig.validate_values(values)
	if not errors.is_empty() or simulation == null:
		return errors
	var cfg := simulation.config.duplicate_config()
	cfg.apply_values(values)
	errors = simulation.rail.config_errors(cfg)
	if not errors.is_empty():
		return errors
	var save_error := OperationsRepository.save_overrides(cfg, operations_override_path)
	if not save_error.is_empty():
		push_warning(save_error)
	runner.apply_config(cfg)
	map_view.setup_trains(simulation.rail, cfg.car_length_m)
	return errors


func restore_default_operations() -> void:
	OperationsRepository.clear_overrides(operations_override_path)
	DemandRepository.clear_overrides(demand_override_path)
	if passengers:
		var demand := DemandRepository.load_scenario(AppConfig.DEMAND_PATH)
		if demand.config:
			passengers.apply_config(demand.config)
	var ops := OperationsRepository.load_config(AppConfig.OPERATIONS_PATH)
	if ops.config:
		runner.apply_config(ops.config)
		map_view.setup_trains(simulation.rail, ops.config.car_length_m)
		hud.open_config_dialog(simulation.rail, simulation.config, passengers.config if passengers else null)


## Retiene un tren en viaje (incidencia) durante INCIDENT_HOLD_S.
func hold_train(train_id: String) -> bool:
	if simulation == null or not simulation.hold_unit(train_id, INCIDENT_HOLD_S):
		return false
	_refresh_train_panel()
	return true


func _on_frame_advanced(alpha: float) -> void:
	map_view.update_trains(simulation.fleet.units, alpha)


func _on_simulation_reset() -> void:
	if not selected_train_id.is_empty():
		clear_selection()
	map_view.update_trains(simulation.fleet.units, 0.0)
	_refresh_panels()


func _refresh_panels() -> void:
	if simulation == null:
		return
	hud.show_simulation(simulation, simulated_line.name)
	hud.show_passengers(passengers)
	if passengers:
		map_view.update_passengers(PassengerInfo.station_markers(passengers), PassengerInfo.vehicle_markers(passengers))
	_refresh_train_panel()


func _refresh_train_panel() -> void:
	if selected_train_id.is_empty():
		return
	var unit := simulation.fleet.get_unit(selected_train_id)
	if unit:
		var info := TrainInfoView.describe(simulation, unit, simulated_line)
		if passengers:
			var v := RailDemandAdapter.vehicle_of(simulation, unit.id)
			if v >= 0 and v < passengers.vehicle_count:
				info["passengers"] = PassengerInfo.train(passengers, v)
		hud.show_train(info)


# --- Conexiones ----------------------------------------------------------------

func _connect_signals() -> void:
	map_view.station_clicked.connect(func(id: String) -> void: select_station(id))
	map_view.train_clicked.connect(func(id: String) -> void: select_train(id))
	map_view.empty_area_clicked.connect(clear_selection)
	map_view.pointer_moved.connect(hud.set_pointer_lon_lat)
	map_view.view_changed.connect(func(_z: float) -> void: hud.set_meters_per_pixel(map_view.meters_per_pixel()))
	hud.station_requested.connect(func(id: String) -> void: select_station(id, true))
	hud.center_station_requested.connect(func(id: String) -> void: map_view.focus_station(id))
	hud.center_train_requested.connect(func(id: String) -> void: map_view.focus_train(id))
	hud.overview_requested.connect(clear_selection)
	hud.zoom_in_requested.connect(func() -> void: map_view.zoom_step(true))
	hud.zoom_out_requested.connect(func() -> void: map_view.zoom_step(false))
	hud.home_requested.connect(func() -> void: map_view.go_home())
	hud.layout_changed.connect(_apply_insets)
	hud.set_meters_per_pixel(map_view.meters_per_pixel())
	if simulation == null:
		return
	runner.frame_advanced.connect(_on_frame_advanced)
	runner.simulation_reset.connect(_on_simulation_reset)
	runner.state_changed.connect(_refresh_panels)
	hud.play_requested.connect(runner.play)
	hud.pause_requested.connect(runner.pause)
	hud.restart_requested.connect(runner.reset_day)
	hud.speed_requested.connect(runner.set_speed)
	hud.configure_requested.connect(func() -> void: hud.open_config_dialog(simulation.rail, simulation.config, passengers.config if passengers else null))
	hud.config_demand_apply_requested.connect(func(v: Dictionary) -> void: apply_demand_values(v))
	hud.config_apply_requested.connect(apply_operations_values)
	hud.statistics_requested.connect(func() -> void: hud.open_statistics(passengers))
	hud.config_restore_requested.connect(restore_default_operations)
	hud.hold_train_requested.connect(hold_train)


func _apply_insets() -> void:
	var i := hud.map_insets()
	map_view.set_view_insets(i.x, i.y, i.z, i.w)
