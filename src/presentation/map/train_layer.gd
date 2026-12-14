class_name TrainLayer
extends Node2D
## Dibuja los trenes de la simulación sobre su vía real, con posiciones
## interpoladas entre pasos fijos para un movimiento fluido. Sólo lee el
## estado de la simulación: no contiene lógica ferroviaria.
##
## Con poco zoom las dos vías (a unos metros) se confunden en pantalla: cada
## tren se desplaza hacia el exterior de su vía lo justo para que los dos
## sentidos se distingan; con zoom alto se dibuja exactamente sobre su vía.

var _zoom := 1.0
var _rail: RailLine
var _car_length_m := 30.0
## id -> {pos, heading, direction, state} de lo dibujado en el último frame.
var _drawn: Dictionary = {}
var _positions: Dictionary = {}  # id -> Vector2 (para selección)
var _hovered_id := ""
var _selected_id := ""
## id -> {fill, color}: ocupación por tren (vacío sin pasajeros).
var _occupancy: Dictionary = {}


func setup(rail: RailLine, car_length_m: float) -> void:
	_rail = rail
	_car_length_m = car_length_m
	_drawn.clear()
	_positions.clear()
	queue_redraw()


func set_zoom(zoom_level: float) -> void:
	if not is_equal_approx(zoom_level, _zoom):
		_zoom = zoom_level
		queue_redraw()


func set_hovered(train_id: String) -> void:
	if train_id != _hovered_id:
		_hovered_id = train_id
		queue_redraw()


func set_selected(train_id: String) -> void:
	if train_id != _selected_id:
		_selected_id = train_id
		queue_redraw()


## Ocupación por tren ({} para ocultar los medidores).
func set_occupancy(markers: Dictionary) -> void:
	_occupancy = markers
	queue_redraw()


func get_train_position(train_id: String) -> Variant:
	return _positions.get(train_id)


## Tren bajo un punto del mundo, o "".
func train_at(world_point: Vector2) -> String:
	return StationPicker.pick(_positions, world_point, MapStyle.TRAIN_HIT_RADIUS_PX / _zoom)


## Actualiza las posiciones a partir del estado de la simulación.
## `alpha`: fracción del paso en curso para interpolar (0..1).
func update_from(units: Array[TrainUnit], alpha: float) -> void:
	if _rail == null:
		return
	_drawn.clear()
	_positions.clear()
	var px := 1.0 / _zoom
	var outward := outward_offset(px)
	for u in units:
		if not u.is_visible_on_track():
			continue
		var front := lerpf(u.previous_chainage_m, u.chainage_m, alpha)
		var at := _rail.display_position(u, front)
		var track: LineTrack = _rail.tracks[at["track"]]
		# El tren se extiende por detrás de su frente.
		var center := clampf(at["chainage"] - u.direction * u.cars * _car_length_m * 0.5, 0.0, track.length_m)
		var tangent := track.tangent_at(center)
		var right := Vector2(-tangent.y, tangent.x)  # derecha mirando hacia la última estación (eje Y hacia abajo)
		var side := right if track.side == TrackGeometry.SIDE_RIGHT else -right
		var pos := track.point_at(center) + side * outward
		_drawn[u.id] = {"pos": pos, "heading": tangent * u.direction, "direction": u.direction, "cars": u.cars}
		_positions[u.id] = pos
	queue_redraw()


## Desplazamiento (mundo) de cada tren hacia el exterior de su vía: separa
## los dos sentidos en pantalla con poco zoom y se anula con zoom alto, donde
## la separación real entre vías ya es visible.
func outward_offset(px: float) -> float:
	var fade := clampf((MapStyle.TRACK_DETAIL_MIN_ZOOM - _zoom) / MapStyle.TRACK_DETAIL_MIN_ZOOM * 2.0, 0.0, 1.0)
	return maxf(MapStyle.TRAIN_SIDE_OFFSET_PX * px - MapStyle.DOUBLE_TRACK_HALF_GAP_M, 0.0) * fade


func _draw() -> void:
	var px := 1.0 / _zoom
	var width := MapStyle.TRAIN_WIDTH_PX * px
	for id: String in _drawn:
		if id != _selected_id:
			_draw_one(_drawn[id], width, id == _hovered_id, false, px)
	if _drawn.has(_selected_id):
		_draw_one(_drawn[_selected_id], width, false, true, px)
	for id: String in _drawn:
		if _occupancy.has(id):
			var o: Dictionary = _occupancy[id]
			MapStyle.draw_occupancy_meter(self, _drawn[id]["pos"], o["fill"], o["color"], px)


## Longitud dibujada: la real del tren (vagones × longitud de vagón) o, con
## poco zoom, un mínimo en pantalla proporcional al número de vagones.
func drawn_length(cars: int, px: float) -> float:
	return maxf(cars * _car_length_m, MapStyle.TRAIN_MIN_LENGTH_PX * px * (0.5 + 0.25 * cars))


func _draw_one(t: Dictionary, width: float, highlighted: bool, selected: bool, px: float) -> void:
	var cars: int = t["cars"]
	MapStyle.draw_train(self, t["pos"], t["heading"], drawn_length(cars, px), width, MapStyle.train_color(t["direction"]),
		highlighted, selected, px, cars)
