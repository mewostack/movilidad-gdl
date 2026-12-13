class_name FleetManager
extends RefCounted
## Administración de las unidades de una línea: creación, reparto inicial
## entre terminales, andenes y cochera, y asignación de unidades disponibles
## a las salidas. Nunca crea unidades más allá de la flota configurada.

## Andenes por terminal: uno por vía.
const PLATFORMS_PER_TERMINAL := 2

var units: Array[TrainUnit] = []
var _rail: RailLine


func _init(rail: RailLine) -> void:
	_rail = rail


## Crea la flota según la composición de `config` (un tren por entrada de
## `config.cars_per_train()`, numerados de menos a más vagones) y la reparte
## alternando entre las dos terminales, para que ambas reciban trenes de
## cada composición. En cada terminal los primeros trenes ocupan los andenes
## (primero el de la vía de salida) y el resto queda en cochera. Con un
## número impar de trenes, el extra queda en la terminal final.
func create_units(line_id: String, config: OperationsConfig) -> void:
	units.clear()
	var cars := config.cars_per_train()
	var placed := {LineTrack.FORWARD: 0, LineTrack.BACKWARD: 0}
	for i in cars.size():
		var unit := TrainUnit.new("%s-T%02d" % [line_id, i + 1], line_id, cars[i])
		unit.max_speed_mps = config.max_speed_kmh / 3.6
		unit.dwell_time_s = config.dwell_time_s
		units.append(unit)
		var direction := LineTrack.FORWARD if i % 2 == 1 else LineTrack.BACKWARD
		var k: int = placed[direction]
		placed[direction] = k + 1
		var platform := -1
		if k < PLATFORMS_PER_TERMINAL:
			var departure_track := _rail.track_index_for(direction)
			platform = departure_track if k == 0 else 1 - departure_track
		place_at_terminal(unit, direction, 0, platform)


## Trenes por número de vagones (sólo composiciones presentes).
func count_by_cars() -> Dictionary:
	var out := {}
	for u in units:
		out[u.cars] = out.get(u.cars, 0) + 1
	return out


## Sitúa una unidad disponible en la terminal de origen de `direction`, en
## el andén `platform` (índice de vía) o en cochera (-1).
func place_at_terminal(unit: TrainUnit, direction: int, since_ms: int, platform: int = -1) -> void:
	var idx := _rail.origin_index(direction)
	unit.state = TrainUnit.State.AVAILABLE
	unit.direction = direction
	unit.station_index = idx
	unit.next_station_index = -1
	unit.platform = platform
	unit.reserved_platform = -1
	unit.origin_platform = -1
	unit.held_at_signal = false
	unit.incident_remaining_s = 0.0
	unit.speed_limit_mps = INF
	unit.track_index = platform if platform >= 0 else _rail.track_index_for(direction)
	unit.chainage_m = _rail.platform_chainage(idx, unit.track_index)
	unit.previous_chainage_m = unit.chainage_m
	unit.speed_mps = 0.0
	unit.dwell_remaining_s = 0.0
	unit.layover_remaining_s = 0.0
	unit.available_since_ms = since_ms
	unit.trip_id = ""


## Unidad disponible en `terminal_index` lista para salir en `direction`, o
## null. Primero las que esperan en andén y después las de cochera; dentro
## de cada grupo, la que lleva más tiempo disponible (empate: identificador).
func take_available(terminal_index: int, direction: int) -> TrainUnit:
	var best: TrainUnit = null
	for u in units:
		if u.state != TrainUnit.State.AVAILABLE or u.station_index != terminal_index or u.direction != direction:
			continue
		if best == null or _departs_before(u, best):
			best = u
	return best


static func _departs_before(a: TrainUnit, b: TrainUnit) -> bool:
	var a_platform := a.platform >= 0
	var b_platform := b.platform >= 0
	if a_platform != b_platform:
		return a_platform
	if a.available_since_ms != b.available_since_ms:
		return a.available_since_ms < b.available_since_ms
	return a.id < b.id


## Tren que ocupa o tiene reservado el andén `platform` de la terminal
## `terminal_index`, o null si está libre.
func platform_user(terminal_index: int, platform: int) -> TrainUnit:
	for u in units:
		if u.platform == platform and u.station_index == terminal_index and \
				(u.state == TrainUnit.State.LAYOVER or u.state == TrainUnit.State.AVAILABLE):
			return u
		if u.reserved_platform == platform and u.is_in_trip() and _rail.destination_index(u.direction) == terminal_index:
			return u
	return null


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


func count_in_depot() -> int:
	var n := 0
	for u in units:
		if u.is_in_depot():
			n += 1
	return n


func count_held_at_signal() -> int:
	var n := 0
	for u in units:
		if u.held_at_signal:
			n += 1
	return n


## true si todas las unidades están en terminales (sin viaje en curso).
func all_in_terminals() -> bool:
	for u in units:
		if u.is_in_trip():
			return false
	return true
