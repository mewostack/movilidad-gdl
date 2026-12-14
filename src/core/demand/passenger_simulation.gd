class_name PassengerSimulation
extends RefCounted
## Simulación de pasajeros por eventos discretos sobre grupos (cohortes).
##
## No conoce trenes ni vías: sólo paradas, patrones de servicio (ServiceNetwork)
## y vehículos con capacidad que llegan a una parada y salen de ella. Un
## adaptador (p. ej. RailDemandAdapter) traduce los eventos de cada medio de
## transporte a llegadas y salidas de vehículos.
##
## Los eventos se procesan en orden de instante y, a igualdad, por tipo
## (Kind): la generación y las llegadas de pasajeros van antes que los
## trenes; en un tren, el descenso va antes que el abordaje. El tiempo es
## absoluto en ms (día × 86 400 000 + ms del día), siempre entero: el
## resultado no depende del tiempo real ni de cómo se repartan los pasos.

enum Kind {
	DAY_START,           ## cambio de día: perfil de demanda y estadísticas
	GENERATION,          ## PassengerGeneration: viajes de una parada en un intervalo
	PASSENGER_ARRIVAL,   ## PassengerArrival: un grupo llega al andén
	TRAIN_ARRIVAL,       ## TrainArrival: un vehículo llega a una parada
	ALIGHTING,           ## PassengerAlighting: descenso en la parada
	TRIP_COMPLETION,     ## PassengerTripCompletion: viajes terminados
	BOARDING,            ## PassengerBoarding: abordaje en la parada
	TRAIN_DEPARTURE,     ## TrainDeparture: rezagados, salida y ocupación
}
const KIND_NAMES := ["DayStart", "PassengerGeneration", "PassengerArrival", "TrainArrival",
	"PassengerAlighting", "PassengerTripCompletion", "PassengerBoarding", "TrainDeparture"]
const KIND_COUNT := 8
## Grupos que se revisan desde el final de la cola al buscar uno compatible.
const MERGE_SCAN_LIMIT := 16
const NONE := CohortStore.NONE

var network: ServiceNetwork
var routes: RouteTable
var scenario: DemandScenario
var config: DemandConfig
var store := CohortStore.new()
var events := EventQueue.new()
var stats := DemandStatistics.new()
var generator := DemandGenerator.new()
var od: OdMatrix

## Instante actual (ms absolutos).
var now_ms := 0
## Fecha del día 0 (AAAA-MM-DD).
var start_date := "2027-01-04"
var current_day := 0
var events_processed := 0
var events_by_kind := PackedInt64Array()
## Registro opcional de eventos procesados: [instante, tipo, a, b].
var record_events := false
var event_log: Array[PackedInt64Array] = []

# Andenes: una cola FIFO por parada y patrón que la sirve (salvo en su
# última parada). Las listas 0..queue_count-1 del CohortStore son las colas.
var queue_count := 0
var queue_stop := PackedInt32Array()
var queue_pattern := PackedInt32Array()
var _queue_of: Array[PackedInt32Array] = []      # por patrón: posición -> cola
var _queues_at_stop: Array[PackedInt32Array] = []
var stop_waiting := PackedInt64Array()
var _access_ms := PackedInt64Array()

# Vehículos: la lista queue_count + v del CohortStore son sus pasajeros.
var vehicle_count := 0
var vehicle_names := PackedStringArray()
var vehicle_nominal := PackedInt32Array()
var vehicle_maximum := PackedInt32Array()
var vehicle_pattern := PackedInt32Array()
var vehicle_stop := PackedInt32Array()
var vehicle_boarded := PackedInt64Array()
var vehicle_alighted := PackedInt64Array()
var vehicle_last_boarded := PackedInt32Array()
var vehicle_last_alighted := PackedInt32Array()
## Capacidad nominal media de los vehículos (referencia de saturación).
var reference_capacity := 1.0
var _onboard_index: Array[Dictionary] = []   # por vehículo: clave ruta/tramo -> grupo
var _completions: Array[PackedInt32Array] = []


func _init(p_network: ServiceNetwork, p_scenario: DemandScenario, p_config: DemandConfig) -> void:
	network = p_network
	scenario = p_scenario
	config = p_config
	routes = RouteTable.build(network)
	_build_queues()
	events_by_kind.resize(KIND_COUNT)


func apply_config(new_config: DemandConfig) -> void:
	config = new_config


## Define los vehículos que pueden transportar pasajeros (en orden: su
## índice es el que usan las llegadas y salidas). Llamar antes de reset().
func set_vehicles(names: PackedStringArray, nominal: PackedInt32Array, maximum: PackedInt32Array) -> void:
	assert(names.size() == nominal.size() and names.size() == maximum.size())
	vehicle_count = names.size()
	vehicle_names = names
	vehicle_nominal = nominal
	vehicle_maximum = maximum
	vehicle_pattern = _filled32(vehicle_count, -1)
	vehicle_stop = _filled32(vehicle_count, -1)
	vehicle_boarded = PackedInt64Array()
	vehicle_boarded.resize(vehicle_count)
	vehicle_alighted = PackedInt64Array()
	vehicle_alighted.resize(vehicle_count)
	vehicle_last_boarded = _filled32(vehicle_count, 0)
	vehicle_last_alighted = _filled32(vehicle_count, 0)
	_onboard_index.clear()
	_completions.clear()
	for v in vehicle_count:
		_onboard_index.append({})
		_completions.append(PackedInt32Array())
	var total := 0
	for n in nominal:
		total += n
	reference_capacity = maxf(float(total) / maxi(vehicle_count, 1), 1.0)
	store.ensure_lists(queue_count + vehicle_count)


## Actualiza la capacidad de un vehículo (p. ej. tras recomponer la flota).
func set_vehicle_capacity(v: int, nominal: int, maximum: int) -> void:
	vehicle_nominal[v] = nominal
	vehicle_maximum[v] = maximum


## Reinicia el día: sin pasajeros, estadísticas a cero y la demanda del día
## de `start_abs_ms` programada desde ese instante.
func reset(start_abs_ms: int, p_start_date: String) -> void:
	start_date = p_start_date
	store.clear(queue_count + vehicle_count)
	events.clear()
	event_log.clear()
	now_ms = start_abs_ms
	events_processed = 0
	events_by_kind = PackedInt64Array()
	events_by_kind.resize(KIND_COUNT)
	stop_waiting = PackedInt64Array()
	stop_waiting.resize(network.stop_count())
	for v in vehicle_count:
		vehicle_pattern[v] = -1
		vehicle_stop[v] = -1
		vehicle_boarded[v] = 0
		vehicle_alighted[v] = 0
		vehicle_last_boarded[v] = 0
		vehicle_last_alighted[v] = 0
		_onboard_index[v].clear()
		_completions[v] = PackedInt32Array()
	generator.reseed(config.rng_seed, network.stop_count())
	_access_ms = PackedInt64Array()
	_access_ms.resize(network.stop_count())
	for s in network.stop_count():
		var sd := scenario.station_demand(network.stop_ids[s])
		_access_ms[s] = (sd.access_time_s if sd else config.default_access_time_s) * 1000
	_begin_day(start_abs_ms / SimTime.MS_PER_DAY)
	events.push(_next_midnight(start_abs_ms), Kind.DAY_START)
	for s in network.stop_count():
		events.push(start_abs_ms, Kind.GENERATION, s)


## Procesa todos los eventos con instante ≤ `t_ms`.
func advance_to(t_ms: int) -> void:
	while events.size() > 0 and events.peek_time() <= t_ms:
		events.pop()
		now_ms = events.popped_time
		_dispatch(events.popped_kind, events.popped_a, events.popped_b)
	if t_ms > now_ms:
		now_ms = t_ms


# --- Entradas de los medios de transporte ---------------------------------------

## El vehículo `v` empieza a servir el patrón `pattern` (−1: fuera de servicio).
func set_vehicle_pattern(v: int, pattern: int) -> void:
	vehicle_pattern[v] = pattern


## Llegada del vehículo `v` a `stop` en `t_ms`: descenso y después abordaje.
func vehicle_arrival(v: int, stop: int, t_ms: int) -> void:
	assert(t_ms >= now_ms, "evento en el pasado")
	events.push(t_ms, Kind.TRAIN_ARRIVAL, v, stop)


## Salida del vehículo `v` de `stop` en `t_ms`: suben los rezagados si hay sitio.
func vehicle_departure(v: int, stop: int, t_ms: int) -> void:
	assert(t_ms >= now_ms, "evento en el pasado")
	events.push(t_ms, Kind.TRAIN_DEPARTURE, v, stop)


## Crea un grupo de `count` pasajeros de `origin` a `destination` (paradas)
## generado ahora, que llega al andén tras `access_ms` (por defecto, el
## tiempo de acceso de la parada). Para escenarios y pruebas; la demanda
## normal la produce el generador. Devuelve la ranura o −1 si no hay ruta.
func spawn_group(origin: int, destination: int, count: int, access_ms: int = -1) -> int:
	var route := routes.route_between(origin, destination)
	if route < 0 or count <= 0:
		return -1
	var slot := store.create(route, count, now_ms)
	stats.record_generated(origin, hour_of(now_ms), count)
	var delay := access_ms if access_ms >= 0 else _access_ms[origin]
	events.push(now_ms + delay, Kind.PASSENGER_ARRIVAL, slot, store.ids[slot])
	return slot


# --- Consultas --------------------------------------------------------------

func generated_total() -> int:
	return store.generated_pax


func in_access_total() -> int:
	return store.state_pax[CohortStore.State.GENERATED]


func waiting_total() -> int:
	return store.state_pax[CohortStore.State.WAITING]


## Pasajeros a bordo (abordando o viajando).
func onboard_total() -> int:
	return store.state_pax[CohortStore.State.BOARDING] + store.state_pax[CohortStore.State.TRAVELING]


func completed_total() -> int:
	return store.state_pax[CohortStore.State.COMPLETED]


func unserved_total() -> int:
	return store.state_pax[CohortStore.State.UNSERVED]


## Generados − (en camino + esperando + a bordo + completados + no atendidos).
func conservation_gap() -> int:
	return generated_total() - (in_access_total() + waiting_total() + onboard_total() + completed_total() + unserved_total())


## Comprobación completa (grupos, listas, contadores por parada y vehículo).
func audit() -> PackedStringArray:
	var errors := store.audit()
	for s in network.stop_count():
		var sum := 0
		for q in _queues_at_stop[s]:
			sum += store.list_pax[q]
		if sum != stop_waiting[s]:
			errors.append("parada %s: colas suman %d, contador %d" % [network.stop_ids[s], sum, stop_waiting[s]])
	for v in vehicle_count:
		if store.list_pax[_vehicle_list(v)] > vehicle_maximum[v]:
			errors.append("vehículo %s supera su capacidad máxima (%d > %d)" % [vehicle_names[v], store.list_pax[_vehicle_list(v)], vehicle_maximum[v]])
	return errors


func waiting_at(stop: int) -> int:
	return stop_waiting[stop]


func vehicle_load(v: int) -> int:
	return store.list_pax[_vehicle_list(v)]


## Carga / capacidad nominal.
func vehicle_ratio(v: int) -> float:
	return float(vehicle_load(v)) / maxi(vehicle_nominal[v], 1)


func vehicle_level(v: int) -> int:
	return DemandScenario.level_for(scenario.vehicle_levels, vehicle_ratio(v))


## Saturación de una parada: pasajeros de su andén más cargado divididos
## por la capacidad nominal media de un vehículo (cuántos vehículos harían
## falta para vaciarlo).
func station_ratio(stop: int) -> float:
	var worst := 0
	for q in _queues_at_stop[stop]:
		worst = maxi(worst, store.list_pax[q])
	return worst / reference_capacity


func station_level(stop: int) -> int:
	return DemandScenario.level_for(scenario.station_levels, station_ratio(stop))


## Pasajeros que esperan en `stop`, por parada de destino.
func waiting_by_destination(stop: int) -> Dictionary:
	var out := {}
	for q in _queues_at_stop[stop]:
		var c := store.list_head[q]
		while c != NONE:
			var d := routes.route_destination[store.route[c]]
			out[d] = out.get(d, 0) + store.count[c]
			c = store.next[c]
	return out


## Pasajeros que esperan en `stop`, por patrón (sentido).
func waiting_by_pattern(stop: int) -> Dictionary:
	var out := {}
	for q in _queues_at_stop[stop]:
		out[queue_pattern[q]] = store.list_pax[q]
	return out


## Pasajeros a bordo de `v`, por parada de destino.
func onboard_by_destination(v: int) -> Dictionary:
	var out := {}
	var c := store.list_head[_vehicle_list(v)]
	while c != NONE:
		var d := routes.route_destination[store.route[c]]
		out[d] = out.get(d, 0) + store.count[c]
		c = store.next[c]
	return out


## Medio de transporte del tramo en curso de un grupo.
func cohort_mode(slot: int) -> String:
	return network.mode_of_pattern(routes.leg_pattern[routes.leg_index(store.route[slot], store.leg[slot])])


func cohort_origin(slot: int) -> int:
	return routes.route_origin[store.route[slot]]


func cohort_destination(slot: int) -> int:
	return routes.route_destination[store.route[slot]]


func queue_for(stop: int, pattern: int) -> int:
	if pattern < 0 or pattern >= _queue_of.size():
		return -1
	var pos := network.position_in_pattern(pattern, stop)
	return _queue_of[pattern][pos] if pos >= 0 else -1


func queues_at(stop: int) -> PackedInt32Array:
	return _queues_at_stop[stop]


## Día (0, 1, …) de un instante absoluto.
static func day_of(abs_ms: int) -> int:
	return abs_ms / SimTime.MS_PER_DAY


static func hour_of(abs_ms: int) -> int:
	return (abs_ms % SimTime.MS_PER_DAY) / SimTime.MS_PER_HOUR


# --- Eventos ----------------------------------------------------------------

func _dispatch(kind: int, a: int, b: int) -> void:
	events_processed += 1
	events_by_kind[kind] += 1
	if record_events:
		event_log.append(PackedInt64Array([now_ms, kind, a, b]))
	match kind:
		Kind.DAY_START:
			_begin_day(day_of(now_ms))
			events.push(_next_midnight(now_ms), Kind.DAY_START)
		Kind.GENERATION:
			_on_generation(a)
		Kind.PASSENGER_ARRIVAL:
			_on_passenger_arrival(a, b)
		Kind.TRAIN_ARRIVAL:
			vehicle_stop[a] = b
			vehicle_last_alighted[a] = 0
			vehicle_last_boarded[a] = 0
			events.push(now_ms, Kind.ALIGHTING, a, b)
			events.push(now_ms, Kind.BOARDING, a, b)
		Kind.ALIGHTING:
			_on_alighting(a, b)
		Kind.TRIP_COMPLETION:
			_on_trip_completion(a)
		Kind.BOARDING:
			_board(a, b)
		Kind.TRAIN_DEPARTURE:
			_on_departure(a, b)


func _begin_day(day: int) -> void:
	current_day = day
	var date := SimTime.add_days(start_date, day)
	var profile := scenario.day_profile_for_weekday(iso_weekday(date))
	od = OdMatrix.build(scenario, profile, network, routes, config.intensity)
	generator.setup_day(od, scenario, network.stop_count())
	stats.reset(network.stop_count(), day, scenario.day_profiles[profile].name, od.total_trips())


## Viajes de una parada en [ahora, siguiente marca del intervalo) y abandono
## de quienes superaron la espera máxima.
func _on_generation(stop: int) -> void:
	var t := now_ms
	_sweep_abandoned(stop, t)
	var interval := config.generation_interval_s * 1000
	var end := mini((t / interval + 1) * interval, _next_midnight(t))
	var tod := t % SimTime.MS_PER_DAY
	var n := generator.sample(stop, tod, tod + (end - t))
	if n > 0:
		var r := generator.rng(stop)
		var counts := generator.last_counts
		for d: int in counts:
			var c: int = counts[d]
			var route := routes.route_between(stop, d)
			var g := t + int(r.randf() * (end - t))
			var slot := store.create(route, c, g)
			stats.record_generated(stop, hour_of(g), c)
			events.push(g + _access_ms[stop], Kind.PASSENGER_ARRIVAL, slot, store.ids[slot])
	events.push(end, Kind.GENERATION, stop)


## Un grupo llega al andén: espera en la cola de su tramo, fusionándose con
## un grupo equivalente que haya llegado hace poco.
func _on_passenger_arrival(slot: int, cohort_id: int) -> void:
	if store.ids[slot] != cohort_id:
		push_error("Llegada de un grupo inexistente (%d)" % cohort_id)
		return
	var t := now_ms
	var li := routes.leg_index(store.route[slot], store.leg[slot])
	var stop := routes.leg_board[li]
	var q := queue_for(stop, routes.leg_pattern[li])
	var n := store.count[slot]
	store.set_state(slot, CohortStore.State.WAITING)
	store.set_arrival(slot, t)
	var window := config.merge_window_s * 1000
	var c := store.list_tail[q]
	var scanned := 0
	var merged := false
	while c != NONE and scanned < MERGE_SCAN_LIMIT and store.arrival_first_ms[c] >= t - window:
		if store.can_merge(c, slot):
			store.merge_into(c, slot)
			merged = true
			break
		c = store.prev[c]
		scanned += 1
	if not merged:
		store.link_back(slot, q)
	stop_waiting[stop] += n
	stats.record_arrival(stop, n, stop_waiting[stop])


## Descenso: salen del vehículo los grupos cuyo tramo termina en `stop`.
func _on_alighting(v: int, stop: int) -> void:
	var c := store.list_head[_vehicle_list(v)]
	var alighted := 0
	var done := _completions[v]
	while c != NONE:
		var nxt := store.next[c]
		var li := routes.leg_index(store.route[c], store.leg[c])
		if routes.leg_alight[li] == stop:
			var key := _onboard_key(c)
			if _onboard_index[v].get(key, NONE) == c:
				_onboard_index[v].erase(key)
			store.unlink(c)
			alighted += store.count[c]
			if routes.is_last_leg(store.route[c], store.leg[c]):
				store.set_state(c, CohortStore.State.COMPLETED)
				done.append(c)
			else:
				# Transbordos: fuera del alcance de esta versión (las rutas
				# actuales tienen un solo tramo).
				push_error("Ruta con varios tramos no admitida")
		c = nxt
	_completions[v] = done
	if alighted > 0:
		vehicle_alighted[v] += alighted
		vehicle_last_alighted[v] = alighted
		stats.record_alighting(stop, alighted)
		events.push(now_ms, Kind.TRIP_COMPLETION, v, stop)


func _on_trip_completion(v: int) -> void:
	var hour := hour_of(now_ms)
	for c in _completions[v]:
		var n := store.count[c]
		stats.record_completion(hour, n, now_ms * n - store.generated_sum_ms[c])
		store.release(c)
	_completions[v] = PackedInt32Array()


## Abordaje en `stop` del vehículo `v` según la política configurada, sin
## superar su capacidad máxima.
func _board(v: int, stop: int) -> void:
	var q := queue_for(stop, vehicle_pattern[v])
	if q < 0:
		return
	var vl := _vehicle_list(v)
	var avail := vehicle_maximum[v] - store.list_pax[vl]
	var waiting := store.list_pax[q]
	if avail <= 0 or waiting <= 0:
		return
	if waiting <= avail or config.policy_index() == DemandConfig.POLICY_FIFO:
		# FIFO: en orden de llegada al andén; el primer grupo que no cabe
		# entero se divide.
		var c := store.list_head[q]
		while c != NONE and avail > 0:
			var nxt := store.next[c]
			var take := mini(store.count[c], avail)
			_board_part(c, take, v, stop)
			avail -= take
			c = nxt
		return
	# Proporcional: la capacidad se reparte entre los grupos según su
	# tamaño; el resto (por redondeo) va a los primeros en llegar.
	var alloc := PackedInt32Array()
	var slots := PackedInt32Array()
	var assigned := 0
	var c2 := store.list_head[q]
	while c2 != NONE:
		var k := int(store.count[c2] * avail / waiting)
		slots.append(c2)
		alloc.append(k)
		assigned += k
		c2 = store.next[c2]
	var left := avail - assigned
	for i in slots.size():
		if left <= 0:
			break
		if alloc[i] < store.count[slots[i]]:
			alloc[i] += 1
			left -= 1
	for i in slots.size():
		if alloc[i] > 0:
			_board_part(slots[i], alloc[i], v, stop)


## Sube `take` pasajeros del grupo `c` (que espera en la cola de `stop`).
func _board_part(c: int, take: int, v: int, stop: int) -> void:
	var b := c
	if take < store.count[c]:
		b = store.split(c, take)
	else:
		store.unlink(c)
	var t := now_ms
	var wait := store.pending_wait_ms(b, t)
	store.add_wait(b, wait)
	store.set_state(b, CohortStore.State.BOARDING)
	store.link_back(b, _vehicle_list(v))
	stop_waiting[stop] -= take
	vehicle_boarded[v] += take
	vehicle_last_boarded[v] += take
	stats.record_boarding(stop, hour_of(t), take, wait, t - store.arrival_first_ms[b])


## Salida: suben los rezagados que caben, se cuentan los que se quedan por
## falta de espacio y los que abordaron pasan a viajar.
func _on_departure(v: int, stop: int) -> void:
	_board(v, stop)
	var q := queue_for(stop, vehicle_pattern[v])
	var vl := _vehicle_list(v)
	if q >= 0 and store.list_pax[q] > 0 and store.list_pax[vl] >= vehicle_maximum[v]:
		stats.record_denied(stop, store.list_pax[q])
	var index := _onboard_index[v]
	var c := store.list_tail[vl]
	while c != NONE and store.state[c] == CohortStore.State.BOARDING:
		var prv := store.prev[c]
		store.set_state(c, CohortStore.State.TRAVELING)
		var key := _onboard_key(c)
		var existing: int = index.get(key, NONE)
		if existing != NONE and store.is_alive(existing) and store.can_merge(existing, c):
			store.merge_into(existing, c)
		else:
			index[key] = c
		c = prv
	stats.record_departure_load(hour_of(now_ms), vehicle_ratio(v))
	vehicle_stop[v] = -1


func _sweep_abandoned(stop: int, t: int) -> void:
	var limit := config.max_wait_s * 1000
	var hour := hour_of(t)
	for q in _queues_at_stop[stop]:
		var c := store.list_head[q]
		while c != NONE and store.arrival_first_ms[c] + limit <= t:
			var nxt := store.next[c]
			var n := store.count[c]
			store.unlink(c)
			store.set_state(c, CohortStore.State.UNSERVED)
			stop_waiting[stop] -= n
			stats.record_unserved(stop, hour, n)
			store.release(c)
			c = nxt


# --- Utilidades -------------------------------------------------------------

func _build_queues() -> void:
	_queue_of.clear()
	_queues_at_stop.clear()
	for s in network.stop_count():
		_queues_at_stop.append(PackedInt32Array())
	queue_count = 0
	for p in network.pattern_count():
		var seq := network.pattern_stops[p]
		var per_pos := PackedInt32Array()
		for i in seq.size():
			if i == seq.size() - 1:
				per_pos.append(-1)  # en la última parada nadie aborda
				continue
			per_pos.append(queue_count)
			queue_stop.append(seq[i])
			queue_pattern.append(p)
			var at := _queues_at_stop[seq[i]]
			at.append(queue_count)
			_queues_at_stop[seq[i]] = at
			queue_count += 1
		_queue_of.append(per_pos)
	store.ensure_lists(queue_count)


func _vehicle_list(v: int) -> int:
	return queue_count + v


func _onboard_key(c: int) -> int:
	return store.route[c] * 64 + store.leg[c]


static func _next_midnight(t: int) -> int:
	return (t / SimTime.MS_PER_DAY + 1) * SimTime.MS_PER_DAY


static func _filled32(n: int, value: int) -> PackedInt32Array:
	var a := PackedInt32Array()
	a.resize(n)
	a.fill(value)
	return a


## Día de la semana ISO (1 = lunes … 7 = domingo) de una fecha AAAA-MM-DD.
static func iso_weekday(date: String) -> int:
	var parts := date.split("-")
	var unix := Time.get_unix_time_from_datetime_dict({"year": parts[0].to_int(), "month": parts[1].to_int(), "day": parts[2].to_int(), "hour": 12, "minute": 0, "second": 0})
	var wd: int = Time.get_datetime_dict_from_unix_time(unix).weekday
	return 7 if wd == 0 else wd
