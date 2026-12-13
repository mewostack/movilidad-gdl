class_name BaseMapLayer
extends Node2D
## Capa cartográfica base: municipios (relleno, límites y nombres),
## vialidad jerarquizada y vías férreas de contexto.
##
## La geometría se proyecta una sola vez en setup(); al cambiar el zoom sólo
## se vuelve a emitir el dibujo con grosores constantes en pantalla.

var _zoom := 1.0
var _borders: Array[PackedVector2Array] = []
var _labels: Array[Dictionary] = []          # {text, pos}
var _roads: Dictionary = {}                  # clase -> PackedVector2Array (pares)
var _rail := PackedVector2Array()            # pares
var _font: Font


func setup(map_data: MapData, projection: GeoProjection) -> void:
	_font = ThemeDB.fallback_font
	for child in get_children():
		child.queue_free()
	_borders.clear()
	_labels.clear()
	_roads.clear()

	for m in map_data.municipalities:
		for ring: Array in m.rings:
			var pts := projection.project_coordinates(ring)
			var fill := Polygon2D.new()
			fill.polygon = pts
			fill.color = MapStyle.municipality_fill(m.id)
			fill.antialiased = true
			fill.show_behind_parent = true  # bajo la vialidad dibujada en _draw()
			add_child(fill)
			_borders.append(pts)
		_labels.append({"text": m.name.to_upper(), "pos": projection.project(m.label_lon, m.label_lat)})

	for cls: String in map_data.roads_by_class:
		_roads[cls] = _to_segment_pairs(map_data.roads_by_class[cls], projection)
	for cat: String in map_data.railways_by_category:
		_rail.append_array(_to_segment_pairs(map_data.railways_by_category[cat], projection))
	queue_redraw()


func set_zoom(zoom_level: float) -> void:
	if not is_equal_approx(zoom_level, _zoom):
		_zoom = zoom_level
		queue_redraw()


func _draw() -> void:
	var px := 1.0 / _zoom
	# Vialidad de menor a mayor jerarquía, para que las principales queden encima.
	for cls in MapData.ROAD_CLASSES:
		var style: Dictionary = MapStyle.ROADS[cls]
		if _roads.has(cls) and _zoom >= style["min_zoom"]:
			draw_multiline(_roads[cls], style["color"], style["px"] * px, true)
	if not _rail.is_empty():
		draw_multiline(_rail, MapStyle.CONTEXT_RAIL, MapStyle.CONTEXT_RAIL_PX * px, true)
	for border in _borders:
		draw_polyline(border, MapStyle.MUNICIPALITY_BORDER, MapStyle.MUNICIPALITY_BORDER_PX * px, true)
	_draw_labels(px)


func _draw_labels(px: float) -> void:
	if _font == null:
		return
	var size := MapStyle.MUNICIPALITY_LABEL_SIZE
	for label in _labels:
		var text: String = label["text"]
		var text_size := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
		# Escala inversa al zoom: el texto conserva su tamaño en pantalla.
		draw_set_transform(label["pos"], 0.0, Vector2(px, px))
		draw_string_outline(_font, Vector2(-text_size.x * 0.5, 0.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, MapStyle.LABEL_OUTLINE_PX, Color(MapStyle.LABEL_OUTLINE, 0.6))
		draw_string(_font, Vector2(-text_size.x * 0.5, 0.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, MapStyle.MUNICIPALITY_LABEL)
	draw_set_transform(Vector2.ZERO)


## LineStrings GeoJSON -> pares de puntos consecutivos para draw_multiline.
static func _to_segment_pairs(lines: Array, projection: GeoProjection) -> PackedVector2Array:
	var out := PackedVector2Array()
	for coords: Array in lines:
		var pts := projection.project_coordinates(coords)
		for i in range(1, pts.size()):
			out.append(pts[i - 1])
			out.append(pts[i])
	return out
