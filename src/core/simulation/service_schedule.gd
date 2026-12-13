class_name ServiceSchedule
extends RefCounted
## Programación de salidas por intervalo desde ambas terminales.
## Las salidas se representan como datos (lista ordenada), de modo que en
## el futuro puedan modificarse, cancelarse o desfasarse (incidencias).


class Departure:
	extends RefCounted
	var time_ms: int
	var direction: int
	var origin_index: int
	var trip_id: String

	func _init(p_time_ms: int, p_direction: int, p_origin_index: int, p_trip_id: String) -> void:
		time_ms = p_time_ms
		direction = p_direction
		origin_index = p_origin_index
		trip_id = p_trip_id


## Horas de salida (ms) desde `start_ms` hasta `end_ms` inclusive.
static func departure_times(start_ms: int, end_ms: int, headway_ms: int) -> PackedInt64Array:
	var out := PackedInt64Array()
	if headway_ms <= 0 or end_ms < start_ms:
		return out
	var t := start_ms
	while t <= end_ms:
		out.append(t)
		t += headway_ms
	return out


## Salidas de ambos sentidos ordenadas por hora (y sentido +1 primero).
static func build(line_id: String, track: LineTrack, config: OperationsConfig) -> Array[Departure]:
	var out: Array[Departure] = []
	var times := departure_times(config.service_start_ms, config.service_end_ms, config.headway_ms())
	for i in times.size():
		for direction in [LineTrack.FORWARD, LineTrack.BACKWARD]:
			var tag := "A" if direction == LineTrack.FORWARD else "B"
			out.append(Departure.new(times[i], direction, track.origin_index(direction), "%s-%s%03d" % [line_id, tag, i + 1]))
	return out
