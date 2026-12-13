class_name RunningTrack
extends RefCounted
## Una vía real recorrida en un sentido de circulación, con sus límites de
## velocidad y su división en cantones de bloqueo.
##
## Todo se expresa en la coordenada de marcha `x`: metros desde la terminal
## de origen de ese sentido, creciente en el sentido de la marcha. La
## conversión con el kilometraje de la vía es `x = s` (FORWARD) o
## `x = longitud − s` (BACKWARD).
##
## Señalización de bloqueo fijo: cada cantón empieza en una señal. Hay una
## señal de salida SIGNAL_OFFSET_M por delante del punto de parada de cada
## estación intermedia y, entre estaciones, señales intermedias para que
## ningún cantón supere la longitud máxima configurada. El primer cantón
## empieza en la terminal de origen y el último termina en la terminal de
## destino (su señal de entrada protege los andenes).

## Distancia entre el punto de parada de una estación y su señal de salida,
## y entre una señal en rojo y el punto donde se detiene el tren (m).
const SIGNAL_OFFSET_M := 10.0

var direction: int
## Índice de la vía (en RailLine.tracks) que recorre este sentido.
var track_index: int
var track: LineTrack
var length_m: float
## Punto de parada (x) de cada estación, por índice de estación.
var stop_x: PackedFloat64Array = []
## Inicio (x) de cada cantón; signal_x[0] = 0.
var signal_x: PackedFloat64Array = []
var profile: SpeedProfile


static func create(p_track: LineTrack, p_track_index: int, p_direction: int, max_block_length_m: float) -> RunningTrack:
	var rt := RunningTrack.new()
	rt.track = p_track
	rt.track_index = p_track_index
	rt.direction = p_direction
	rt.length_m = p_track.length_m
	for s in p_track.station_chainage:
		rt.stop_x.append(rt.x_of(s))
	rt._build_blocks(max_block_length_m)
	return rt


func x_of(chainage_m: float) -> float:
	return chainage_m if direction == LineTrack.FORWARD else length_m - chainage_m


func chainage_of(x: float) -> float:
	return x if direction == LineTrack.FORWARD else length_m - x


## Índices de estación en el orden en que se recorren.
func station_order() -> PackedInt32Array:
	var out := PackedInt32Array()
	var n := stop_x.size()
	for k in n:
		out.append(k if direction == LineTrack.FORWARD else n - 1 - k)
	return out


func block_count() -> int:
	return signal_x.size()


func block_start(k: int) -> float:
	return signal_x[k]


func block_end(k: int) -> float:
	return signal_x[k + 1] if k + 1 < signal_x.size() else length_m


## Cantón que contiene el punto x (el frente de un tren en una señal ya está
## en el cantón que ella protege).
func block_at(x: float) -> int:
	var lo := 0
	var hi := signal_x.size() - 1
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if signal_x[mid] <= x:
			lo = mid
		else:
			hi = mid - 1
	return lo


## Cantones ocupados por un tren entre `rear_x` y `front_x` (ambos incluidos).
func blocks_between(rear_x: float, front_x: float) -> Vector2i:
	return Vector2i(block_at(maxf(rear_x, 0.0)), block_at(front_x))


func is_last_block(k: int) -> bool:
	return k == signal_x.size() - 1


## Señales intermedias de línea (sin contar la entrada de la terminal de
## origen): una por cantón salvo el primero.
func signal_count() -> int:
	return signal_x.size() - 1


func _build_blocks(max_block_length_m: float) -> void:
	var anchors := PackedFloat64Array([0.0])
	var order := station_order()
	for k in range(1, order.size() - 1):
		anchors.append(stop_x[order[k]] + SIGNAL_OFFSET_M)
	anchors.append(length_m)
	signal_x.clear()
	for i in anchors.size() - 1:
		var a := anchors[i]
		var b := anchors[i + 1]
		var parts := maxi(int(ceil((b - a) / max_block_length_m - 1e-9)), 1)
		for j in parts:
			signal_x.append(a + (b - a) * j / parts)
