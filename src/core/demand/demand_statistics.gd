class_name DemandStatistics
extends RefCounted
## Acumuladores de demanda y calidad del servicio de un día (por hora y por
## parada). Cada evento suma en O(1): nunca se recalcula el historial. Se
## reinician al empezar cada día.

const HOURS := 24

var day_index := 0
var day_profile_name := ""
## Viajes esperados del día según la matriz OD (con la intensidad aplicada).
var expected_day_demand := 0.0

# Totales del día.
var generated := 0
var arrived := 0
var boarded := 0
var completed := 0
var unserved := 0
var denied := 0
var wait_ms := 0          ## Σ esperas de los pasajeros que abordaron
var wait_max_ms := 0
var travel_ms := 0        ## Σ duración puerta a puerta de los viajes completados

# Por hora del día (0..23).
var hourly_generated := PackedInt64Array()
var hourly_boarded := PackedInt64Array()
var hourly_completed := PackedInt64Array()
var hourly_unserved := PackedInt64Array()
var hourly_wait_ms := PackedInt64Array()
## Ocupación de los trenes al salir de cada parada (carga / capacidad nominal).
var hourly_occupancy_sum := PackedFloat64Array()
var hourly_occupancy_samples := PackedInt32Array()

# Por parada.
var stop_generated := PackedInt64Array()
var stop_arrived := PackedInt64Array()
var stop_boarded := PackedInt64Array()
var stop_alighted := PackedInt64Array()
var stop_denied := PackedInt64Array()
var stop_unserved := PackedInt64Array()
var stop_wait_ms := PackedInt64Array()
var stop_wait_max_ms := PackedInt64Array()
var stop_peak_waiting := PackedInt64Array()


func reset(stop_count: int, p_day_index: int, profile_name: String, expected: float) -> void:
	day_index = p_day_index
	day_profile_name = profile_name
	expected_day_demand = expected
	generated = 0
	arrived = 0
	boarded = 0
	completed = 0
	unserved = 0
	denied = 0
	wait_ms = 0
	wait_max_ms = 0
	travel_ms = 0
	hourly_generated = _zeros64(HOURS)
	hourly_boarded = _zeros64(HOURS)
	hourly_completed = _zeros64(HOURS)
	hourly_unserved = _zeros64(HOURS)
	hourly_wait_ms = _zeros64(HOURS)
	hourly_occupancy_sum = PackedFloat64Array()
	hourly_occupancy_sum.resize(HOURS)
	hourly_occupancy_samples = PackedInt32Array()
	hourly_occupancy_samples.resize(HOURS)
	stop_generated = _zeros64(stop_count)
	stop_arrived = _zeros64(stop_count)
	stop_boarded = _zeros64(stop_count)
	stop_alighted = _zeros64(stop_count)
	stop_denied = _zeros64(stop_count)
	stop_unserved = _zeros64(stop_count)
	stop_wait_ms = _zeros64(stop_count)
	stop_wait_max_ms = _zeros64(stop_count)
	stop_peak_waiting = _zeros64(stop_count)


func record_generated(stop: int, hour: int, n: int) -> void:
	generated += n
	hourly_generated[hour] += n
	stop_generated[stop] += n


func record_arrival(stop: int, n: int, waiting_now: int) -> void:
	arrived += n
	stop_arrived[stop] += n
	if waiting_now > stop_peak_waiting[stop]:
		stop_peak_waiting[stop] = waiting_now


func record_boarding(stop: int, hour: int, n: int, total_wait_ms: int, max_wait_ms: int) -> void:
	boarded += n
	wait_ms += total_wait_ms
	hourly_boarded[hour] += n
	hourly_wait_ms[hour] += total_wait_ms
	stop_boarded[stop] += n
	stop_wait_ms[stop] += total_wait_ms
	if max_wait_ms > stop_wait_max_ms[stop]:
		stop_wait_max_ms[stop] = max_wait_ms
	if max_wait_ms > wait_max_ms:
		wait_max_ms = max_wait_ms


func record_alighting(stop: int, n: int) -> void:
	stop_alighted[stop] += n


func record_completion(hour: int, n: int, total_travel_ms: int) -> void:
	completed += n
	travel_ms += total_travel_ms
	hourly_completed[hour] += n


func record_unserved(stop: int, hour: int, n: int) -> void:
	unserved += n
	hourly_unserved[hour] += n
	stop_unserved[stop] += n


func record_denied(stop: int, n: int) -> void:
	denied += n
	stop_denied[stop] += n


func record_departure_load(hour: int, ratio: float) -> void:
	hourly_occupancy_sum[hour] += ratio
	hourly_occupancy_samples[hour] += 1


# --- Consultas --------------------------------------------------------------

func average_wait_s() -> float:
	return wait_ms / 1000.0 / boarded if boarded > 0 else 0.0


func average_travel_s() -> float:
	return travel_ms / 1000.0 / completed if completed > 0 else 0.0


func hourly_average_wait_s(hour: int) -> float:
	return hourly_wait_ms[hour] / 1000.0 / hourly_boarded[hour] if hourly_boarded[hour] > 0 else 0.0


func hourly_average_occupancy(hour: int) -> float:
	var n := hourly_occupancy_samples[hour]
	return hourly_occupancy_sum[hour] / n if n > 0 else 0.0


func stop_average_wait_s(stop: int) -> float:
	return stop_wait_ms[stop] / 1000.0 / stop_boarded[stop] if stop_boarded[stop] > 0 else 0.0


## Ocupación media de las salidas del día (carga / capacidad nominal).
func average_occupancy() -> float:
	var s := 0.0
	var n := 0
	for h in HOURS:
		s += hourly_occupancy_sum[h]
		n += hourly_occupancy_samples[h]
	return s / n if n > 0 else 0.0


static func _zeros64(n: int) -> PackedInt64Array:
	var a := PackedInt64Array()
	a.resize(n)
	return a
