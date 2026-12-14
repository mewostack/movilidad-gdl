class_name Hud
extends CanvasLayer
## Interfaz superpuesta al mapa. Construye y posiciona los componentes y
## expone una API mínima al controlador principal (sin lógica de juego).

signal station_requested(station_id: String)
signal center_station_requested(station_id: String)
signal overview_requested
signal zoom_in_requested
signal zoom_out_requested
signal home_requested
signal layout_changed
signal center_train_requested(train_id: String)
signal hold_train_requested(train_id: String)
signal play_requested
signal pause_requested
signal restart_requested
signal speed_requested(multiplier: int)
signal configure_requested
signal config_apply_requested(values: Dictionary)
signal config_restore_requested
signal config_demand_apply_requested(values: Dictionary)
signal statistics_requested

const MARGIN := 12.0

var root: Control
var top_bar: TopBar
var info_panel: StationInfoPanel
var legend: LegendPanel
var map_controls: MapControls
var scale_bar: ScaleBar
var error_overlay: ErrorOverlay
var operations_panel: OperationsPanel
var config_dialog: ServiceConfigDialog
var time_controls: TimeControls
var statistics_dialog: StatisticsDialog
## Refresco del panel de estadísticas: uno de cada N refrescos de paneles.
const STATISTICS_REFRESH_EVERY := 5
var _statistics_tick := 0
var _coords_label: Label
var _attribution: Label


func _ready() -> void:
	root = Control.new()
	root.name = "Root"
	root.theme = UiTheme.build()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	top_bar = TopBar.new()
	_anchor(top_bar, 0, 0, 1, 0, 0, 0, 0, TopBar.HEIGHT)
	root.add_child(top_bar)
	time_controls = top_bar.time_controls
	time_controls.play_pressed.connect(func() -> void: play_requested.emit())
	time_controls.pause_pressed.connect(func() -> void: pause_requested.emit())
	time_controls.restart_pressed.connect(func() -> void: restart_requested.emit())
	time_controls.speed_selected.connect(func(m: int) -> void: speed_requested.emit(m))

	operations_panel = OperationsPanel.new()
	_anchor(operations_panel, 0, 0, 0, 0, MARGIN, TopBar.HEIGHT + MARGIN, MARGIN + OperationsPanel.WIDTH, TopBar.HEIGHT + MARGIN)
	operations_panel.configure_requested.connect(func() -> void: configure_requested.emit())
	root.add_child(operations_panel)

	info_panel = StationInfoPanel.new()
	_anchor(info_panel, 1, 0, 1, 1, -(StationInfoPanel.WIDTH + MARGIN), TopBar.HEIGHT + MARGIN, -MARGIN, -MARGIN)
	info_panel.station_requested.connect(func(id: String) -> void: station_requested.emit(id))
	info_panel.center_requested.connect(func(id: String) -> void: center_station_requested.emit(id))
	info_panel.overview_requested.connect(func() -> void: overview_requested.emit())
	info_panel.center_train_requested.connect(func(id: String) -> void: center_train_requested.emit(id))
	info_panel.hold_train_requested.connect(func(id: String) -> void: hold_train_requested.emit(id))
	info_panel.statistics_requested.connect(func() -> void: statistics_requested.emit())
	root.add_child(info_panel)

	var right_of_map := -(StationInfoPanel.WIDTH + 2.0 * MARGIN)
	map_controls = MapControls.new()
	_anchor(map_controls, 1, 1, 1, 1, right_of_map - MapControls.BUTTON_SIZE.x, -190, right_of_map, -48)
	map_controls.zoom_in_pressed.connect(func() -> void: zoom_in_requested.emit())
	map_controls.zoom_out_pressed.connect(func() -> void: zoom_out_requested.emit())
	map_controls.center_pressed.connect(func() -> void: home_requested.emit())
	root.add_child(map_controls)

	_attribution = UiTheme.label("", UiTheme.CAPTION)
	_attribution.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_anchor(_attribution, 1, 1, 1, 1, right_of_map - 600, -30, right_of_map, -MARGIN)
	_attribution.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_attribution)

	root.add_child(_build_footer())

	legend = LegendPanel.new()
	legend.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_anchor(legend, 0, 1, 0, 1, MARGIN, -60, MARGIN + 250, -60)
	root.add_child(legend)

	config_dialog = ServiceConfigDialog.new()
	config_dialog.apply_requested.connect(func(v: Dictionary) -> void: config_apply_requested.emit(v))
	config_dialog.restore_defaults_requested.connect(func() -> void: config_restore_requested.emit())
	config_dialog.demand_apply_requested.connect(func(v: Dictionary) -> void: config_demand_apply_requested.emit(v))
	root.add_child(config_dialog)

	statistics_dialog = StatisticsDialog.new()
	root.add_child(statistics_dialog)

	error_overlay = ErrorOverlay.new()
	error_overlay.set_anchors_preset(Control.PRESET_CENTER)
	error_overlay.grow_horizontal = Control.GROW_DIRECTION_BOTH
	error_overlay.grow_vertical = Control.GROW_DIRECTION_BOTH
	root.add_child(error_overlay)

	get_viewport().size_changed.connect(func() -> void: layout_changed.emit())


func setup(network: TransportNetwork, map_data: MapData) -> void:
	info_panel.setup(network)
	legend.setup(network)
	_attribution.text = "Datos: %s (ODbL)" % (map_data.attribution if not map_data.attribution.is_empty() else "© OpenStreetMap contributors")


## Píxeles cubiertos por la UI fija: (izquierda, arriba, derecha, abajo).
func map_insets() -> Vector4:
	return Vector4(0.0, TopBar.HEIGHT, StationInfoPanel.WIDTH + 2.0 * MARGIN, 0.0)


func show_station(station: Station) -> void:
	info_panel.show_station(station)


func show_overview() -> void:
	info_panel.show_overview()


func show_train(info: Dictionary) -> void:
	info_panel.show_train(info)


func show_simulation(sim: RailSimulation, line_name: String) -> void:
	time_controls.show_clock(sim.clock)
	operations_panel.show_simulation(sim, line_name)


## Indicadores de pasajeros (null si la simulación no tiene pasajeros).
func show_passengers(ps: PassengerSimulation) -> void:
	info_panel.show_passengers(ps)
	if statistics_dialog.visible:
		_statistics_tick = (_statistics_tick + 1) % STATISTICS_REFRESH_EVERY
		if _statistics_tick == 0:
			statistics_dialog.refresh(ps)


func open_statistics(ps: PassengerSimulation) -> void:
	if ps:
		statistics_dialog.open(ps)


func setup_passenger_legend(scenario: DemandScenario) -> void:
	var stations := PackedStringArray()
	for l in scenario.station_levels:
		stations.append(l.name)
	var vehicles := PackedStringArray()
	for l in scenario.vehicle_levels:
		vehicles.append(l.name)
	legend.setup_passengers(stations, vehicles)


func show_clock(clock: SimulationClock) -> void:
	time_controls.show_clock(clock)


func open_config_dialog(rail: RailLine, config: OperationsConfig, demand: DemandConfig = null) -> void:
	config_dialog.open(rail, config, demand)


func set_pointer_lon_lat(lon_lat: Vector2) -> void:
	_coords_label.text = "%.5f° %s, %.5f° %s" % [absf(lon_lat.y), "N" if lon_lat.y >= 0 else "S", absf(lon_lat.x), "E" if lon_lat.x >= 0 else "O"]


func set_meters_per_pixel(value: float) -> void:
	scale_bar.set_meters_per_pixel(value)


func show_errors(errors: PackedStringArray, blocking: bool) -> void:
	error_overlay.show_errors(errors, blocking)


func _build_footer() -> Control:
	var footer := PanelContainer.new()
	footer.name = "Footer"
	footer.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.PANEL_BG, 8, UiTheme.PANEL_BORDER, 10, 4))
	_anchor(footer, 0, 1, 0, 1, MARGIN, -44, MARGIN + 640, -MARGIN)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	footer.add_child(row)
	scale_bar = ScaleBar.new()
	scale_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(scale_bar)
	_coords_label = UiTheme.label("—", UiTheme.MUTED)
	_coords_label.custom_minimum_size.x = 190
	_coords_label.add_theme_font_size_override("font_size", 12)
	row.add_child(_coords_label)
	var hint := UiTheme.label("Arrastrar: mover · Rueda: zoom · Clic: estación o tren · Espacio: pausa", UiTheme.CAPTION)
	row.add_child(hint)
	return footer


static func _anchor(c: Control, al: float, at: float, ar: float, ab: float, ol: float, ot: float, o_r: float, ob: float) -> void:
	c.anchor_left = al
	c.anchor_top = at
	c.anchor_right = ar
	c.anchor_bottom = ab
	c.offset_left = ol
	c.offset_top = ot
	c.offset_right = o_r
	c.offset_bottom = ob
