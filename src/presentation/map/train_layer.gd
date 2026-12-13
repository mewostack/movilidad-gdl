class_name TrainLayer
extends Node2D
## Dibuja los trenes de la simulación sobre la vía, con posiciones
## interpoladas entre pasos fijos para un movimiento fluido. Sólo lee el
## estado de la simulación: no contiene lógica ferroviaria.

var _zoom := 1.0
var _track: LineTrack
var _car_length_m := 30.0
## id -> {pos, heading, direction, state} de lo dibujado en el último frame.
var _drawn: Dictionary = {}
var _positions: Dictionary = {}  # id -> Vector2 (para selección)
var _hovered_id := ""
var _selected_id := ""


func setup(track: LineTrack, car_length_m: float) -> void:
	_track = track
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


func get_train_position(train_id: String) -> Variant:
	return _positions.get(train_id)


## Tren bajo un punto del mundo, o "".
func train_at(world_point: Vector2) -> String:
	return StationPicker.pick(_positions, world_point, MapStyle.TRAIN_HIT_RADIUS_PX / _zoom)


## Actualiza las posiciones a partir del estado de la simulación.
## `alpha`: fracción del paso en curso para interpolar (0..1).
func update_from(units: Array[TrainUnit], alpha: float) -> void:
	if _track == null:
		return
	_drawn.clear()
	_positions.clear()
	var px := 1.0 / _zoom
	var terminal_stack := {}  # índice de estación -> trenes ya dibujados allí parados
	for u in units:
		if not u.is_visible_on_track():
			continue
		var s := lerpf(u.previous_chainage_m, u.chainage_m, alpha)
		var heading := _track.tangent_at(s) * u.direction
		var side := Vector2(-heading.y, heading.x)  # derecha del sentido de marcha (eje Y hacia abajo)
		var lateral := MapStyle.TRAIN_SIDE_OFFSET_PX
		if u.state == TrainUnit.State.LAYOVER:
			# Las unidades en regulación se apilan hacia fuera, dejando libre el
			# carril del tren que sale de esa terminal en ese momento.
			var k: int = terminal_stack.get(u.station_index, 0)
			terminal_stack[u.station_index] = k + 1
			lateral += (k + 1) * (MapStyle.TRAIN_WIDTH_PX + 3.0)
		var pos := _track.point_at(s) + side * lateral * px
		_drawn[u.id] = {"pos": pos, "heading": heading, "direction": u.direction, "cars": u.cars}
		_positions[u.id] = pos
	queue_redraw()


func _draw() -> void:
	var px := 1.0 / _zoom
	var width := MapStyle.TRAIN_WIDTH_PX * px
	for id: String in _drawn:
		if id != _selected_id:
			_draw_one(_drawn[id], width, id == _hovered_id, false, px)
	if _drawn.has(_selected_id):
		_draw_one(_drawn[_selected_id], width, false, true, px)


## Longitud dibujada: la real del tren (vagones × longitud de vagón) o, con
## poco zoom, un mínimo en pantalla proporcional al número de vagones.
func drawn_length(cars: int, px: float) -> float:
	return maxf(cars * _car_length_m, MapStyle.TRAIN_MIN_LENGTH_PX * px * (0.5 + 0.25 * cars))


func _draw_one(t: Dictionary, width: float, highlighted: bool, selected: bool, px: float) -> void:
	var cars: int = t["cars"]
	MapStyle.draw_train(self, t["pos"], t["heading"], drawn_length(cars, px), width, MapStyle.train_color(t["direction"]),
		highlighted, selected, px, cars)
