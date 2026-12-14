class_name RailSimulation
extends RefCounted
## Simulación operativa de una línea ferroviaria de doble vía.
##
## Orquesta el reloj, la programación de salidas, la flota y el movimiento
## de los trenes por pasos fijos deterministas. Cada sentido circula por su
## vía real (RailLine). El movimiento respeta los límites de velocidad de la
## vía y la señalización de bloqueo fijo: un tren nunca entra en un cantón
## ocupado por otro, ni en el último cantón antes de una terminal sin un
## andén libre reservado. No depende de nodos ni de la interfaz: la
## presentación sólo lee su estado (punto de integración con un futuro motor
## en Rust/GDExtension, que expondría esta misma API).

## Tipos de evento registrados (para pruebas y diagnósticos).
const EVENT_DEPARTURE := "salida_terminal"
const EVENT_ARRIVAL := "llegada"
const EVENT_STATION_DEPARTURE := "salida_estacion"
const EVENT_TRIP_END := "fin_viaje"
const EVENT_MISSED := "salida_no_cubierta"
const EVENT_SIGNAL_STOP := "detencion_en_senal"
const EVENT_DEPARTURE_HELD := "salida_retenida"
const EVENT_STABLED := "a_cochera"
## Margen añadido a la distancia de frenado al buscar señales por delante (m).
const SIGNAL_LOOKAHEAD_MARGIN_M := 100.0
## Valor de un cantón libre en la tabla de ocupación.
const _FREE := -1

var rail: RailLine
var config: OperationsConfig
var clock: SimulationClock
var fleet: FleetManager
var departures: Array[ServiceSchedule.Departure] = []
## Registro de eventos (sólo si `record_events` es true).
var record_events := false
var events: Array[Dictionary] = []
## Observadores (p. ej. la demanda de pasajeros). Ver RailSimulationListener.
var listeners: Array[RailSimulationListener] = []

var departures_done := 0
var departures_missed := 0
## Salidas que esperaron en terminal porque el primer cantón estaba ocupado.
var departures_delayed := 0
## Ocupaciones simultáneas de un cantón por dos trenes (debe ser siempre 0).
var block_conflicts := 0
var _next_departure := 0
## Salidas cuya hora llegó y esperan a que el primer cantón quede libre.
var _pending: Array[ServiceSchedule.Departure] = []
var _delayed_trips := {}
## Horas reales de salida desde terminal por sentido (para intervalos).
var _departure_log := {LineTrack.FORWARD: PackedInt64Array(), LineTrack.BACKWARD: PackedInt64Array()}
var _one_way_time_s := {}
## Ocupación de cantones por sentido (Array de enteros, por referencia):
## índice del tren en `fleet.units` o _FREE. Se actualiza al avanzar cada
## tren (entra en un cantón al rebasar su señal con el frente y lo libera
## cuando la cola sale de él) y se reconstruye al reiniciar el día.
var _occupancy := {}
var _unit_index := {}  # id -> índice en fleet.units
## Velocidad de crucero y distancia de búsqueda de señales del paso en curso.
var _cruise := 0.0
var _lookahead := 0.0
var _eta_cache := {}


## Trabaja sobre una copia de `p_rail` configurada con `p_config` (vía por
## sentido, límites y cantones), que comparte la geometría.
func _init(p_rail: RailLine, p_config: OperationsConfig) -> void:
	config = p_config
	rail = p_rail.configured(config)
	clock = SimulationClock.new(config.start_date, config.day_start_ms)
	fleet = FleetManager.new(rail)
	reset_day()


## Reinicia el día: reloj a la hora de inicio, flota en terminales y
## programación recalculada. Conserva la fecha actual y el multiplicador.
func reset_day() -> void:
	var speed := clock.speed_multiplier
	clock.reset(clock.date, config.day_start_ms)
	clock.set_speed_multiplier(speed)
	fleet.create_units(rail.line_id, config)
	_reindex()
	_start_service_day()
	for l in listeners:
		l.on_day_start(self)


## Añade un observador. No lo notifica del día en curso: quien lo añade
## decide cuándo sincronizarse (p. ej. llamando a su on_day_start).
func add_listener(listener: RailSimulationListener) -> void:
	if not listeners.has(listener):
		listeners.append(listener)


func remove_listener(listener: RailSimulationListener) -> void:
	listeners.erase(listener)


## Sustituye la configuración (p. ej. desde la UI) y reinicia el día.
func apply_config(new_config: OperationsConfig) -> void:
	config = new_config
	rail.configure(config)
	_one_way_time_s.clear()
	reset_day()


## Avanza con tiempo real (s) según el reloj. Devuelve los pasos ejecutados.
func advance(real_delta_s: float) -> int:
	var steps := clock.consume_real_time(real_delta_s)
	for i in steps:
		step()
	return steps


## Ejecuta pasos hasta alcanzar `target_ms` del día actual (sin cruzar la
## medianoche). Independiente del estado de pausa: para pruebas y saltos.
func run_until(target_ms: int) -> void:
	while clock.time_ms + SimulationClock.STEP_MS <= target_ms:
		step()


## Un paso fijo de simulación.
func step() -> void:
	var rolled := clock.commit_step()
	if rolled:
		_on_new_day()
	var dt := SimulationClock.STEP_MS / 1000.0
	_cruise = config.cruise_speed_mps()
	_lookahead = _cruise * _cruise / (2.0 * config.deceleration_mps2) + SIGNAL_LOOKAHEAD_MARGIN_M
	for unit in fleet.units:
		_update_unit(unit, dt)
	_dispatch_due_departures()
	for l in listeners:
		l.on_step(self)


## Retiene un tren en viaje durante `seconds` (incidencia): frena hasta
## detenerse y no reanuda la marcha ni sale de la estación hasta que pasa
## el tiempo. Los trenes que le siguen se detienen ante las señales.
## Devuelve false si el tren no existe o no está en viaje.
func hold_unit(unit_id: String, seconds: float) -> bool:
	var unit := fleet.get_unit(unit_id)
	if unit == null or not unit.is_in_trip() or seconds <= 0.0:
		return false
	unit.incident_remaining_s = maxf(unit.incident_remaining_s, seconds)
	return true


# --- Consultas para la interfaz --------------------------------------------

## Unidades necesarias para cubrir el intervalo configurado sin salidas
## perdidas: una unidad que sale de una terminal vuelve a estar disponible
## en la otra tras ceil((T + R) / h) intervalos (T = viaje de ese sentido,
## R = regulación); el ciclo completo suma los dos sentidos.
func required_units() -> int:
	return required_units_for(one_way_time_s(LineTrack.FORWARD), one_way_time_s(LineTrack.BACKWARD), config)


static func required_units_for(forward_s: float, backward_s: float, cfg: OperationsConfig) -> int:
	var h := float(cfg.headway_s)
	return int(ceil((forward_s + cfg.terminal_layover_s) / h)) + int(ceil((backward_s + cfg.terminal_layover_s) / h))


## Duración de un viaje completo entre terminales en `direction` (s),
## calculada con el mismo integrador, límites y paso que la simulación (sin
## otros trenes). Sin argumento: promedio de ambos sentidos.
func one_way_time_s(direction: int = 0) -> float:
	if direction == 0:
		return (one_way_time_s(LineTrack.FORWARD) + one_way_time_s(LineTrack.BACKWARD)) * 0.5
	if not _one_way_time_s.has(direction):
		_one_way_time_s[direction] = measure_one_way_time_s(rail.running(direction), config)
	return _one_way_time_s[direction]


## Velocidad comercial media de ambos sentidos (km/h).
func commercial_speed_kmh() -> float:
	return commercial_speed_for(rail, one_way_time_s(LineTrack.FORWARD), one_way_time_s(LineTrack.BACKWARD))


static func commercial_speed_for(p_rail: RailLine, forward_s: float, backward_s: float) -> float:
	return (p_rail.length_m(LineTrack.FORWARD) + p_rail.length_m(LineTrack.BACKWARD)) / (forward_s + backward_s) * 3.6


func is_fleet_sufficient() -> bool:
	return config.fleet_size >= required_units()


## Intervalo medio observado entre salidas consecutivas desde terminal (s),
## promediando ambos sentidos. -1 si aún no hay dos salidas en un sentido.
func average_observed_interval_s() -> float:
	var total := 0.0
	var count := 0
	for direction: int in _departure_log:
		var log: PackedInt64Array = _departure_log[direction]
		for i in range(1, log.size()):
			total += (log[i] - log[i - 1]) / 1000.0
			count += 1
	return total / count if count > 0 else -1.0


func scheduled_departures_count() -> int:
	return departures.size()


## Salidas cuya hora ya llegó y esperan señal en terminal.
func pending_departures_count() -> int:
	return _pending.size()


func is_service_hours() -> bool:
	return clock.time_ms >= config.service_start_ms and clock.time_ms <= config.service_end_ms


## Tiempo estimado (s) hasta la siguiente estación sin otros trenes por
## delante (incluye la permanencia restante); -1 si no está en viaje.
func eta_to_next_station_s(unit: TrainUnit) -> float:
	if not unit.is_in_trip():
		return -1.0
	var key := "%s@%d" % [unit.id, clock.time_ms]
	if _eta_cache.has(key):
		return _eta_cache[key]
	var rt := rail.running(unit.direction)
	var target := unit.next_station_index if unit.state == TrainUnit.State.RUNNING else unit.station_index + unit.direction
	var wait := unit.dwell_remaining_s if unit.state == TrainUnit.State.DWELLING else 0.0
	wait = maxf(wait, unit.incident_remaining_s)
	var x := rt.x_of(unit.chainage_m)
	var t := wait + _run_time_s(rt, config, x, unit.speed_mps, rt.stop_x[target], config.train_length_m(unit.cars))
	_eta_cache.clear()
	_eta_cache[key] = t
	return t


## Estación anterior (la última dejada atrás) y próxima de una unidad, como
## índices (-1 si no aplica).
func neighbour_stations(unit: TrainUnit) -> Vector2i:
	match unit.state:
		TrainUnit.State.RUNNING:
			return Vector2i(unit.station_index, unit.next_station_index)
		TrainUnit.State.DWELLING:
			return Vector2i(unit.station_index - unit.direction, unit.station_index + unit.direction)
	return Vector2i(-1, -1)


## Ocupación actual de los cantones de `direction`: por cantón, el
## identificador del tren que lo ocupa o reserva, o "".
func block_occupancy(direction: int) -> PackedStringArray:
	var out := PackedStringArray()
	var occ: Array = _occupancy.get(direction, [])
	for b: int in occ:
		out.append(fleet.units[b].id if b != _FREE else "")
	return out


# --- Lógica interna ---------------------------------------------------------

func _start_service_day() -> void:
	departures = ServiceSchedule.build(rail.line_id, rail, config)
	_next_departure = 0
	_pending.clear()
	_delayed_trips.clear()
	departures_done = 0
	departures_missed = 0
	departures_delayed = 0
	events.clear()
	_eta_cache.clear()
	for direction: int in _departure_log:
		_departure_log[direction] = PackedInt64Array()
	# Salidas cuya hora ya pasó al empezar el día no se recuperan.
	while _next_departure < departures.size() and departures[_next_departure].time_ms < clock.time_ms:
		_next_departure += 1
	_rebuild_occupancy()


func _on_new_day() -> void:
	# Maniobras nocturnas no simuladas: si la flota está en terminales se
	# redistribuye como al inicio del día.
	if fleet.all_in_terminals():
		fleet.create_units(rail.line_id, config)
		_reindex()
	_start_service_day()
	for l in listeners:
		l.on_new_day(self)


func _dispatch_due_departures() -> void:
	while _next_departure < departures.size() and departures[_next_departure].time_ms <= clock.time_ms:
		_pending.append(departures[_next_departure])
		_next_departure += 1
	if _pending.is_empty():
		return
	var waiting: Array[ServiceSchedule.Departure] = []
	var blocked := {}  # sentido -> true: las salidas de un sentido no se adelantan
	for dep in _pending:
		if blocked.has(dep.direction):
			waiting.append(dep)
			continue
		var unit := fleet.take_available(dep.origin_index, dep.direction)
		if unit == null:
			departures_missed += 1
			_log(EVENT_MISSED, "", dep.origin_index, dep.direction)
			continue
		var occ: Array = _occupancy[dep.direction]
		if occ[0] != _FREE:
			blocked[dep.direction] = true
			waiting.append(dep)
			if not _delayed_trips.has(dep.trip_id):
				_delayed_trips[dep.trip_id] = true
				departures_delayed += 1
				_log(EVENT_DEPARTURE_HELD, unit.id, dep.origin_index, dep.direction)
			continue
		_start_trip(unit, dep)
	_pending = waiting


func _start_trip(unit: TrainUnit, dep: ServiceSchedule.Departure) -> void:
	var rt := rail.running(dep.direction)
	unit.state = TrainUnit.State.RUNNING
	unit.trip_id = dep.trip_id
	unit.origin_station_id = rail.station_ids[dep.origin_index]
	unit.destination_station_id = rail.station_ids[rail.destination_index(dep.direction)]
	unit.next_station_index = dep.origin_index + dep.direction
	unit.origin_platform = unit.platform
	unit.platform = -1
	unit.track_index = rt.track_index
	# El cambio desde el andén de la otra vía se resuelve en la terminal.
	unit.chainage_m = rt.chainage_of(0.0)
	unit.previous_chainage_m = unit.chainage_m
	unit.speed_mps = 0.0
	unit.held_at_signal = false
	departures_done += 1
	# Los arrays empaquetados se copian por valor: se reasigna tras añadir.
	var log: PackedInt64Array = _departure_log[dep.direction]
	log.append(clock.time_ms)
	_departure_log[dep.direction] = log
	_mark(unit)
	_log(EVENT_DEPARTURE, unit.id, dep.origin_index, dep.direction)
	for l in listeners:
		l.on_trip_start(self, _unit_index[unit.id], unit)


func _update_unit(unit: TrainUnit, dt: float) -> void:
	unit.previous_chainage_m = unit.chainage_m
	if unit.incident_remaining_s > 0.0:
		unit.incident_remaining_s = maxf(unit.incident_remaining_s - dt, 0.0)
		if unit.incident_remaining_s <= 1e-6:
			unit.incident_remaining_s = 0.0
	match unit.state:
		TrainUnit.State.LAYOVER:
			unit.layover_remaining_s -= dt
			if unit.layover_remaining_s <= 1e-6:
				unit.layover_remaining_s = 0.0
				unit.state = TrainUnit.State.AVAILABLE
				unit.available_since_ms = clock.time_ms
		TrainUnit.State.DWELLING:
			unit.dwell_remaining_s = maxf(unit.dwell_remaining_s - dt, 0.0)
			if unit.dwell_remaining_s <= 1e-6 and unit.incident_remaining_s <= 0.0:
				unit.dwell_remaining_s = 0.0
				unit.state = TrainUnit.State.RUNNING
				unit.next_station_index = unit.station_index + unit.direction
				_log(EVENT_STATION_DEPARTURE, unit.id, unit.station_index, unit.direction)
				for l in listeners:
					l.on_station_departure(self, _unit_index[unit.id], unit)
		TrainUnit.State.RUNNING:
			_move(unit, dt)


func _move(unit: TrainUnit, dt: float) -> void:
	var rt := rail.running(unit.direction)
	var x := rt.x_of(unit.chainage_m)
	var rear := maxf(x - config.train_length_m(unit.cars), 0.0)
	var stop_x := rt.stop_x[unit.next_station_index]
	var authority := _authority_x(unit, rt, x, stop_x)
	var end_x := minf(stop_x, authority)
	unit.speed_limit_mps = rt.profile.min_limit(rear, x)
	var cap := minf(_cruise, unit.speed_limit_mps)
	if unit.incident_remaining_s > 0.0:
		cap = 0.0
	var s := TrainMotion.step_constrained(end_x - x, unit.speed_mps, dt, cap, config.acceleration_mps2,
		config.deceleration_mps2, rt.profile.targets_ahead(x, _lookahead))
	x += s.distance_m
	unit.speed_mps = s.speed_mps
	unit.chainage_m = rt.chainage_of(x)
	_advance_blocks(unit, rt, x)
	if not s.arrived:
		unit.held_at_signal = false
		return
	unit.speed_mps = 0.0
	if authority < stop_x - TrainMotion.ARRIVAL_EPSILON_M:
		# Detenido ante una señal en rojo.
		unit.chainage_m = rt.chainage_of(end_x)
		if not unit.held_at_signal:
			unit.held_at_signal = true
			_log(EVENT_SIGNAL_STOP, unit.id, unit.next_station_index, unit.direction)
		return
	unit.held_at_signal = false
	unit.chainage_m = rt.track.station_chainage[unit.next_station_index]  # exacto, sin redondeo de x
	unit.station_index = unit.next_station_index
	unit.next_station_index = -1
	_log(EVENT_ARRIVAL, unit.id, unit.station_index, unit.direction)
	for l in listeners:
		l.on_station_arrival(self, _unit_index[unit.id], unit)
	if unit.station_index == rail.destination_index(unit.direction):
		_release_blocks(unit)
		_arrive_at_terminal(unit)
	else:
		unit.state = TrainUnit.State.DWELLING
		unit.dwell_remaining_s = config.dwell_time_s


## Fin del viaje: el tren queda en su andén, en regulación, y cambia de sentido.
func _arrive_at_terminal(unit: TrainUnit) -> void:
	var t := unit.station_index
	var platform := unit.reserved_platform if unit.reserved_platform >= 0 else unit.track_index
	unit.platform = platform
	unit.reserved_platform = -1
	unit.origin_platform = -1
	unit.track_index = platform
	unit.chainage_m = rail.platform_chainage(t, platform)
	unit.speed_limit_mps = INF
	unit.trips_completed += 1
	unit.direction = -unit.direction
	unit.state = TrainUnit.State.LAYOVER
	unit.layover_remaining_s = config.terminal_layover_s
	_log(EVENT_TRIP_END, unit.id, t, unit.direction)
	unit.trip_id = ""


## Punto (x) hasta el que el tren puede avanzar según las señales: la señal
## del primer cantón ocupado por delante (menos el margen de parada), la
## entrada a la terminal si no hay andén, o su próxima parada. Las señales
## más allá de la distancia de frenado no limitan todavía.
func _authority_x(unit: TrainUnit, rt: RunningTrack, x: float, stop_x: float) -> float:
	var occ: Array = _occupancy[unit.direction]
	var me: int = _unit_index[unit.id]
	var horizon := x + _lookahead
	var to_terminal := unit.next_station_index == rail.destination_index(unit.direction)
	var n := rt.block_count()
	var k := rt.block_at(x)
	if to_terminal and rt.is_last_block(k) and unit.reserved_platform < 0 and not _reserve_platform(unit):
		return x
	for j in range(k + 1, n):
		var signal_pos := rt.block_start(j)
		if signal_pos > stop_x:
			break
		var red_stop := maxf(signal_pos - RunningTrack.SIGNAL_OFFSET_M, x)
		if signal_pos > horizon:
			return red_stop
		if occ[j] != _FREE and occ[j] != me:
			return red_stop
		if to_terminal and rt.is_last_block(j) and unit.reserved_platform < 0 and not _reserve_platform(unit):
			return red_stop
	return stop_x


## Reserva un andén en la terminal de destino: primero un andén libre (el
## de la propia vía antes que el de la otra); si no hay, envía a cochera un
## tren listo (el que quedó disponible más tarde) para liberar el suyo. El
## andén de la otra vía sólo se usa si el primer cantón de salida de esa vía
## está libre, porque el cruce lo atraviesa. false si no es posible.
func _reserve_platform(unit: TrainUnit) -> bool:
	var t := rail.destination_index(unit.direction)
	var own := rail.track_index_for(unit.direction)
	var chosen := -1
	var to_stable: TrainUnit = null
	for p: int in [own, 1 - own]:
		if fleet.platform_user(t, p) == null and (p == own or _departure_block_free(unit)):
			chosen = p
			break
	if chosen < 0:
		for p: int in [own, 1 - own]:
			var user := fleet.platform_user(t, p)
			if user == null or user.state != TrainUnit.State.AVAILABLE or (p != own and not _departure_block_free(unit)):
				continue
			if to_stable == null or user.available_since_ms > to_stable.available_since_ms or \
					(user.available_since_ms == to_stable.available_since_ms and user.id > to_stable.id):
				to_stable = user
				chosen = p
	if chosen < 0:
		return false
	if to_stable != null:
		to_stable.platform = -1
		_log(EVENT_STABLED, to_stable.id, t, to_stable.direction)
	unit.reserved_platform = chosen
	if chosen != own:
		_mark(unit)
	return true


## Primer cantón de salida de la terminal de destino de `unit` libre (el
## cruce hacia el andén de la otra vía lo atraviesa).
func _departure_block_free(unit: TrainUnit) -> bool:
	var occ: Array = _occupancy[-unit.direction]
	return occ[0] == _FREE or occ[0] == _unit_index[unit.id]


func _reindex() -> void:
	_unit_index.clear()
	for i in fleet.units.size():
		_unit_index[fleet.units[i].id] = i


func _rebuild_occupancy() -> void:
	for direction in [LineTrack.FORWARD, LineTrack.BACKWARD]:
		var n := rail.running(direction).block_count()
		var occ: Array = _occupancy.get(direction, [])
		if occ.size() != n:
			occ.resize(n)
			_occupancy[direction] = occ
		occ.fill(_FREE)
	for u in fleet.units:
		if u.is_in_trip():
			_mark(u)


## Marca los cantones que ocupa un tren en viaje (de la cola al frente) y,
## si entra cruzando a la otra vía, el primer cantón de salida de esa vía.
func _mark(unit: TrainUnit) -> void:
	var rt := rail.running(unit.direction)
	var me: int = _unit_index[unit.id]
	var x := rt.x_of(unit.chainage_m)
	var span := rt.blocks_between(x - config.train_length_m(unit.cars), x)
	unit.rear_block = span.x
	unit.front_block = span.y
	var occ: Array = _occupancy[unit.direction]
	for b in range(span.x, span.y + 1):
		_claim(occ, b, me)
	if unit.reserved_platform >= 0 and unit.reserved_platform != rt.track_index:
		_claim(_occupancy[-unit.direction], 0, me)


## Tras avanzar hasta `x`: ocupa los cantones en los que entra el frente y
## libera los que deja la cola (el avance es siempre hacia delante).
func _advance_blocks(unit: TrainUnit, rt: RunningTrack, x: float) -> void:
	var occ: Array = _occupancy[unit.direction]
	var me: int = _unit_index[unit.id]
	var n := rt.block_count()
	while unit.front_block + 1 < n and rt.signal_x[unit.front_block + 1] <= x:
		unit.front_block += 1
		_claim(occ, unit.front_block, me)
	var rear := x - config.train_length_m(unit.cars)
	while unit.rear_block < unit.front_block and rt.signal_x[unit.rear_block + 1] <= rear:
		if occ[unit.rear_block] == me:
			occ[unit.rear_block] = _FREE
		unit.rear_block += 1


## Libera los cantones de un tren que termina su viaje (y la reserva del
## cruce hacia el andén de la otra vía).
func _release_blocks(unit: TrainUnit) -> void:
	var me: int = _unit_index[unit.id]
	for direction: int in _occupancy:
		var occ: Array = _occupancy[direction]
		for b in occ.size():
			if occ[b] == me:
				occ[b] = _FREE


func _claim(occ: Array, block: int, me: int) -> void:
	if occ[block] != _FREE and occ[block] != me:
		block_conflicts += 1
	occ[block] = me


func _log(kind: String, unit_id: String, station_index: int, direction: int) -> void:
	if record_events:
		events.append({"time_ms": clock.time_ms, "kind": kind, "unit": unit_id, "station": station_index, "direction": direction})


## Simula en seco un viaje completo por `rt` con el mismo integrador, paso y
## límites de velocidad (sin otros trenes ni señales en rojo).
static func measure_one_way_time_s(rt: RunningTrack, cfg: OperationsConfig) -> float:
	var order := rt.station_order()
	var total := 0.0
	# La longitud del tren sólo alarga las restricciones; se usa la del tren
	# más largo de la flota para no subestimar el viaje.
	var length := cfg.train_length_m(_longest_train_cars(cfg))
	for k in range(1, order.size()):
		var x := rt.stop_x[order[k - 1]]
		total += _run_time_s(rt, cfg, x, 0.0, rt.stop_x[order[k]], length)
		if k < order.size() - 1:
			total += cfg.dwell_time_s
	return total


static func _longest_train_cars(cfg: OperationsConfig) -> int:
	var cars := cfg.cars_per_train()
	return cars[-1] if not cars.is_empty() else 1


## Tiempo (s) para ir de `x` a `stop_x` desde `speed`, sin señales en rojo.
static func _run_time_s(rt: RunningTrack, cfg: OperationsConfig, x: float, speed: float, stop_x: float, train_length: float) -> float:
	var dt := SimulationClock.STEP_MS / 1000.0
	var cruise := cfg.cruise_speed_mps()
	var horizon := cruise * cruise / (2.0 * cfg.deceleration_mps2) + SIGNAL_LOOKAHEAD_MARGIN_M
	var t := 0.0
	var v := speed
	var guard := 0
	while guard < 200000:
		guard += 1
		var cap := minf(cruise, rt.profile.min_limit(maxf(x - train_length, 0.0), x))
		var s := TrainMotion.step_constrained(stop_x - x, v, dt, cap, cfg.acceleration_mps2, cfg.deceleration_mps2,
			rt.profile.targets_ahead(x, horizon))
		t += dt
		x += s.distance_m
		v = s.speed_mps
		if s.arrived:
			break
	return t
