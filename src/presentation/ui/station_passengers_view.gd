class_name StationPassengersView
extends VBoxContainer
## Sección «Pasajeros» de la ficha de estación: personas esperando (total y
## por sentido), saturación, destinos, tiempos de espera y atendidos hoy.

var waiting_label: Label
var saturation_chip: StatusChip
var direction_list: BarList
var destination_list: BarList
var fields: Dictionary = {}  # clave -> Label (expuesto para pruebas)


func _init() -> void:
	name = "StationPassengers"
	add_theme_constant_override("separation", 6)
	add_child(UiTheme.label("PASAJEROS", UiTheme.SECTION))

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	waiting_label = UiTheme.label("0", UiTheme.TITLE)
	waiting_label.name = "WaitingLabel"
	head.add_child(waiting_label)
	var caption := UiTheme.label("esperando en la estación", UiTheme.MUTED)
	caption.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(caption)
	add_child(head)
	saturation_chip = StatusChip.new()
	saturation_chip.name = "SaturationChip"
	saturation_chip.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(saturation_chip)

	add_child(UiTheme.label("Por sentido", UiTheme.MUTED))
	direction_list = BarList.new(PassengerInfo.SERIES_COLORS[0], 150.0)
	direction_list.name = "DirectionList"
	direction_list.empty_text = "Nadie esperando"
	add_child(direction_list)
	add_child(UiTheme.label("Por destino", UiTheme.MUTED))
	destination_list = BarList.new(PassengerInfo.SERIES_COLORS[0], 150.0)
	destination_list.name = "DestinationList"
	destination_list.empty_text = "Nadie esperando"
	add_child(destination_list)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 4)
	add_child(grid)
	for entry in [
		["average_wait", "Espera media"], ["max_wait", "Espera máxima"], ["arrived", "Llegaron hoy"],
		["served", "Atendidos hoy"], ["alighted", "Bajaron aquí"], ["denied", "Sin lugar al abordar"],
		["unserved", "Desistieron"], ["peak", "Máximo esperando"],
	]:
		var k := UiTheme.label(entry[1], UiTheme.MUTED)
		k.custom_minimum_size.x = 150
		grid.add_child(k)
		var v := UiTheme.label("—")
		v.name = "Field_" + entry[0]
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(v)
		fields[entry[0]] = v


## `info` = PassengerInfo.station().
func show_info(info: Dictionary) -> void:
	var f: Dictionary = info["fields"]
	if waiting_label.text != f["waiting"]:
		waiting_label.text = f["waiting"]
	saturation_chip.set_status("Saturación %s" % f["saturation"].to_lower(), info["level_color"])
	saturation_chip.tooltip_text = f["saturation_detail"]
	direction_list.set_rows(info["by_direction"])
	destination_list.set_rows(info["destinations"])
	for key: String in fields:
		if fields[key].text != f[key]:
			fields[key].text = f[key]
