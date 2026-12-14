class_name BarList
extends Control
## Lista de barras horizontales: etiqueta, barra proporcional y valor.
## Para clasificaciones (estaciones con más demanda) y repartos (destinos).

const ROW_HEIGHT := 22.0
const FONT_SIZE := 12
const VALUE_WIDTH := 54.0

## Cada fila: {"label": String, "value": int}.
var rows: Array[Dictionary] = []
var color := PassengerInfo.SERIES_COLORS[0]
var label_width := 150.0
var empty_text := "Sin datos"
var _font: Font
var _hovered := -1


func _init(p_color: Color = PassengerInfo.SERIES_COLORS[0], p_label_width: float = 150.0) -> void:
	color = p_color
	label_width = p_label_width
	_font = ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = " "
	custom_minimum_size = Vector2(240, ROW_HEIGHT)


func set_rows(p_rows: Array[Dictionary]) -> void:
	rows = p_rows
	custom_minimum_size.y = maxf(rows.size(), 1) * ROW_HEIGHT
	queue_redraw()


func row_at(p: Vector2) -> int:
	var i := int(p.y / ROW_HEIGHT)
	return i if p.y >= 0.0 and i < rows.size() else -1


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var i := row_at(event.position)
		if i != _hovered:
			_hovered = i
			queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _hovered != -1:
		_hovered = -1
		queue_redraw()


func _get_tooltip(at_position: Vector2) -> String:
	var i := row_at(at_position)
	if i < 0:
		return ""
	return "%s: %s" % [rows[i]["label"], PassengerInfo.format_count(rows[i]["value"])]


func _draw() -> void:
	if rows.is_empty():
		draw_string(_font, Vector2(0, ROW_HEIGHT * 0.7), empty_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, UiTheme.TEXT_FAINT)
		return
	var top := 1
	for r in rows:
		top = maxi(top, int(r["value"]))
	var bar_x := label_width + 8.0
	var bar_w := maxf(size.x - bar_x - VALUE_WIDTH - 6.0, 10.0)
	for i in rows.size():
		var y := i * ROW_HEIGHT
		if i == _hovered:
			draw_rect(Rect2(0, y, size.x, ROW_HEIGHT), UiTheme.SURFACE_HOVER)
		draw_string(_font, Vector2(0, y + ROW_HEIGHT * 0.68), fit_text(_font, rows[i]["label"], label_width, FONT_SIZE), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, UiTheme.TEXT)
		var w := bar_w * float(rows[i]["value"]) / top
		if w > 0.0:
			var sb := StyleBoxFlat.new()
			sb.bg_color = color
			sb.corner_radius_top_right = 2
			sb.corner_radius_bottom_right = 2
			draw_style_box(sb, Rect2(bar_x, y + 6.0, maxf(w, 2.0), ROW_HEIGHT - 12.0))
		draw_string(_font, Vector2(size.x - VALUE_WIDTH, y + ROW_HEIGHT * 0.68), PassengerInfo.format_count(rows[i]["value"]),
			HORIZONTAL_ALIGNMENT_RIGHT, VALUE_WIDTH, FONT_SIZE, UiTheme.TEXT_MUTED)


## Recorta `text` con «…» para que quepa en `width` píxeles.
static func fit_text(font: Font, text: String, width: float, font_size: int) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width:
		return text
	var t := text
	while t.length() > 1 and font.get_string_size(t + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
		t = t.substr(0, t.length() - 1)
	return t.strip_edges() + "…"
