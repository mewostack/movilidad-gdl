class_name HourlyChart
extends Control
## Gráfica de 24 horas: barras agrupadas (una o varias series) o una línea.
## Un solo eje vertical, cuadrícula discreta, leyenda si hay dos o más
## series y una ayuda emergente con los valores de la hora bajo el puntero.

enum Kind { BARS, LINE }

const LEFT := 46.0
const BOTTOM := 18.0
const TOP := 22.0
const FONT_SIZE := 11

var kind := Kind.BARS
## Cada serie: {"name": String, "values": PackedFloat64Array (24, NAN = sin dato), "color": Color}.
var series: Array[Dictionary] = []
## Formato de los valores en el eje y en la ayuda («%s» recibe el número formateado).
var unit_format := "%s"
var decimals := 0
var _hovered := -1
var _font: Font


func _init(p_kind: Kind = Kind.BARS) -> void:
	kind = p_kind
	custom_minimum_size = Vector2(300, 170)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = ThemeDB.fallback_font
	tooltip_text = " "  # habilita la ayuda; el texto real lo da _get_tooltip


func set_series(p_series: Array[Dictionary]) -> void:
	series = p_series
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h := hour_at(event.position)
		if h != _hovered:
			_hovered = h
			queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _hovered != -1:
		_hovered = -1
		queue_redraw()


func _get_tooltip(at_position: Vector2) -> String:
	var h := hour_at(at_position)
	if h < 0:
		return ""
	var lines := PackedStringArray(["%02d:00–%02d:00" % [h, (h + 1) % 24]])
	for s in series:
		var v: float = s["values"][h]
		lines.append("%s: %s" % [s["name"], "sin dato" if is_nan(v) else unit_format % _fmt(v)])
	return "\n".join(lines)


func plot_rect() -> Rect2:
	return Rect2(LEFT, TOP, maxf(size.x - LEFT - 6.0, 10.0), maxf(size.y - TOP - BOTTOM, 10.0))


func hour_at(p: Vector2) -> int:
	var r := plot_rect()
	if not r.grow(2.0).has_point(p):
		return -1
	return clampi(int((p.x - r.position.x) / r.size.x * 24.0), 0, 23)


## Máximo «redondo» del eje (1, 2, 2.5 o 5 × 10^k).
static func nice_max(value: float) -> float:
	if value <= 0.0 or is_nan(value):
		return 1.0
	var mag := pow(10.0, floor(log(value) / log(10.0)))
	for m in [1.0, 2.0, 2.5, 5.0, 10.0]:
		if value <= m * mag * (1.0 + 1e-9):
			return m * mag
	return 10.0 * mag


## Divisiones de la cuadrícula para que cada marca sea un número redondo.
static func grid_divisions(axis_max: float) -> int:
	var mag := pow(10.0, floor(log(axis_max) / log(10.0) + 1e-9))
	var m := axis_max / mag
	if is_equal_approx(m, 2.0):
		return 4
	return 5


func _draw() -> void:
	var r := plot_rect()
	var top := 0.0
	for s in series:
		for v: float in s["values"]:
			if not is_nan(v):
				top = maxf(top, v)
	var axis_max := nice_max(top)
	var lines := grid_divisions(axis_max)
	# Cuadrícula y eje (recesivos).
	for i in lines + 1:
		var y := r.end.y - r.size.y * i / lines
		draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), UiTheme.PANEL_BORDER if i > 0 else UiTheme.TEXT_FAINT, 1.0)
		var label := _fmt(axis_max * i / lines)
		draw_string(_font, Vector2(0, y + 4), label, HORIZONTAL_ALIGNMENT_RIGHT, LEFT - 6.0, FONT_SIZE, UiTheme.TEXT_MUTED)
	var slot := r.size.x / 24.0
	for h in range(0, 24, 3):
		draw_string(_font, Vector2(r.position.x + h * slot, r.end.y + 14), "%02d" % h, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, UiTheme.TEXT_MUTED)
	# Banda de la hora señalada.
	if _hovered >= 0:
		draw_rect(Rect2(r.position.x + _hovered * slot, r.position.y, slot, r.size.y), Color(UiTheme.SURFACE_HOVER, 0.7))
	if kind == Kind.BARS:
		_draw_bars(r, slot, axis_max)
	else:
		_draw_lines(r, slot, axis_max)
	_draw_legend(r)


func _draw_bars(r: Rect2, slot: float, axis_max: float) -> void:
	var n := maxi(series.size(), 1)
	var gap := 2.0
	var group := slot - 4.0
	var bar_w := maxf((group - gap * (n - 1)) / n, 1.0)
	for h in 24:
		for i in series.size():
			var v: float = series[i]["values"][h]
			if is_nan(v) or v <= 0.0:
				continue
			var height := r.size.y * v / axis_max
			var x := r.position.x + h * slot + 2.0 + i * (bar_w + gap)
			var sb := StyleBoxFlat.new()
			sb.bg_color = series[i]["color"]
			var radius := int(minf(2.0, bar_w * 0.5))
			sb.corner_radius_top_left = radius
			sb.corner_radius_top_right = radius
			draw_style_box(sb, Rect2(x, r.end.y - height, bar_w, height))


func _draw_lines(r: Rect2, slot: float, axis_max: float) -> void:
	for s in series:
		var color: Color = s["color"]
		var run := PackedVector2Array()
		for h in 24:
			var v: float = s["values"][h]
			if is_nan(v):
				if run.size() >= 2:
					draw_polyline(run, color, 2.0, true)
				elif run.size() == 1:
					draw_circle(run[0], 2.0, color)
				run.clear()
				continue
			run.append(Vector2(r.position.x + (h + 0.5) * slot, r.end.y - r.size.y * v / axis_max))
		if run.size() >= 2:
			draw_polyline(run, color, 2.0, true)
		elif run.size() == 1:
			draw_circle(run[0], 2.0, color)
		if _hovered >= 0 and not is_nan(s["values"][_hovered]):
			var p := Vector2(r.position.x + (_hovered + 0.5) * slot, r.end.y - r.size.y * s["values"][_hovered] / axis_max)
			draw_circle(p, 6.0, UiTheme.PANEL_BG)
			draw_circle(p, 4.0, color)


func _draw_legend(r: Rect2) -> void:
	if series.size() < 2:
		return
	var x := r.end.x
	for i in range(series.size() - 1, -1, -1):
		var name: String = series[i]["name"]
		var w := _font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
		x -= w
		draw_string(_font, Vector2(x, 12), name, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, UiTheme.TEXT_MUTED)
		x -= 14.0
		draw_rect(Rect2(x, 3, 9, 9), series[i]["color"])
		x -= 14.0


func _fmt(v: float) -> String:
	if decimals == 0:
		return PassengerInfo.format_count(int(round(v)))
	return String.num(v, decimals)
