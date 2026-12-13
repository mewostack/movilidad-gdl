class_name OperationsPanel
extends PanelContainer
## Panel de operación: estado de la flota y del servicio de una línea.

signal configure_requested

const WIDTH := 290.0

var values: Dictionary = {}  # clave -> Label (expuesto para pruebas)
var warning_label: Label
var service_label: Label
var _title: Label


func _init() -> void:
	name = "OperationsPanel"
	custom_minimum_size.x = WIDTH
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	margin.add_child(box)

	var header := HBoxContainer.new()
	_title = UiTheme.label("OPERACIÓN", UiTheme.SECTION)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	var configure := Button.new()
	configure.name = "ConfigureButton"
	configure.text = "Configurar servicio"
	configure.add_theme_font_size_override("font_size", 12)
	configure.focus_mode = Control.FOCUS_NONE
	configure.pressed.connect(func() -> void: configure_requested.emit())
	header.add_child(configure)
	box.add_child(header)

	service_label = UiTheme.label("", UiTheme.MUTED)
	service_label.add_theme_font_size_override("font_size", 12)
	box.add_child(service_label)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 3)
	box.add_child(grid)
	for entry in [
		["total", "Unidades totales"], ["composition", "Composición"], ["cars", "Vagones"],
		["running", "En circulación"], ["stopped", "Detenidas"], ["signals", "Detenidas en señal"],
		["available", "Disponibles"], ["headway", "Frecuencia configurada"], ["interval", "Intervalo promedio"],
		["departures", "Salidas realizadas"], ["required", "Unidades necesarias"],
		["blocks", "Cantones de bloqueo"], ["limits", "Límites de velocidad"],
	]:
		var k := UiTheme.label(entry[1], UiTheme.MUTED)
		k.add_theme_font_size_override("font_size", 12)
		grid.add_child(k)
		var v := UiTheme.label("—")
		v.name = "Value_" + entry[0]
		v.add_theme_font_size_override("font_size", 13)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(v)
		values[entry[0]] = v

	warning_label = UiTheme.label("", UiTheme.MUTED)
	warning_label.name = "WarningLabel"
	warning_label.add_theme_color_override("font_color", UiTheme.WARNING)
	warning_label.add_theme_font_size_override("font_size", 12)
	warning_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warning_label.custom_minimum_size.x = WIDTH - 24
	warning_label.visible = false
	box.add_child(warning_label)


func show_simulation(sim: RailSimulation, line_name: String) -> void:
	var cfg := sim.config
	var fleet := sim.fleet
	_title.text = "OPERACIÓN · %s" % line_name.to_upper()
	var running := fleet.count_in_state(TrainUnit.State.RUNNING)
	var dwelling := fleet.count_in_state(TrainUnit.State.DWELLING)
	var layover := fleet.count_in_state(TrainUnit.State.LAYOVER)
	var available := fleet.count_in_state(TrainUnit.State.AVAILABLE)
	service_label.text = "Servicio %s–%s · %s" % [SimTime.format_hm(cfg.service_start_ms), SimTime.format_hm(cfg.service_end_ms),
		"en operación" if sim.is_service_hours() else "fuera de horario"]
	_set_value("total", str(fleet.units.size()))
	_set_value("composition", composition_text(fleet.count_by_cars()))
	var cars := 0
	for u in fleet.units:
		cars += u.cars
	_set_value("cars", str(cars))
	_set_value("running", "%d en marcha" % running)
	_set_value("stopped", "%d  (%d estación · %d regulación)" % [dwelling + layover, dwelling, layover])
	_set_value("signals", str(fleet.count_held_at_signal()))
	var depot := fleet.count_in_depot()
	_set_value("available", "%d  (%d andén · %d cochera)" % [available, available - depot, depot])
	_set_value("headway", "cada %s min" % SimTime.format_duration(cfg.headway_s))
	var avg := sim.average_observed_interval_s()
	_set_value("interval", "%s min" % SimTime.format_duration(avg) if avg >= 0.0 else "—")
	_set_value("departures", "%d / %d" % [sim.departures_done, sim.scheduled_departures_count()])
	_set_value("required", "%d" % sim.required_units())
	var fwd := sim.rail.running(LineTrack.FORWARD)
	var bwd := sim.rail.running(LineTrack.BACKWARD)
	_set_value("blocks", "%d + %d (máx. %d m)" % [fwd.block_count(), bwd.block_count(), cfg.max_block_length_m])
	_set_value("limits", "%d + %d tramos" % [fwd.profile.count(), bwd.profile.count()])

	var warnings := PackedStringArray()
	if not sim.is_fleet_sufficient():
		warnings.append("Flota insuficiente: se necesitan %d trenes para un intervalo de %s min (hay %d)." % [sim.required_units(), SimTime.format_duration(cfg.headway_s), cfg.fleet_size])
	if sim.departures_missed > 0:
		warnings.append("Salidas no cubiertas por falta de unidades: %d." % sim.departures_missed)
	if sim.departures_delayed > 0:
		warnings.append("Salidas retenidas en terminal por cantón ocupado: %d." % sim.departures_delayed)
	warning_label.text = "⚠ " + " ".join(warnings) if not warnings.is_empty() else ""
	warning_label.visible = not warnings.is_empty()


## "10 × 2 vag. · 6 × 3 vag." a partir de {vagones: trenes}.
static func composition_text(by_cars: Dictionary) -> String:
	var keys := by_cars.keys()
	keys.sort()
	var parts := PackedStringArray()
	for cars: int in keys:
		parts.append("%d × %d vag." % [by_cars[cars], cars])
	return " · ".join(parts) if not parts.is_empty() else "—"


func _set_value(key: String, text: String) -> void:
	var l: Label = values[key]
	if l.text != text:
		l.text = text
