class_name StationListRow
extends Button
## Fila del diagrama lineal de estaciones (lista del panel lateral).
## Dibuja el tramo vertical de la línea y el marcador de la estación.

const ROW_HEIGHT := 30.0
const DIAGRAM_X := 18.0

var station_id: String
var _color: Color
var _is_first: bool
var _is_last: bool
var _selected := false


func _init(station: Station, line_color: Color) -> void:
	station_id = station.id
	_color = line_color
	_is_first = station.previous_station_id.is_empty()
	_is_last = station.next_station_id.is_empty()
	theme_type_variation = "FlatRowButton"
	custom_minimum_size.y = ROW_HEIGHT
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	text = "%s" % station.name
	tooltip_text = "%s · %s" % [station.name, station.type_label()]
	add_theme_constant_override("h_separation", 0)
	add_theme_stylebox_override("normal", _padded("normal"))
	add_theme_stylebox_override("hover", _padded("hover"))
	add_theme_stylebox_override("pressed", _padded("pressed"))
	name = "Row_" + station.id


func set_selected(value: bool) -> void:
	_selected = value
	add_theme_color_override("font_color", _color.lightened(0.35) if value else UiTheme.TEXT)
	queue_redraw()


func _draw() -> void:
	var cy := size.y * 0.5
	var top := 0.0 if not _is_first else cy
	var bottom := size.y if not _is_last else cy
	draw_line(Vector2(DIAGRAM_X, top), Vector2(DIAGRAM_X, bottom), _color, 4.0, true)
	MapStyle.draw_station_marker(self, Vector2(DIAGRAM_X, cy), _color, _is_first or _is_last, false, _selected, 0.75)


func _padded(state: String) -> StyleBox:
	var base: StyleBox = get_theme_stylebox(state, "FlatRowButton").duplicate() if has_theme_stylebox(state, "FlatRowButton") else StyleBoxEmpty.new()
	base.content_margin_left = DIAGRAM_X + 18.0
	return base
