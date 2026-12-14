class_name ServiceConfigDialog
extends Control
## Diálogo modal para configurar el servicio de una línea: horario,
## frecuencia, composición de la flota (trenes por número de vagones),
## velocidades, tiempos, vía (sentido de circulación, curvas y cantones) y
## demanda de pasajeros (intensidad, semilla, abordaje y espera máxima).
## Calcula en vivo la duración del viaje y los trenes necesarios.

## Se emite antes que apply_requested cuando hay pasajeros.
signal demand_apply_requested(values: Dictionary)
signal apply_requested(values: Dictionary)
signal restore_defaults_requested

const CAPTION_WIDTH := 220.0

var _rail: RailLine
var _running_side: OptionButton
var _base_config: OperationsConfig
var _base_demand: DemandConfig
var _policy: OptionButton
var _demand_box: VBoxContainer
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
	panel.custom_minimum_size.x = 1000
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

	# Dos columnas: servicio y flota | vía y demanda.
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 28)
	box.add_child(columns)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(left)
	columns.add_child(VSeparator.new())
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(right)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 6)
	left.add_child(grid)
	_add_time_row(grid, "service_start", "Inicio del servicio")
	_add_time_row(grid, "service_end", "Última salida")
	_add_row(grid, "headway_s", "Intervalo entre trenes (min)", 1.0, 60.0, 0.5)
	_add_row(grid, "max_speed_kmh", "Velocidad máxima (km/h)", 10, 120, 1)
	_add_row(grid, "operating_speed_kmh", "Velocidad operativa (km/h)", 5, 120, 1)
	_add_row(grid, "dwell_time_s", "Tiempo de parada (s)", 0, 300, 1)
	_add_row(grid, "terminal_layover_s", "Regulación en terminales (min)", 0.0, 30.0, 0.5)

	left.add_child(HSeparator.new())
	left.add_child(UiTheme.label("FLOTA · TRENES POR NÚMERO DE VAGONES", UiTheme.SECTION))
	_fleet_grid = GridContainer.new()
	_fleet_grid.name = "FleetGrid"
	_fleet_grid.columns = 2
	_fleet_grid.add_theme_constant_override("h_separation", 12)
	_fleet_grid.add_theme_constant_override("v_separation", 6)
	left.add_child(_fleet_grid)
	fleet_total_label = UiTheme.label("", UiTheme.MUTED)
	fleet_total_label.name = "FleetTotalLabel"
	left.add_child(fleet_total_label)

	right.add_child(UiTheme.label("VÍA Y SEÑALIZACIÓN", UiTheme.SECTION))
	var track_grid := GridContainer.new()
	track_grid.columns = 2
	track_grid.add_theme_constant_override("h_separation", 12)
	track_grid.add_theme_constant_override("v_separation", 6)
	right.add_child(track_grid)
	var side_caption := UiTheme.label("Circulación", UiTheme.MUTED)
	side_caption.custom_minimum_size.x = CAPTION_WIDTH
	track_grid.add_child(side_caption)
	_running_side = OptionButton.new()
	_running_side.name = "Input_running_side"
	for side: String in OperationsConfig.RUNNING_SIDES:
		_running_side.add_item("Por la %s" % side)
	_running_side.item_selected.connect(func(_i: int) -> void: _refresh())
	track_grid.add_child(_running_side)
	_add_row(track_grid, "lateral_acceleration_mps2", "Aceleración lateral en curva (m/s²)", 0.3, 1.5, 0.05)
	_add_row(track_grid, "max_block_length_m", "Longitud máxima de cantón (m)", 100, 5000, 50)

	_demand_box = VBoxContainer.new()
	_demand_box.name = "DemandSection"
	_demand_box.add_theme_constant_override("separation", 10)
	right.add_child(_demand_box)
	_demand_box.add_child(HSeparator.new())
	_demand_box.add_child(UiTheme.label("DEMANDA DE PASAJEROS", UiTheme.SECTION))
	var demand_grid := GridContainer.new()
	demand_grid.columns = 2
	demand_grid.add_theme_constant_override("h_separation", 12)
	demand_grid.add_theme_constant_override("v_separation", 6)
	_demand_box.add_child(demand_grid)
	_add_row(demand_grid, "demand_intensity", "Intensidad de la demanda (%)", 0, 500, 5)
	_add_row(demand_grid, "demand_seed", "Semilla aleatoria", 0, 2147483647, 1)
	var policy_caption := UiTheme.label("Abordaje con el tren lleno", UiTheme.MUTED)
	policy_caption.custom_minimum_size.x = CAPTION_WIDTH
	demand_grid.add_child(policy_caption)
	_policy = OptionButton.new()
	_policy.name = "Input_boarding_policy"
	_policy.add_item("Por orden de llegada")
	_policy.add_item("Proporcional entre grupos")
	_policy.item_selected.connect(func(_i: int) -> void: _refresh())
	demand_grid.add_child(_policy)
	_add_row(demand_grid, "demand_max_wait", "Espera máxima (min)", 5, 240, 1)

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


func open(rail: RailLine, config: OperationsConfig, demand: DemandConfig = null) -> void:
	_rail = rail
	_base_config = config
	_base_demand = demand
	_demand_box.visible = demand != null
	if demand:
		_inputs["demand_intensity"].set_value_no_signal(demand.intensity * 100.0)
		_inputs["demand_seed"].set_value_no_signal(demand.rng_seed)
		_policy.select(maxi(demand.policy_index(), 0))
		_inputs["demand_max_wait"].set_value_no_signal(demand.max_wait_s / 60.0)
	var v := config.to_values()
	for key in ["service_start", "service_end"]:
		var hm: PackedStringArray = (v[key] as String).split(":")
		_inputs[key][0].set_value_no_signal(hm[0].to_int())
		_inputs[key][1].set_value_no_signal(hm[1].to_int())
	_inputs["headway_s"].set_value_no_signal(v["headway_s"] / 60.0)
	_inputs["terminal_layover_s"].set_value_no_signal(v["terminal_layover_s"] / 60.0)
	for key in ["max_speed_kmh", "operating_speed_kmh", "dwell_time_s", "lateral_acceleration_mps2", "max_block_length_m"]:
		_inputs[key].set_value_no_signal(v[key])
	_running_side.select(OperationsConfig.RUNNING_SIDES.find(v[OperationsConfig.RUNNING_SIDE_KEY]))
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
	v[OperationsConfig.RUNNING_SIDE_KEY] = OperationsConfig.RUNNING_SIDES[maxi(_running_side.selected, 0)]
	v["lateral_acceleration_mps2"] = snappedf(_inputs["lateral_acceleration_mps2"].value, 0.01)
	v["max_block_length_m"] = int(_inputs["max_block_length_m"].value)
	return v


## Valores de demanda del formulario en el formato de DemandConfig ({} sin pasajeros).
func current_demand_values() -> Dictionary:
	if _base_demand == null:
		return {}
	var v := _base_demand.to_values()
	v["intensity"] = snappedf(_inputs["demand_intensity"].value / 100.0, 0.01)
	v["seed"] = int(_inputs["demand_seed"].value)
	v["boarding_policy"] = DemandConfig.BOARDING_POLICIES[maxi(_policy.selected, 0)]
	v["max_wait_s"] = int(round(_inputs["demand_max_wait"].value * 60.0))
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
	if _base_demand:
		errors.append_array(DemandConfig.validate_values(current_demand_values()))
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
	var rail := _rail.configured(cfg)
	var t_fwd := RailSimulation.measure_one_way_time_s(rail.running(LineTrack.FORWARD), cfg)
	var t_bwd := RailSimulation.measure_one_way_time_s(rail.running(LineTrack.BACKWARD), cfg)
	var required := RailSimulation.required_units_for(t_fwd, t_bwd, cfg)
	var deps := ServiceSchedule.departure_times(cfg.service_start_ms, cfg.service_end_ms, cfg.headway_ms()).size()
	var names := rail.station_names
	summary_label.text = "Viaje hacia %s: %s min · hacia %s: %s min · velocidad comercial %.1f km/h · %d salidas por sentido · trenes necesarios: %d%s" % [
		names[-1], SimTime.format_duration(t_fwd), names[0], SimTime.format_duration(t_bwd),
		RailSimulation.commercial_speed_for(rail, t_fwd, t_bwd), deps, required,
		"" if cfg.fleet_size >= required else "  ⚠ la flota (%d trenes) no alcanza" % cfg.fleet_size]


func _on_apply() -> void:
	var values := current_values()
	if not OperationsConfig.validate_values(values).is_empty():
		return
	if _base_demand:
		var demand := current_demand_values()
		if not DemandConfig.validate_values(demand).is_empty():
			return
		demand_apply_requested.emit(demand)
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
