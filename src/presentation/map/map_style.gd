class_name MapStyle
extends RefCounted
## Estilo visual del mapa. Única fuente de colores, grosores y umbrales de
## zoom, compartida por las capas del mapa y la leyenda.
##
## Grosores en píxeles de pantalla; las capas los convierten a unidades del
## mundo dividiendo por el zoom de la cámara (px por metro).

const BACKGROUND := Color("#0b1016")

# --- Municipios ---------------------------------------------------------
const MUNICIPALITY_FILLS := {
	"guadalajara": Color("#1f2835"),
	"zapopan": Color("#1a2430"),
	"tlaquepaque": Color("#1f2431"),
	"tonala": Color("#1b2629"),
	"tlajomulco": Color("#1d252c"),
}
const MUNICIPALITY_FILL_DEFAULT := Color("#1b222c")
const MUNICIPALITY_BORDER := Color(0.62, 0.68, 0.78, 0.45)
const MUNICIPALITY_BORDER_PX := 1.4
const MUNICIPALITY_LABEL := Color(0.62, 0.68, 0.78, 0.55)
const MUNICIPALITY_LABEL_SIZE := 13

# --- Vialidad (de mayor a menor jerarquía) --------------------------------
const ROADS := {
	"motorway": {"color": Color("#64748b"), "px": 2.4, "min_zoom": 0.0},
	"trunk": {"color": Color("#5a6679"), "px": 2.0, "min_zoom": 0.0},
	"primary": {"color": Color("#465163"), "px": 1.5, "min_zoom": 0.0},
	"secondary": {"color": Color("#36404e"), "px": 1.1, "min_zoom": 0.03},
	"tertiary": {"color": Color("#2b333f"), "px": 0.9, "min_zoom": 0.07},
}

# --- Otras vías férreas (contexto, sin interacción) -----------------------
const CONTEXT_RAIL := Color("#7a6e60")
const CONTEXT_RAIL_PX := 1.3

# --- Líneas de transporte --------------------------------------------------
const LINE_PX := 5.0
const LINE_CASING := Color(0.0, 0.0, 0.0, 0.55)
const LINE_CASING_EXTRA_PX := 4.0
const UNDERGROUND_DASH_PX := 8.0
const UNDERGROUND_GAP_PX := 6.0
const UNDERGROUND_BASE_DARKEN := 0.6

# --- Estaciones -----------------------------------------------------------
const STATION_RADIUS_PX := 5.5
const TERMINAL_RADIUS_PX := 7.5
const STATION_RING_PX := 2.5
const STATION_FILL := Color.WHITE
const STATION_HOVER_GROW_PX := 1.5
const STATION_SELECTED_HALO_PX := 16.0
const STATION_HIT_RADIUS_PX := 12.0
const STATION_LABEL_MIN_ZOOM := 0.09
const STATION_LABEL_SIZE := 12
const STATION_LABEL_COLOR := Color("#e6edf3")
const LABEL_OUTLINE := Color("#0b1016")
const LABEL_OUTLINE_PX := 5


# --- Trenes ---------------------------------------------------------------
## Colores por sentido: distintos del color de la línea y de las estaciones.
const TRAIN_FORWARD := Color("#ffb703")    ## hacia la última estación (Periférico Sur)
const TRAIN_BACKWARD := Color("#4cc9f0")   ## hacia la primera estación (Auditorio)
const TRAIN_OUTLINE := Color("#0b1016")
## Longitud mínima en pantalla de un vagón para dibujar sus separaciones.
const TRAIN_CAR_MIN_PX := 6.0
const TRAIN_MIN_LENGTH_PX := 16.0
const TRAIN_WIDTH_PX := 7.0
## Desplazamiento lateral a la derecha del sentido de marcha (vía de cada sentido).
const TRAIN_SIDE_OFFSET_PX := 8.0
## Semiseparación típica entre los ejes de la doble vía (m).
const DOUBLE_TRACK_HALF_GAP_M := 2.0
## A partir de este zoom se dibujan las dos vías reales y los trenes van
## exactamente sobre ellas.
const TRACK_DETAIL_MIN_ZOOM := 1.0
const TRACK_DETAIL_COLOR := Color(1.0, 1.0, 1.0, 0.6)
const TRACK_DETAIL_PX := 1.2
const TRAIN_HIT_RADIUS_PX := 12.0

# --- Pasajeros -----------------------------------------------------------
## Halo de personas esperando: radio (px) = base + escala·√(esperando/referencia).
const WAITING_HALO_BASE_PX := 9.0
const WAITING_HALO_SCALE_PX := 4.0
const WAITING_HALO_REFERENCE := 50.0
const WAITING_HALO_MAX_PX := 34.0
const WAITING_HALO_FILL_ALPHA := 0.22
const WAITING_HALO_RING_PX := 1.5
## Medidor de ocupación sobre cada tren (px).
const OCCUPANCY_METER_SIZE := Vector2(18.0, 5.0)
const OCCUPANCY_METER_OFFSET_PX := 11.0


static func train_color(direction: int) -> Color:
	return TRAIN_FORWARD if direction > 0 else TRAIN_BACKWARD


## Dibuja un tren como cápsula con morro en el sentido de marcha.
## `heading`: vector unitario de avance; `length`/`width` en unidades del mundo.
static func draw_train(ci: CanvasItem, center: Vector2, heading: Vector2, length: float, width: float,
		color: Color, highlighted: bool, selected: bool, px: float, cars: int = 1) -> void:
	var h := heading.normalized()
	var n := Vector2(-h.y, h.x)
	var half_l := length * 0.5
	var half_w := width * 0.5
	var nose := minf(width * 0.9, length * 0.3)
	var pts := PackedVector2Array([
		center - h * half_l - n * half_w,
		center + h * (half_l - nose) - n * half_w,
		center + h * half_l,
		center + h * (half_l - nose) + n * half_w,
		center - h * half_l + n * half_w,
	])
	if selected:
		ci.draw_circle(center, (length * 0.5 + 6.0 * px), Color(1, 1, 1, 0.22), true, -1.0, true)
	var outline := pts.duplicate()
	outline.append(pts[0])
	ci.draw_colored_polygon(pts, color.lightened(0.25) if highlighted else color)
	ci.draw_polyline(outline, Color.WHITE if selected else TRAIN_OUTLINE, (2.0 if selected else 1.5) * px, true)
	# Separación entre vagones (sólo si cada vagón mide al menos unos píxeles).
	if cars > 1 and length / cars >= TRAIN_CAR_MIN_PX * px:
		for k in range(1, cars):
			var c := center - h * half_l + h * (length * k / cars)
			ci.draw_line(c - n * half_w, c + n * half_w, TRAIN_OUTLINE, 2.5 * px, true)


## Radio en píxeles del halo de una estación con `waiting` personas (0 si nadie).
static func waiting_halo_radius_px(waiting: int) -> float:
	if waiting <= 0:
		return 0.0
	return minf(WAITING_HALO_BASE_PX + WAITING_HALO_SCALE_PX * sqrt(waiting / WAITING_HALO_REFERENCE), WAITING_HALO_MAX_PX)


## Halo de personas esperando (tamaño) con el color de su nivel de saturación.
static func draw_waiting_halo(ci: CanvasItem, center: Vector2, waiting: int, color: Color, px: float) -> void:
	var r := waiting_halo_radius_px(waiting) * px
	if r <= 0.0:
		return
	ci.draw_circle(center, r, Color(color, WAITING_HALO_FILL_ALPHA), true, -1.0, true)
	ci.draw_arc(center, r, 0.0, TAU, 48, Color(color, 0.85), WAITING_HALO_RING_PX * px, true)


## Medidor de ocupación de un tren: fondo oscuro y relleno proporcional a
## `fill` (0–1, carga / capacidad máxima) con el color del nivel.
static func draw_occupancy_meter(ci: CanvasItem, center: Vector2, fill: float, color: Color, px: float) -> void:
	var s := OCCUPANCY_METER_SIZE * px
	var r := Rect2(center - Vector2(s.x * 0.5, OCCUPANCY_METER_OFFSET_PX * px + s.y * 0.5), s)
	ci.draw_rect(r.grow(1.0 * px), TRAIN_OUTLINE)
	ci.draw_rect(r, Color("#2a3342"))
	var f := clampf(fill, 0.0, 1.0)
	if f > 0.0:
		ci.draw_rect(Rect2(r.position, Vector2(maxf(s.x * f, 1.5 * px), s.y)), color)


static func municipality_fill(municipality_id: String) -> Color:
	return MUNICIPALITY_FILLS.get(municipality_id, MUNICIPALITY_FILL_DEFAULT)


## Dibuja un trazado con el estilo correspondiente a su nivel.
## `px` = unidades del mundo por píxel de pantalla (1.0 en controles de UI).
static func draw_route(ci: CanvasItem, points: PackedVector2Array, color: Color, level: String, px: float) -> void:
	if points.size() < 2:
		return
	var width := LINE_PX * px
	match level:
		"subterraneo":
			# Base continua oscura + guiones del color de la línea.
			ci.draw_polyline(points, color.darkened(UNDERGROUND_BASE_DARKEN), width, true)
			var dashes := dash_polyline(points, UNDERGROUND_DASH_PX * px, UNDERGROUND_GAP_PX * px)
			if not dashes.is_empty():
				ci.draw_multiline(dashes, color, width, true)
		"deprimido":
			ci.draw_polyline(points, color, width, true)
			ci.draw_polyline(points, color.darkened(0.65), width * 0.3, true)
		"elevado":
			ci.draw_polyline(points, Color.WHITE, width + 2.0 * px, true)
			ci.draw_polyline(points, color, width, true)
		_:
			ci.draw_polyline(points, color, width, true)


static func draw_route_casing(ci: CanvasItem, points: PackedVector2Array, px: float) -> void:
	if points.size() >= 2:
		ci.draw_polyline(points, LINE_CASING, (LINE_PX + LINE_CASING_EXTRA_PX) * px, true)


## Dibuja un marcador de estación centrado en `center`.
static func draw_station_marker(ci: CanvasItem, center: Vector2, line_color: Color, terminal: bool,
		hovered: bool, selected: bool, px: float) -> void:
	var r := (TERMINAL_RADIUS_PX if terminal else STATION_RADIUS_PX)
	if hovered or selected:
		r += STATION_HOVER_GROW_PX
	if selected:
		ci.draw_circle(center, STATION_SELECTED_HALO_PX * px, Color(line_color, 0.28), true, -1.0, true)
		ci.draw_circle(center, (r + STATION_RING_PX + 1.5) * px, Color.WHITE, true, -1.0, true)
	ci.draw_circle(center, (r + STATION_RING_PX * 0.5) * px, line_color, true, -1.0, true)
	ci.draw_circle(center, (r - STATION_RING_PX * 0.5) * px, STATION_FILL, true, -1.0, true)


## Convierte una polilínea en pares de puntos (guiones) para draw_multiline.
static func dash_polyline(points: PackedVector2Array, dash: float, gap: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if dash <= 0.0:
		return out
	var period := dash + gap
	var phase := 0.0  # distancia recorrida dentro del periodo actual
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		var seg_len := a.distance_to(b)
		if seg_len <= 0.0:
			continue
		var dir := (b - a) / seg_len
		var t := 0.0
		while t < seg_len:
			var step := minf(period - phase, seg_len - t)
			if phase < dash:
				var dash_end := minf(dash - phase, step)
				out.append(a + dir * t)
				out.append(a + dir * (t + dash_end))
			t += step
			phase = fmod(phase + step, period)
	return out
