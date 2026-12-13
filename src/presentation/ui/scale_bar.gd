class_name ScaleBar
extends Control
## Barra de escala gráfica con longitudes "redondas" (1, 2, 5 × 10ⁿ m).

const MAX_WIDTH_PX := 120.0

var _meters_per_pixel := 1.0
var _length_m := 0.0
var _font: Font


func _init() -> void:
	name = "ScaleBar"
	custom_minimum_size = Vector2(MAX_WIDTH_PX + 60, 22)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_meters_per_pixel(value: float) -> void:
	_meters_per_pixel = value
	_length_m = nice_length(value * MAX_WIDTH_PX)
	queue_redraw()


func label_text() -> String:
	return "%d km" % int(_length_m / 1000.0) if _length_m >= 1000.0 else "%d m" % int(_length_m)


## Mayor longitud "redonda" que no supera `max_m`.
static func nice_length(max_m: float) -> float:
	if max_m <= 0.0:
		return 0.0
	var magnitude := pow(10.0, floorf(log(max_m) / log(10.0)))
	for step in [5.0, 2.0, 1.0]:
		if step * magnitude <= max_m:
			return step * magnitude
	return magnitude


func _draw() -> void:
	if _font == null:
		_font = get_theme_default_font()
	var w := _length_m / _meters_per_pixel
	var y := size.y - 5.0
	var c := UiTheme.TEXT_MUTED
	draw_line(Vector2(0, y), Vector2(w, y), c, 2.0)
	draw_line(Vector2(0, y - 6), Vector2(0, y), c, 2.0)
	draw_line(Vector2(w, y - 6), Vector2(w, y), c, 2.0)
	draw_string(_font, Vector2(w + 8, y + 1), label_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, c)
