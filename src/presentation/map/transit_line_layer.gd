class_name TransitLineLayer
extends Node2D
## Dibuja el trazado de las líneas, distinguiendo el nivel de cada tramo, y
## con zoom alto los ejes de sus dos vías.

var _zoom := 1.0
var _sections: Array[Dictionary] = []   # {points, color, level}
var _tracks: Array[PackedVector2Array] = []


func setup(lines: Array[TransitLine], projection: GeoProjection) -> void:
	_sections.clear()
	_tracks.clear()
	for line in lines:
		for sec in line.sections:
			_sections.append({
				"points": projection.project_coordinates(sec.coordinates),
				"color": line.color,
				"level": sec.level,
			})
		for track in line.tracks:
			_tracks.append(projection.project_coordinates(track.coordinates()))
	queue_redraw()


func set_zoom(zoom_level: float) -> void:
	if not is_equal_approx(zoom_level, _zoom):
		_zoom = zoom_level
		queue_redraw()


func _draw() -> void:
	var px := 1.0 / _zoom
	# Primero todo el contorno, para que las uniones entre tramos queden limpias.
	for s in _sections:
		MapStyle.draw_route_casing(self, s["points"], px)
	for s in _sections:
		MapStyle.draw_route(self, s["points"], s["color"], s["level"], px)
	if _zoom >= MapStyle.TRACK_DETAIL_MIN_ZOOM:
		for points in _tracks:
			draw_polyline(points, MapStyle.TRACK_DETAIL_COLOR, MapStyle.TRACK_DETAIL_PX * px, true)
