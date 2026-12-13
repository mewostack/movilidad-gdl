class_name TrainInfoView
extends VBoxContainer
## Ficha de un tren seleccionado. Se refresca periódicamente con
## `show_train()` mientras la simulación avanza.

signal back_requested
signal follow_requested(train_id: String)

var title_label: Label
var subtitle_label: Label
var fields: Dictionary = {}  # clave -> Label (expuesto para pruebas)
var _train_id := ""
var _swatch: ColorRect


func _init() -> void:
	name = "TrainDetail"
	add_theme_constant_override("separation", 8)

	var back := Button.new()
	back.text = "‹  Volver a la línea"
	back.theme_type_variation = "FlatRowButton"
	back.alignment = HORIZONTAL_ALIGNMENT_LEFT
	back.pressed.connect(func() -> void: back_requested.emit())
	add_child(back)

	var chip := HBoxContainer.new()
	_swatch = ColorRect.new()
	_swatch.custom_minimum_size = Vector2(22, 10)
	_swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_child(_swatch)
	subtitle_label = UiTheme.label("", UiTheme.MUTED)
	chip.add_child(subtitle_label)
	add_child(chip)

	title_label = UiTheme.label("", UiTheme.TITLE)
	add_child(title_label)
	add_child(HSeparator.new())
	add_child(UiTheme.label("ESTADO DEL TREN", UiTheme.SECTION))

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 6)
	add_child(grid)
	for entry in [
		["direction", "Sentido"], ["state", "Estado"], ["previous", "Estación anterior"],
		["next", "Próxima estación"], ["speed", "Velocidad"], ["eta", "Llegada estimada"],
		["trip", "Viaje"], ["route", "Origen → destino"], ["max_speed", "Vel. máxima"], ["dwell", "Permanencia"],
	]:
		var k := UiTheme.label(entry[1], UiTheme.MUTED)
		k.custom_minimum_size.x = 120
		grid.add_child(k)
		var v := UiTheme.label("—")
		v.name = "Field_" + entry[0]
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		grid.add_child(v)
		fields[entry[0]] = v

	add_child(HSeparator.new())
	var follow := Button.new()
	follow.name = "CenterTrainButton"
	follow.text = "Centrar en el tren"
	follow.pressed.connect(func() -> void: follow_requested.emit(_train_id))
	add_child(follow)
	var note := UiTheme.label("Velocidades y tiempos calculados con parámetros estimados de simulación.", UiTheme.CAPTION)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(note)


func train_id() -> String:
	return _train_id


func show_train(info: Dictionary) -> void:
	_train_id = info["id"]
	title_label.text = info["title"]
	subtitle_label.text = info["subtitle"]
	_swatch.color = info["color"]
	for key: String in fields:
		var text: String = info["fields"].get(key, "—")
		if fields[key].text != text:
			fields[key].text = text


## Construye la información visible de un tren (textos ya formateados).
## Función pura: no modifica la simulación.
static func describe(sim: RailSimulation, unit: TrainUnit, line: TransitLine) -> Dictionary:
	var track := sim.track
	var names := track.station_names
	var terminal_name := names[track.destination_index(unit.direction)]
	var neighbours := sim.neighbour_stations(unit)
	var f := {}
	f["direction"] = "Hacia %s" % terminal_name
	f["state"] = unit.state_label()
	if unit.state == TrainUnit.State.DWELLING:
		f["state"] = "Detenido en %s" % names[unit.station_index]
	elif unit.state == TrainUnit.State.LAYOVER:
		f["state"] = "Regulación en %s (%s restantes)" % [names[unit.station_index], SimTime.format_duration(unit.layover_remaining_s)]
	elif unit.state == TrainUnit.State.AVAILABLE:
		f["state"] = "Disponible en %s" % names[unit.station_index]
	f["previous"] = names[neighbours.x] if neighbours.x >= 0 and neighbours.x < names.size() else "—"
	f["next"] = names[neighbours.y] if neighbours.y >= 0 and neighbours.y < names.size() else "—"
	f["speed"] = "%.0f km/h" % (unit.speed_mps * 3.6)
	var eta := sim.eta_to_next_station_s(unit)
	f["eta"] = "%s min" % SimTime.format_duration(eta) if eta >= 0.0 else "—"
	f["trip"] = unit.trip_id if not unit.trip_id.is_empty() else "Sin viaje asignado"
	# Origen y destino solo durante un viaje: en regulación o disponible el
	# tren ya cambió de sentido y aún no tiene viaje asignado.
	if unit.is_in_trip() and not unit.origin_station_id.is_empty():
		f["route"] = "%s → %s" % [names[track.station_ids.find(unit.origin_station_id)], names[track.station_ids.find(unit.destination_station_id)]]
	f["max_speed"] = "%.0f km/h" % (unit.max_speed_mps * 3.6)
	f["dwell"] = "%d s por estación" % int(unit.dwell_time_s)
	return {
		"id": unit.id,
		"title": "Tren %s" % unit.id,
		"subtitle": "%s · %s" % [line.name, line.system_name] if line else unit.line_id,
		"color": MapStyle.train_color(unit.direction),
		"fields": f,
	}
