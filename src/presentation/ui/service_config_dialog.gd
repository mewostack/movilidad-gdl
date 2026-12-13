class_name ServiceConfigDialog
extends Control
## Diálogo modal para configurar el servicio de una línea: horario,
## frecuencia, composición de la flota (trenes por número de vagones),
## velocidades y tiempos. Calcula en vivo la duración del viaje y los trenes
## necesarios.

signal apply_requested(values: Dictionary)
signal restore_defaults_requested

const CAPTION_WIDTH := 220.0

var _track: LineTrack
var _base_config: OperationsConfig
var _inputs: Dictionary = {}  # clave -> SpinBox (horas: [SpinBox h, SpinBox m]; flota: "cars_N")
var _fleet_grid: GridContainer
var fleet_total_label: Label
var summary_label: Label
var error_label: Label
var apply_button: Button


func _init() -> void:
	name = "ServiceConfigDialog"
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP  # bloquea el mapa mientras está abierto
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 520
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)

	box.add_child(UiTheme.label("Configurar servicio · Línea 1", UiTheme.HEADING))
	var intro := UiTheme.label("Al aplicar los cambios se reinicia el día.", UiTheme.MUTED)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(intro)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	_add_time_row(grid, "service_start", "Inicio del servicio")
	_add_time_row(grid, "service_end", "Última salida")
	_add_row(grid, "headway_s", "Intervalo entre trenes (min)", 1.0, 60.0, 0.5)
	_add_row(grid, "max_speed_kmh", "Velocidad máxima (km/h)", 10, 120, 1)
	_add_row(grid, "operating_speed_kmh", "Velocidad operativa (km/h)", 5, 120, 1)
	_add_row(grid, "dwell_time_s", "Tiempo de parada (s)", 0, 300, 1)
	_add_row(grid, "terminal_layover_s", "Regulación en terminales (min)", 0.0, 30.0, 0.5)

	box.add_child(HSeparator.new())
	box.add_child(UiTheme.label("FLOTA · TRENES POR NÚMERO DE VAGONES", UiTheme.SECTION))
	_fleet_grid = GridContainer.new()
	_fleet_grid.name = "FleetGrid"
	_fleet_grid.columns = 2
	_fleet_grid.add_theme_constant_override("h_separation", 12)
	_fleet_grid.add_theme_constant_override("v_separation", 6)
	box.add_child(_fleet_grid)
	fleet_total_label = UiTheme.label("", UiTheme.MUTED)
	fleet_total_label.name = "FleetTotalLabel"
	box.add_child(fleet_total_label)

	summary_label = UiTheme.label("", UiTheme.MUTED)
	summary_label.name = "SummaryLabel"
	summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(summary_label)
	error_label = UiTheme.label("", UiTheme.MUTED)
	error_label.add_theme_color_override("font_color", UiTheme.ERROR)
	error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(error_label)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	var restore := Button.new()
	restore.name = "RestoreButton"
	restore.text = "Restaurar predeterminados"
	restore.pressed.connect(func() -> void: restore_defaults_requested.emit())
	buttons.add_child(restore)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(spacer)
	var cancel := Button.new()
	cancel.name = "CancelButton"
	cancel.text = "Cancelar"
	cancel.pressed.connect(hide)
	buttons.add_child(cancel)
	apply_button = Button.new()
	apply_button.name = "ApplyButton"
	apply_button.text = "Aplicar y reiniciar el día"
	apply_button.pressed.connect(_on_apply)
	buttons.add_child(apply_button)
	box.add_child(buttons)


func open(track: LineTrack, config: OperationsConfig) -> void:
	_track = track
	_base_config = config
	var v := config.to_values()
	for key in ["service_start", "service_end"]:
		var hm: PackedStringArray = (v[key] as String).split(":")
		_inputs[key][0].set_value_no_signal(hm[0].to_int())
		_inputs[key][1].set_value_no_signal(hm[1].to_int())
	_inputs["headway_s"].set_value_no_signal(v["headway_s"] / 60.0)
	_inputs["terminal_layover_s"].set_value_no_signal(v["terminal_layover_s"] / 60.0)
	for key in ["max_speed_kmh", "operating_speed_kmh", "dwell_time_s"]:
		_inputs[key].set_value_no_signal(v[key])
	_build_fleet_rows(config)
	_refresh()
	show()


## Valores actuales del formulario en el formato de OperationsConfig.
func current_values() -> Dictionary:
	var v := _base_config.to_values()
	for key in ["service_start", "service_end"]:
		v[key] = "%02d:%02d" % [int(_inputs[key][0].value), int(_inputs[key][1].value)]
	v["headway_s"] = int(round(_inputs["headway_s"].value * 60.0))
	v["terminal_layover_s"] = int(round(_inputs["terminal_layover_s"].value * 60.0))
	var by_cars := {}
	for cars in range(1, _base_config.max_cars_per_train + 1):
		by_cars[cars] = int(_inputs[_fleet_key(cars)].value)
	v[OperationsConfig.COMPOSITION_KEY] = OperationsConfig.composition(by_cars)
	v["max_speed_kmh"] = float(_inputs["max_speed_kmh"].value)
	v["operating_speed_kmh"] = float(_inputs["operating_speed_kmh"].value)
	v["dwell_time_s"] = int(_inputs["dwell_time_s"].value)
	return v


func set_value(key: String, value: float) -> void:
	var input: Variant = _inputs[key]
	(input as SpinBox).value = value
	_refresh()


func _refresh() -> void:
	if _base_config == null:
		return
	var values := current_values()
	var errors := OperationsConfig.validate_values(values)
	var trains := 0
	var cars_total := 0
	for entry: Dictionary in values[OperationsConfig.COMPOSITION_KEY]:
		trains += int(entry["trains"])
		cars_total += int(entry["trains"]) * int(entry["cars"])
	fleet_total_label.text = "Total: %d trenes · %d vagones" % [trains, cars_total]
	error_label.text = "\n".join(errors)
	apply_button.disabled = not errors.is_empty()
	if not errors.is_empty():
		summary_label.text = ""
		return
	var cfg := _base_config.duplicate_config()
	cfg.apply_values(values)
	var t := RailSimulation.measure_one_way_time_s(_track, cfg)
	var required := RailSimulation.required_units_for(t, cfg)
	var deps := ServiceSchedule.departure_times(cfg.service_start_ms, cfg.service_end_ms, cfg.headway_ms()).size()
	summary_label.text = "Viaje terminal a terminal: %s min · velocidad comercial %.1f km/h · %d salidas por sentido · trenes necesarios: %d%s" % [
		SimTime.format_duration(t), _track.length_m / t * 3.6, deps, required,
		"" if cfg.fleet_size >= required else "  ⚠ la flota (%d trenes) no alcanza" % cfg.fleet_size]


func _on_apply() -> void:
	var values := current_values()
	if OperationsConfig.validate_values(values).is_empty():
		apply_requested.emit(values)
		hide()


func _add_row(grid: GridContainer, key: String, caption: String, min_v: float, max_v: float, step: float) -> void:
	var caption_label := UiTheme.label(caption, UiTheme.MUTED)
	caption_label.custom_minimum_size.x = CAPTION_WIDTH  # alinea las dos tablas
	grid.add_child(caption_label)
	var spin := SpinBox.new()
	spin.name = "Input_" + key
	spin.min_value = min_v
	spin.max_value = max_v
	spin.step = step
	spin.custom_minimum_size.x = 110
	spin.value_changed.connect(func(_v: float) -> void: _refresh())
	grid.add_child(spin)
	_inputs[key] = spin


func _add_time_row(grid: GridContainer, key: String, caption: String) -> void:
	var caption_label := UiTheme.label(caption, UiTheme.MUTED)
	caption_label.custom_minimum_size.x = CAPTION_WIDTH  # alinea las dos tablas
	grid.add_child(caption_label)
	var row := HBoxContainer.new()
	var h := SpinBox.new()
	h.max_value = 23
	h.suffix = "h"
	var m := SpinBox.new()
	m.max_value = 59
	m.suffix = "min"
	for s in [h, m]:
		s.value_changed.connect(func(_v: float) -> void: _refresh())
		row.add_child(s)
	grid.add_child(row)
	_inputs[key] = [h, m]


static func _fleet_key(cars: int) -> String:
	return "cars_%d" % cars


## Una fila por composición posible (1..máximo de vagones por tren).
func _build_fleet_rows(config: OperationsConfig) -> void:
	for child in _fleet_grid.get_children():
		_fleet_grid.remove_child(child)
		child.queue_free()
	for key: String in _inputs.keys():
		if key.begins_with("cars_"):
			_inputs.erase(key)
	for cars in range(1, config.max_cars_per_train + 1):
		var caption := "Trenes de %d %s (%.0f m)" % [cars, "vagón" if cars == 1 else "vagones", config.train_length_m(cars)]
		_add_row(_fleet_grid, _fleet_key(cars), caption, 0, OperationsConfig.FLEET_LIMITS[1], 1)
		_inputs[_fleet_key(cars)].set_value_no_signal(config.trains_by_cars.get(cars, 0))
