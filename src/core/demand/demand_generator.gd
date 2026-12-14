class_name DemandGenerator
extends RefCounted
## Muestreo de la demanda a partir de la matriz OD.
##
## Para cada parada de origen agrupa las relaciones en flujos (misma franja
## y distribución temporal). En un intervalo [t0, t1) la media de viajes es
## Λ = Σ viajes_flujo × (fracción de su distribución en el intervalo); el
## número de viajes es Poisson(Λ) y el destino de cada uno se elige con la
## probabilidad de su relación (equivale a una Poisson independiente por
## par origen-destino). Cada parada tiene su propio generador
## pseudoaleatorio: su demanda no depende de las demás ni de la operación.


class Stream:
	extends RefCounted
	var band: int
	var distribution: int
	var start_ms: int
	var end_ms: int
	var total: float
	var destinations := PackedInt32Array()
	var cumulative := PackedFloat64Array()  # fracción acumulada (0..1]


var _streams: Array = []  # por parada: Array[Stream]
var _rngs: Array[DeterministicRng] = []
## Viajes por destino del último muestreo (reutilizado entre llamadas).
var last_counts := {}


func reseed(seed_value: int, stop_count: int) -> void:
	_rngs.clear()
	for s in stop_count:
		_rngs.append(DeterministicRng.new(seed_value, s))


func rng(stop: int) -> DeterministicRng:
	return _rngs[stop]


## Prepara los flujos de cada parada a partir de la matriz del día.
func setup_day(od: OdMatrix, scenario: DemandScenario, stop_count: int) -> void:
	_streams.clear()
	_streams.resize(stop_count)
	for s in stop_count:
		_streams[s] = []
	var index := {}  # "origen:franja:distribución" -> Stream
	for i in od.relation_count():
		var o := od.origin[i]
		var key := "%d:%d:%d" % [o, od.band[i], od.distribution[i]]
		var st: Stream = index.get(key)
		if st == null:
			st = Stream.new()
			st.band = od.band[i]
			st.distribution = od.distribution[i]
			st.start_ms = scenario.bands[st.band].start_ms
			st.end_ms = scenario.bands[st.band].end_ms
			index[key] = st
			(_streams[o] as Array).append(st)
		st.total += od.trips[i]
		st.destinations.append(od.destination[i])
		st.cumulative.append(st.total)
	for o in stop_count:
		for st: Stream in _streams[o]:
			for k in st.cumulative.size():
				st.cumulative[k] /= st.total


## Viajes esperados que salen de `stop` en [t0_ms, t1_ms) (ms del día).
func expected(stop: int, t0_ms: int, t1_ms: int) -> float:
	var lam := 0.0
	if stop >= _streams.size():
		return 0.0
	for st: Stream in _streams[stop]:
		lam += st.total * _mass(st, t0_ms, t1_ms)
	return lam


## Muestrea los viajes que salen de `stop` en [t0_ms, t1_ms). Deja los
## viajes por destino en `last_counts` y devuelve el total.
func sample(stop: int, t0_ms: int, t1_ms: int) -> int:
	last_counts.clear()
	if stop >= _streams.size() or (_streams[stop] as Array).is_empty():
		return 0
	var streams: Array = _streams[stop]
	var lambdas := PackedFloat64Array()
	var lam := 0.0
	for st: Stream in streams:
		var l := st.total * _mass(st, t0_ms, t1_ms)
		lambdas.append(l)
		lam += l
	if lam <= 0.0:
		return 0
	var r := _rngs[stop]
	var n := r.poisson(lam)
	for i in n:
		var u := r.randf() * lam
		var k := 0
		while k < lambdas.size() - 1 and u >= lambdas[k]:
			u -= lambdas[k]
			k += 1
		var st: Stream = streams[k]
		var d := st.destinations[_search(st.cumulative, r.randf())]
		last_counts[d] = last_counts.get(d, 0) + 1
	return n


static func _mass(st: Stream, t0: int, t1: int) -> float:
	if t1 <= st.start_ms or t0 >= st.end_ms:
		return 0.0
	var span := float(st.end_ms - st.start_ms)
	var x0 := (maxi(t0, st.start_ms) - st.start_ms) / span
	var x1 := (mini(t1, st.end_ms) - st.start_ms) / span
	return DemandScenario.distribution_cdf(st.distribution, x1) - DemandScenario.distribution_cdf(st.distribution, x0)


## Primer índice con cumulative[i] > u.
static func _search(cumulative: PackedFloat64Array, u: float) -> int:
	var lo := 0
	var hi := cumulative.size() - 1
	while lo < hi:
		var mid := (lo + hi) >> 1
		if cumulative[mid] > u:
			hi = mid
		else:
			lo = mid + 1
	return lo
