class_name MeterBar
extends Control
## Barra de medida: relleno proporcional a `value / scale_max`, con una
## marca opcional (p. ej. la capacidad nominal dentro de la máxima) y una
## pista de fondo. El color lo decide quien la usa (nivel de servicio).

var value := 0.0
var scale_max := 1.0
var marker := -1.0  ## posición de la marca en unidades de `value` (−1: sin marca)
var fill_color := PassengerInfo.LEVEL_COLORS[0]


func _init() -> void:
	custom_minimum_size = Vector2(120, 12)
	mouse_filter = Control.MOUSE_FILTER_PASS


func set_meter(p_value: float, p_scale_max: float, p_color: Color, p_marker: float = -1.0) -> void:
	if is_equal_approx(p_value, value) and is_equal_approx(p_scale_max, scale_max) and p_color == fill_color and is_equal_approx(p_marker, marker):
		return
	value = p_value
	scale_max = maxf(p_scale_max, 1e-9)
	fill_color = p_color
	marker = p_marker
	queue_redraw()


func _draw() -> void:
	var track := UiTheme.box(UiTheme.SURFACE, 3, UiTheme.PANEL_BORDER)
	draw_style_box(track, Rect2(Vector2.ZERO, size))
	var f := clampf(value / scale_max, 0.0, 1.0)
	if f > 0.0:
		var fill := UiTheme.box(fill_color, 3)
		draw_style_box(fill, Rect2(Vector2.ZERO, Vector2(maxf(size.x * f, 4.0), size.y)))
	if marker >= 0.0:
		var x := size.x * clampf(marker / scale_max, 0.0, 1.0)
		draw_line(Vector2(x, -2), Vector2(x, size.y + 2), UiTheme.TEXT, 2.0)
