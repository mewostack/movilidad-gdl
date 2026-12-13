class_name StationInfoPanel
extends PanelContainer
## Panel lateral de información.
##  - Sin selección: resumen de la línea y lista de estaciones (diagrama).
##  - Con selección: ficha de la estación (línea, orden, tipo, posición,
##    estaciones anterior y siguiente) con acciones de navegación.

signal station_requested(station_id: String)
signal center_requested(station_id: String)
signal overview_requested
signal center_train_requested(train_id: String)
signal hold_train_requested(train_id: String)

const WIDTH := 340.0

var _network: TransportNetwork
var _content: VBoxContainer
var _rows: Dictionary = {}  # station_id -> StationListRow
var _current_station_id := ""

## Referencias a la ficha (expuestas para pruebas de integración).
var detail_view: VBoxContainer
var overview_view: VBoxContainer
var station_name_label: Label
var line_label: Label
var order_label: Label
var fields: Dictionary = {}  # clave -> Label con el valor
var previous_button: Button
var next_button: Button
var train_view: TrainInfoView


func _init() -> void:
	name = "StationInfoPanel"
	custom_minimum_size.x = WIDTH
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 10)
	margin.add_child(_content)


func setup(network: TransportNetwork) -> void:
	_network = network
	_build_overview()
	_build_detail()
	train_view = TrainInfoView.new()
	train_view.back_requested.connect(func() -> void: overview_requested.emit())
	train_view.follow_requested.connect(func(id: String) -> void: center_train_requested.emit(id))
	train_view.hold_requested.connect(func(id: String) -> void: hold_train_requested.emit(id))
	_content.add_child(train_view)
	show_overview()


func current_station_id() -> String:
	return _current_station_id


func show_overview() -> void:
	_current_station_id = ""
	overview_view.visible = true
	detail_view.visible = false
	train_view.visible = false
	_update_row_selection()


func show_station(station: Station) -> void:
	var line := _network.line_of(station)
	_current_station_id = station.id
	var prev := _network.get_previous_station(station)
	var next := _network.get_next_station(station)

	station_name_label.text = station.name
	line_label.text = "%s · %s" % [line.name, line.system_name]
	(detail_view.get_node("LineChip/Swatch") as ColorRect).color = line.color
	order_label.text = "Estación %d de %d%s" % [station.order, line.station_count(), "  ·  Terminal" if station.is_terminal() else ""]
	fields["line"].text = line.name
	fields["system"].text = line.system_name
	fields["mode"].text = TransportVocabulary.mode_label(line.mode)
	fields["type"].text = station.type_label()
	fields["lat"].text = _format_coordinate(station.lat, "N", "S")
	fields["lon"].text = _format_coordinate(station.lon, "E", "O")
	fields["source"].text = "OSM %s · tipo: %s" % [station.source.get("osm_station", "—"), _type_source_label(station.source.get("type_source", ""))]

	_set_neighbour_button(previous_button, prev, "— (terminal)")
	_set_neighbour_button(next_button, next, "— (terminal)")
	overview_view.visible = false
	detail_view.visible = true
	train_view.visible = false
	_update_row_selection()


## Muestra (o actualiza) la ficha de un tren. `info` = TrainInfoView.describe().
func show_train(info: Dictionary) -> void:
	_current_station_id = ""
	train_view.show_train(info)
	overview_view.visible = false
	detail_view.visible = false
	train_view.visible = true
	_update_row_selection()


func is_showing_train() -> bool:
	return train_view.visible


# -------------------------------------------------------------------------

func _build_overview() -> void:
	overview_view = VBoxContainer.new()
	overview_view.name = "Overview"
	overview_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	overview_view.add_theme_constant_override("separation", 8)
	_content.add_child(overview_view)

	for line in _network.get_lines():
		overview_view.add_child(_line_chip(line))
		var title := UiTheme.label("%s ↔ %s" % [line.first_station().name, line.last_station().name], UiTheme.HEADING)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		overview_view.add_child(title)
		overview_view.add_child(UiTheme.label("%d estaciones · %.1f km" % [line.station_count(), line.route_length_m / 1000.0], UiTheme.MUTED))
	var hint := UiTheme.label("Selecciona una estación en el mapa o en la lista para ver su información.", UiTheme.CAPTION)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	overview_view.add_child(hint)
	overview_view.add_child(HSeparator.new())
	overview_view.add_child(UiTheme.label("ESTACIONES", UiTheme.SECTION))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	overview_view.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 0)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for line in _network.get_lines():
		for st in line.stations:
			var row := StationListRow.new(st, line.color)
			row.pressed.connect(func() -> void: station_requested.emit(row.station_id))
			list.add_child(row)
			_rows[st.id] = row


func _build_detail() -> void:
	detail_view = VBoxContainer.new()
	detail_view.name = "Detail"
	detail_view.add_theme_constant_override("separation", 8)
	_content.add_child(detail_view)

	var back := Button.new()
	back.text = "‹  Volver a la línea"
	back.theme_type_variation = "FlatRowButton"
	back.alignment = HORIZONTAL_ALIGNMENT_LEFT
	back.pressed.connect(func() -> void: overview_requested.emit())
	detail_view.add_child(back)

	var chip := HBoxContainer.new()
	chip.name = "LineChip"
	var swatch := ColorRect.new()
	swatch.name = "Swatch"
	swatch.custom_minimum_size = Vector2(14, 14)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_child(swatch)
	line_label = UiTheme.label("", UiTheme.MUTED)
	chip.add_child(line_label)
	detail_view.add_child(chip)

	station_name_label = UiTheme.label("", UiTheme.TITLE)
	station_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_view.add_child(station_name_label)
	order_label = UiTheme.label("", UiTheme.MUTED)
	detail_view.add_child(order_label)
	detail_view.add_child(HSeparator.new())

	detail_view.add_child(UiTheme.label("DATOS DE LA ESTACIÓN", UiTheme.SECTION))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 6)
	detail_view.add_child(grid)
	for entry in [["line", "Línea"], ["system", "Sistema"], ["mode", "Modo"], ["type", "Tipo"], ["lat", "Latitud"], ["lon", "Longitud"]]:
		grid.add_child(UiTheme.label(entry[1], UiTheme.MUTED))
		var value := UiTheme.label("")
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		value.name = "Field_" + entry[0]
		grid.add_child(value)
		fields[entry[0]] = value

	detail_view.add_child(HSeparator.new())
	detail_view.add_child(UiTheme.label("RECORRIDO", UiTheme.SECTION))
	previous_button = _neighbour_button("PreviousButton")
	next_button = _neighbour_button("NextButton")
	detail_view.add_child(_labeled(UiTheme.label("▲ Anterior", UiTheme.MUTED), previous_button))
	detail_view.add_child(_labeled(UiTheme.label("▼ Siguiente", UiTheme.MUTED), next_button))

	detail_view.add_child(HSeparator.new())
	var center := Button.new()
	center.name = "CenterButton"
	center.text = "Centrar en el mapa"
	center.pressed.connect(func() -> void: center_requested.emit(_current_station_id))
	detail_view.add_child(center)

	var source := UiTheme.label("", UiTheme.CAPTION)
	source.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_view.add_child(source)
	fields["source"] = source


func _line_chip(line: TransitLine) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", UiTheme.box(line.color, 4, Color.TRANSPARENT, 8, 2))
	var id_label := UiTheme.label(line.id, UiTheme.HEADING)
	id_label.add_theme_color_override("font_color", Color("#0b1016"))
	id_label.add_theme_font_size_override("font_size", 14)
	badge.add_child(id_label)
	row.add_child(badge)
	row.add_child(UiTheme.label("%s · %s" % [line.name, line.system_name], UiTheme.MUTED))
	return row


func _neighbour_button(node_name: String) -> Button:
	var b := Button.new()
	b.name = node_name
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	b.pressed.connect(func() -> void:
		var target: String = b.get_meta("station_id", "")
		if not target.is_empty():
			station_requested.emit(target))
	return b


func _labeled(caption: Label, control: Control) -> Control:
	var row := HBoxContainer.new()
	caption.custom_minimum_size.x = 90
	row.add_child(caption)
	row.add_child(control)
	return row


func _set_neighbour_button(button: Button, station: Station, empty_text: String) -> void:
	button.text = station.name if station else empty_text
	button.tooltip_text = station.name if station else ""
	button.disabled = station == null
	button.set_meta("station_id", station.id if station else "")


func _update_row_selection() -> void:
	for id: String in _rows:
		(_rows[id] as StationListRow).set_selected(id == _current_station_id)


static func _format_coordinate(value: float, positive: String, negative: String) -> String:
	return "%.6f° %s" % [absf(value), positive if value >= 0.0 else negative]


static func _type_source_label(source_id: String) -> String:
	match source_id:
		"osm_location_tag":
			return "etiqueta OSM"
		"osm_track_level":
			return "nivel de la vía en OSM"
		_:
			return "sin información"
