class_name StationLayer
extends Node2D
## Marcadores y etiquetas de estaciones, con estados de hover y selección.

var _zoom := 1.0
var _positions: Dictionary = {}     # id -> Vector2 (mundo)
var _markers: Array[Dictionary] = [] # {id, name, pos, color, terminal}
var _hovered_id := ""
var _selected_id := ""
var _font: Font
## id -> {waiting, color}: personas esperando por estación (vacío sin pasajeros).
var _waiting: Dictionary = {}


func setup(stations: Array[Station], network: TransportNetwork, projection: GeoProjection) -> void:
	_font = ThemeDB.fallback_font
	_positions.clear()
	_markers.clear()
	for st in stations:
		var pos := projection.project(st.lon, st.lat)
		_positions[st.id] = pos
		var line := network.line_of(st)
		_markers.append({"id": st.id, "name": st.name, "pos": pos,
			"color": line.color if line else Color.WHITE, "terminal": st.is_terminal()})
	queue_redraw()


func set_zoom(zoom_level: float) -> void:
	if not is_equal_approx(zoom_level, _zoom):
		_zoom = zoom_level
		queue_redraw()


func set_hovered(station_id: String) -> void:
	if station_id != _hovered_id:
		_hovered_id = station_id
		queue_redraw()


func set_selected(station_id: String) -> void:
	if station_id != _selected_id:
		_selected_id = station_id
		queue_redraw()


## Personas esperando y color de saturación por estación ({} para ocultar).
func set_waiting(markers: Dictionary) -> void:
	_waiting = markers
	queue_redraw()


func get_station_position(station_id: String) -> Variant:
	return _positions.get(station_id)


## Estación bajo un punto del mundo (radio de selección en píxeles).
func station_at(world_point: Vector2) -> String:
	return StationPicker.pick(_positions, world_point, MapStyle.STATION_HIT_RADIUS_PX / _zoom)


func _draw() -> void:
	var px := 1.0 / _zoom
	for id: String in _waiting:
		if _positions.has(id):
			var w: Dictionary = _waiting[id]
			MapStyle.draw_waiting_halo(self, _positions[id], w["waiting"], w["color"], px)
	var selected_marker := {}
	for m in _markers:
		if m["id"] == _selected_id:
			selected_marker = m  # se dibuja al final, encima del resto
			continue
		MapStyle.draw_station_marker(self, m["pos"], m["color"], m["terminal"], m["id"] == _hovered_id, false, px)
	if not selected_marker.is_empty():
		MapStyle.draw_station_marker(self, selected_marker["pos"], selected_marker["color"], selected_marker["terminal"], false, true, px)
	for m in _markers:
		var always: bool = m["terminal"] or m["id"] == _selected_id or m["id"] == _hovered_id
		if always or _zoom >= MapStyle.STATION_LABEL_MIN_ZOOM:
			_draw_label(m, px)
	draw_set_transform(Vector2.ZERO)


func _draw_label(m: Dictionary, px: float) -> void:
	if _font == null:
		return
	var size := MapStyle.STATION_LABEL_SIZE + (2 if m["id"] == _selected_id else 0)
	var offset := Vector2(MapStyle.TERMINAL_RADIUS_PX + 7.0, size * 0.35)
	draw_set_transform(m["pos"], 0.0, Vector2(px, px))
	draw_string_outline(_font, offset, m["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, size, MapStyle.LABEL_OUTLINE_PX, MapStyle.LABEL_OUTLINE)
	draw_string(_font, offset, m["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, size, MapStyle.STATION_LABEL_COLOR)
