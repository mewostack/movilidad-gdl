class_name StackedBar
extends Control
## Barra horizontal dividida en partes de un total (p. ej. viajes
## completados frente a pendientes), con leyenda y valores debajo.

const BAR_HEIGHT := 16.0
const ROW_HEIGHT := 18.0
const FONT_SIZE := 12

## Cada parte: {"label": String, "value": int, "color": Color}.
var parts: Array[Dictionary] = []
var _font: Font


func _init() -> void:
	_font = ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = " "
	custom_minimum_size = Vector2(240, BAR_HEIGHT + 8.0)


func set_parts(p_parts: Array[Dictionary]) -> void:
	parts = p_parts
	custom_minimum_size.y = BAR_HEIGHT + 8.0 + ceil(parts.size() / 2.0) * ROW_HEIGHT
	queue_redraw()


func total() -> int:
	var t := 0
	for p in parts:
		t += int(p["value"])
	return t


func _get_tooltip(at_position: Vector2) -> String:
	var t := total()
	if t <= 0:
		return ""
	var lines := PackedStringArray()
	for p in parts:
		lines.append("%s: %s (%.1f %%)" % [p["label"], PassengerInfo.format_count(p["value"]), 100.0 * p["value"] / t])
	return "\n".join(lines)


func _draw() -> void:
	var t := total()
	var x := 0.0
	draw_style_box(UiTheme.box(UiTheme.SURFACE, 3), Rect2(0, 0, size.x, BAR_HEIGHT))
	if t > 0:
		var gap := 2.0
		var visible_parts := 0
		for p in parts:
			if int(p["value"]) > 0:
				visible_parts += 1
		var usable := size.x - gap * maxi(visible_parts - 1, 0)
		for p in parts:
			var v := int(p["value"])
			if v <= 0:
				continue
			var w := maxf(usable * v / t, 2.0)
			draw_style_box(UiTheme.box(p["color"], 2), Rect2(x, 0, w, BAR_HEIGHT))
			x += w + gap
	# Leyenda en dos columnas con valores y porcentaje.
	var col_w := size.x * 0.5
	for i in parts.size():
		var p := parts[i]
		var lx := (i % 2) * col_w
		var ly := BAR_HEIGHT + 8.0 + (i / 2) * ROW_HEIGHT
		draw_rect(Rect2(lx, ly + 3, 9, 9), p["color"])
		var pct := "" if t <= 0 else " · %.0f %%" % (100.0 * p["value"] / t)
		draw_string(_font, Vector2(lx + 14, ly + 12), "%s %s%s" % [p["label"], PassengerInfo.format_count(p["value"]), pct],
			HORIZONTAL_ALIGNMENT_LEFT, col_w - 16, FONT_SIZE, UiTheme.TEXT_MUTED)
