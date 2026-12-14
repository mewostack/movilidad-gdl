class_name TrainInfoView
extends VBoxContainer
## Ficha de un tren seleccionado. Se refresca periódicamente con
## `show_train()` mientras la simulación avanza.

signal back_requested
signal follow_requested(train_id: String)
signal hold_requested(train_id: String)

var title_label: Label
var subtitle_label: Label
var fields: Dictionary = {}  # clave -> Label (expuesto para pruebas)
var _train_id := ""
var _swatch: ColorRect
var hold_button: Button
## Sección de pasajeros (oculta si la simulación no tiene pasajeros).
var passengers_box: VBoxContainer
var occupancy_meter: MeterBar
var occupancy_chip: StatusChip
var passenger_fields: Dictionary = {}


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
		["direction", "Sentido"], ["composition", "Composición"], ["state", "Estado"], ["track", "Vía"],
		["previous", "Estación anterior"], ["next", "Próxima estación"], ["speed", "Velocidad"],
		["limit", "Límite de vía"], ["eta", "Llega en"],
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

	_build_passengers()

	add_child(HSeparator.new())
	var follow := Button.new()
	follow.name = "CenterTrainButton"
	follow.text = "Centrar en el tren"
	follow.pressed.connect(func() -> void: follow_requested.emit(_train_id))
	add_child(follow)
	hold_button = Button.new()
	hold_button.name = "HoldTrainButton"
	hold_button.text = "Retener 2 min (incidencia)"
	hold_button.tooltip_text = "Detiene el tren dos minutos; los trenes que lo siguen se detienen ante las señales."
	hold_button.pressed.connect(func() -> void: hold_requested.emit(_train_id))
	add_child(hold_button)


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
	hold_button.disabled = not info.get("can_hold", false)
	var p: Dictionary = info.get("passengers", {})
	passengers_box.visible = not p.is_empty()
	if not p.is_empty():
		occupancy_meter.set_meter(p["load"], p["maximum"], p["level_color"], p["nominal"])
		occupancy_meter.tooltip_text = "%s a bordo · nominal %s · máxima %s" % [p["fields"]["onboard"], PassengerInfo.format_count(p["nominal"]), PassengerInfo.format_count(p["maximum"])]
		occupancy_chip.set_status("Ocupación %s" % p["fields"]["occupancy"].to_lower(), p["level_color"])
		for key: String in passenger_fields:
			var text: String = p["fields"][key]
			if passenger_fields[key].text != text:
				passenger_fields[key].text = text


func _build_passengers() -> void:
	passengers_box = VBoxContainer.new()
	passengers_box.name = "TrainPassengers"
	passengers_box.add_theme_constant_override("separation", 6)
	passengers_box.visible = false
	add_child(passengers_box)
	passengers_box.add_child(HSeparator.new())
	passengers_box.add_child(UiTheme.label("PASAJEROS", UiTheme.SECTION))
	occupancy_chip = StatusChip.new()
	occupancy_chip.name = "OccupancyChip"
	passengers_box.add_child(occupancy_chip)
	occupancy_meter = MeterBar.new()
	occupancy_meter.name = "OccupancyMeter"
	occupancy_meter.mouse_filter = Control.MOUSE_FILTER_STOP
	passengers_box.add_child(occupancy_meter)
	var scale_note := UiTheme.label("La marca indica la capacidad nominal; la barra llena, la máxima.", UiTheme.CAPTION)
	scale_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	passengers_box.add_child(scale_note)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 6)
	passengers_box.add_child(grid)
	for entry in [["onboard", "A bordo"], ["capacity", "Capacidad"], ["available", "Lugares libres"],
			["last_stop", "Última parada"], ["day_total", "En el día"]]:
		var k := UiTheme.label(entry[1], UiTheme.MUTED)
		k.custom_minimum_size.x = 120
		grid.add_child(k)
		var v := UiTheme.label("—")
		v.name = "Passenger_" + entry[0]
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		grid.add_child(v)
		passenger_fields[entry[0]] = v


## Construye la información visible de un tren (textos ya formateados).
## Función pura: no modifica la simulación.
static func describe(sim: RailSimulation, unit: TrainUnit, line: TransitLine) -> Dictionary:
	var rail := sim.rail
	var names := rail.station_names
	var terminal_name := names[rail.destination_index(unit.direction)]
	var neighbours := sim.neighbour_stations(unit)
	var f := {}
	f["direction"] = "Hacia %s" % terminal_name
	f["composition"] = "%d %s · %.0f m" % [unit.cars, "vagón" if unit.cars == 1 else "vagones", sim.config.train_length_m(unit.cars)]
	f["state"] = state_text(unit, rail)
	var track := rail.tracks[unit.track_index]
	f["track"] = "%s (%s)" % [track.id, track.side]
	if unit.state == TrainUnit.State.LAYOVER or (unit.state == TrainUnit.State.AVAILABLE and unit.platform >= 0):
		f["track"] += " · andén"
	elif unit.is_in_depot():
		f["track"] = "Cochera"
	f["previous"] = names[neighbours.x] if neighbours.x >= 0 and neighbours.x < names.size() else "—"
	f["next"] = names[neighbours.y] if neighbours.y >= 0 and neighbours.y < names.size() else "—"
	f["speed"] = "%.0f km/h" % (unit.speed_mps * 3.6)
	if unit.is_in_trip():
		var cruise := sim.config.cruise_speed_mps()
		if unit.speed_limit_mps < cruise:
			var x := rail.running(unit.direction).x_of(unit.chainage_m)
			var rear := x - sim.config.train_length_m(unit.cars)
			f["limit"] = "%.0f km/h (%s)" % [unit.speed_limit_mps * 3.6, _limit_kind(rail.running(unit.direction).profile, rear, x)]
		else:
			f["limit"] = "%.0f km/h (operativa)" % (cruise * 3.6)
	var eta := sim.eta_to_next_station_s(unit)
	f["eta"] = "%s min" % SimTime.format_duration(eta) if eta >= 0.0 else "—"
	f["trip"] = unit.trip_id if not unit.trip_id.is_empty() else "Sin viaje asignado"
	# Origen y destino solo durante un viaje: en regulación o disponible el
	# tren ya cambió de sentido y aún no tiene viaje asignado.
	if unit.is_in_trip() and not unit.origin_station_id.is_empty():
		f["route"] = "%s → %s" % [names[rail.station_ids.find(unit.origin_station_id)], names[rail.station_ids.find(unit.destination_station_id)]]
	f["max_speed"] = "%.0f km/h" % (unit.max_speed_mps * 3.6)
	f["dwell"] = "%d s por estación" % int(unit.dwell_time_s)
	return {
		"id": unit.id,
		"title": "Tren %s" % unit.id,
		"subtitle": "%s · %s" % [line.name, line.system_name] if line else unit.line_id,
		"color": MapStyle.train_color(unit.direction),
		"fields": f,
		"can_hold": unit.is_in_trip(),
	}


static func state_text(unit: TrainUnit, rail: RailLine) -> String:
	var names := rail.station_names
	if unit.incident_remaining_s > 0.0 and unit.is_in_trip():
		return "Retenido por incidencia (%s restantes)" % SimTime.format_duration(unit.incident_remaining_s)
	if unit.held_at_signal:
		# Detenido en el andén de una estación (señal de salida en rojo).
		if absf(unit.chainage_m - rail.tracks[unit.track_index].station_chainage[unit.station_index]) < 0.5:
			return "Detenido en señal en %s" % names[unit.station_index]
		return "Detenido en señal"
	match unit.state:
		TrainUnit.State.DWELLING:
			return "Detenido en %s" % names[unit.station_index]
		TrainUnit.State.LAYOVER:
			return "Regulación en %s (%s restantes)" % [names[unit.station_index], SimTime.format_duration(unit.layover_remaining_s)]
		TrainUnit.State.AVAILABLE:
			return "Disponible en %s%s" % [names[unit.station_index], "" if unit.platform >= 0 else " (cochera)"]
	return unit.state_label()


## Origen de la restricción más baja que afecta al tren.
static func _limit_kind(profile: SpeedProfile, rear: float, front: float) -> String:
	var best := INF
	var kind := ""
	for i in profile.count():
		if profile.to_x[i] >= rear and profile.from_x[i] <= front and profile.limit_mps[i] < best:
			best = profile.limit_mps[i]
			kind = profile.kinds[i]
	return kind
