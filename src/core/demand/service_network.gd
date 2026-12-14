class_name ServiceNetwork
extends RefCounted
## Red de servicios que ven los pasajeros, independiente del medio de
## transporte: paradas con índice global y patrones de servicio.
##
## Un patrón es la secuencia ordenada de paradas que recorre un vehículo
## (p. ej. «L1 hacia Periférico Sur»). Una línea de tren o de autobús aporta
## uno o más patrones; nada aquí supone dos sentidos ni una sola línea. El
## modelo de pasajeros sólo conoce paradas, patrones y vehículos que
## llegan a una parada sirviendo un patrón.

var stop_ids := PackedStringArray()
var stop_names := PackedStringArray()
## Línea a la que pertenece cada parada (las paradas de transbordo futuras
## se relacionarán entre sí, no se fusionarán).
var stop_lines := PackedStringArray()
var modes := PackedStringArray()
var pattern_ids := PackedStringArray()
var pattern_names := PackedStringArray()
var pattern_lines := PackedStringArray()
var pattern_modes := PackedInt32Array()
## Paradas de cada patrón, en orden de recorrido.
var pattern_stops: Array[PackedInt32Array] = []
## Distancia acumulada (m) a lo largo de cada patrón: coste de las rutas.
var pattern_distance: Array[PackedFloat64Array] = []
var _stop_index := {}      # id -> índice
var _pattern_index := {}   # id -> índice
var _pattern_position: Array[Dictionary] = []  # por patrón: parada -> posición


## Red con las paradas de `lines` y dos patrones por línea (uno por
## sentido de su lista ordenada de estaciones).
static func from_lines(lines: Array[TransitLine]) -> ServiceNetwork:
	var net := ServiceNetwork.new()
	for line in lines:
		var ids := PackedStringArray()
		var cumulative := PackedFloat64Array([0.0])
		for i in line.stations.size():
			var st := line.stations[i]
			net.add_stop(st.id, st.name, line.id)
			ids.append(st.id)
			if i > 0:
				var prev := line.stations[i - 1]
				cumulative.append(cumulative[-1] + GeoProjection.haversine_m(prev.lon, prev.lat, st.lon, st.lat))
		var last := line.stations[-1]
		var first := line.stations[0]
		net.add_pattern(pattern_id_for(line.id, last.id), "%s hacia %s" % [line.name, last.name], line.id, line.mode, ids, cumulative)
		var rev_ids := ids.duplicate()
		rev_ids.reverse()
		var rev_cum := PackedFloat64Array()
		for i in range(cumulative.size() - 1, -1, -1):
			rev_cum.append(cumulative[-1] - cumulative[i])
		net.add_pattern(pattern_id_for(line.id, first.id), "%s hacia %s" % [line.name, first.name], line.id, line.mode, rev_ids, rev_cum)
	return net


## Identificador del patrón de `line_id` que termina en `last_stop_id`.
static func pattern_id_for(line_id: String, last_stop_id: String) -> String:
	return "%s>%s" % [line_id, last_stop_id]


func add_stop(id: String, stop_name: String, line_id: String) -> int:
	if _stop_index.has(id):
		return _stop_index[id]
	_stop_index[id] = stop_ids.size()
	stop_ids.append(id)
	stop_names.append(stop_name)
	stop_lines.append(line_id)
	return stop_ids.size() - 1


func add_pattern(id: String, pattern_name: String, line_id: String, mode: String, stops: PackedStringArray, cumulative_m: PackedFloat64Array) -> int:
	assert(stops.size() >= 2 and cumulative_m.size() == stops.size())
	var mode_index := modes.find(mode)
	if mode_index < 0:
		modes.append(mode)
		mode_index = modes.size() - 1
	var idx := pattern_ids.size()
	_pattern_index[id] = idx
	pattern_ids.append(id)
	pattern_names.append(pattern_name)
	pattern_lines.append(line_id)
	pattern_modes.append(mode_index)
	var seq := PackedInt32Array()
	var pos := {}
	for i in stops.size():
		var s := stop_index(stops[i])
		assert(s >= 0, "parada desconocida %s" % stops[i])
		seq.append(s)
		pos[s] = i
	pattern_stops.append(seq)
	pattern_distance.append(cumulative_m)
	_pattern_position.append(pos)
	return idx


func stop_count() -> int:
	return stop_ids.size()


func pattern_count() -> int:
	return pattern_ids.size()


func stop_index(id: String) -> int:
	return _stop_index.get(id, -1)


func pattern_index(id: String) -> int:
	return _pattern_index.get(id, -1)


## Posición de la parada `stop` en el patrón (−1 si no la sirve).
func position_in_pattern(pattern: int, stop: int) -> int:
	return _pattern_position[pattern].get(stop, -1)


## true si el patrón sirve `from_stop` y después `to_stop`.
func serves_in_order(pattern: int, from_stop: int, to_stop: int) -> bool:
	var a := position_in_pattern(pattern, from_stop)
	var b := position_in_pattern(pattern, to_stop)
	return a >= 0 and b > a


func mode_of_pattern(pattern: int) -> String:
	return modes[pattern_modes[pattern]]
