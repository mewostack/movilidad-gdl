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
var _waiting := -1
var _level_color := Color.WHITE
var _station_name := ""
var _type_label := ""


func _init(station: Station, line_color: Color) -> void:
	station_id = station.id
	_color = line_color
	_is_first = station.previous_station_id.is_empty()
	_is_last = station.next_station_id.is_empty()
	theme_type_variation = "FlatRowButton"
	custom_minimum_size.y = ROW_HEIGHT
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	clip_text = true
	text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text = "%s" % station.name
	_station_name = station.name
	_type_label = station.type_label()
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


## Personas esperando (−1: sin información de pasajeros) y nivel de saturación.
func set_waiting(waiting: int, level_color: Color, level_name: String) -> void:
	if waiting == _waiting and level_color == _level_color:
		return
	_waiting = waiting
	_level_color = level_color
	if waiting >= 0:
		tooltip_text = "%s · %s\n%s esperando · saturación %s" % [_station_name, _type_label, PassengerInfo.format_count(waiting), level_name.to_lower()]
	else:
		tooltip_text = "%s · %s" % [_station_name, _type_label]
	queue_redraw()


func _draw() -> void:
	var cy := size.y * 0.5
	var top := 0.0 if not _is_first else cy
	var bottom := size.y if not _is_last else cy
	draw_line(Vector2(DIAGRAM_X, top), Vector2(DIAGRAM_X, bottom), _color, 4.0, true)
	MapStyle.draw_station_marker(self, Vector2(DIAGRAM_X, cy), _color, _is_first or _is_last, false, _selected, 0.75)
	if _waiting >= 0:
		var font := get_theme_default_font()
		var text := PassengerInfo.format_count(_waiting)
		var w := 64.0
		draw_string(font, Vector2(size.x - w - 8.0, cy + 4.0), text, HORIZONTAL_ALIGNMENT_RIGHT, w - 14.0, 12, UiTheme.TEXT_MUTED)
		draw_circle(Vector2(size.x - 12.0, cy), 4.0, _level_color)


func _padded(state: String) -> StyleBox:
	var base: StyleBox = get_theme_stylebox(state, "FlatRowButton").duplicate() if has_theme_stylebox(state, "FlatRowButton") else StyleBoxEmpty.new()
	base.content_margin_left = DIAGRAM_X + 18.0
	base.content_margin_right = 72.0  # espacio para las personas esperando
	return base
