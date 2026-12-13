class_name FleetManager
extends RefCounted
## Administración de las unidades de una línea: creación, reparto inicial
## entre terminales y asignación de unidades disponibles a las salidas.
## Nunca crea unidades más allá de la flota configurada.

var units: Array[TrainUnit] = []
var _track: LineTrack


func _init(track: LineTrack) -> void:
	_track = track


## Crea `count` unidades y las reparte entre las dos terminales: la primera
## mitad en la terminal de origen del sentido +1 y el resto en la opuesta
## (si es impar, la unidad extra va a la terminal final). Supuesto de
## simulación: no se modelan cocheras ni maniobras de inyección.
func create_units(line_id: String, count: int, config: OperationsConfig) -> void:
	units.clear()
	var forward_count := count / 2
	for i in count:
		var unit := TrainUnit.new("%s-T%02d" % [line_id, i + 1], line_id)
		unit.max_speed_mps = config.max_speed_kmh / 3.6
		unit.dwell_time_s = config.dwell_time_s
		units.append(unit)
		place_at_terminal(unit, LineTrack.FORWARD if i < forward_count else LineTrack.BACKWARD, 0)


## Sitúa una unidad disponible en la terminal de origen de `direction`.
func place_at_terminal(unit: TrainUnit, direction: int, since_ms: int) -> void:
	var idx := _track.origin_index(direction)
	unit.state = TrainUnit.State.AVAILABLE
	unit.direction = direction
	unit.station_index = idx
	unit.next_station_index = -1
	unit.chainage_m = _track.station_chainage[idx]
	unit.previous_chainage_m = unit.chainage_m
	unit.speed_mps = 0.0
	unit.dwell_remaining_s = 0.0
	unit.layover_remaining_s = 0.0
	unit.available_since_ms = since_ms
	unit.trip_id = ""


## Unidad disponible en `terminal_index` lista para salir en `direction`
## (la que lleva más tiempo esperando; empate: identificador). null si no hay.
func take_available(terminal_index: int, direction: int) -> TrainUnit:
	var best: TrainUnit = null
	for u in units:
		if u.state != TrainUnit.State.AVAILABLE or u.station_index != terminal_index or u.direction != direction:
			continue
		if best == null or u.available_since_ms < best.available_since_ms or (u.available_since_ms == best.available_since_ms and u.id < best.id):
			best = u
	return best


func get_unit(unit_id: String) -> TrainUnit:
	for u in units:
		if u.id == unit_id:
			return u
	return null


func count_in_state(state: TrainUnit.State) -> int:
	var n := 0
	for u in units:
		if u.state == state:
			n += 1
	return n


func count_available_at(terminal_index: int) -> int:
	var n := 0
	for u in units:
		if u.state == TrainUnit.State.AVAILABLE and u.station_index == terminal_index:
			n += 1
	return n


## true si todas las unidades están en terminales (sin viaje en curso).
func all_in_terminals() -> bool:
	for u in units:
		if u.is_in_trip():
			return false
	return true
