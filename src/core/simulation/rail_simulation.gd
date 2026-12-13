class_name RailSimulation
extends RefCounted
## Simulación operativa de una línea ferroviaria bidireccional.
##
## Orquesta el reloj, la programación de salidas, la flota y el movimiento
## de los trenes por pasos fijos deterministas. No depende de nodos ni de la
## interfaz: la presentación sólo lee su estado (punto de integración con un
## futuro motor en Rust/GDExtension, que expondría esta misma API).

## Tipos de evento registrados (para pruebas y diagnósticos).
const EVENT_DEPARTURE := "salida_terminal"
const EVENT_ARRIVAL := "llegada"
const EVENT_STATION_DEPARTURE := "salida_estacion"
const EVENT_TRIP_END := "fin_viaje"
const EVENT_MISSED := "salida_no_cubierta"

var track: LineTrack
var config: OperationsConfig
var clock: SimulationClock
var fleet: FleetManager
var departures: Array[ServiceSchedule.Departure] = []
## Registro de eventos (sólo si `record_events` es true).
var record_events := false
var events: Array[Dictionary] = []

var departures_done := 0
var departures_missed := 0
var _next_departure := 0
## Horas reales de salida desde terminal por sentido (para intervalos).
var _departure_log := {LineTrack.FORWARD: PackedInt64Array(), LineTrack.BACKWARD: PackedInt64Array()}
var _one_way_time_s := -1.0


func _init(p_track: LineTrack, p_config: OperationsConfig) -> void:
	track = p_track
	config = p_config
	clock = SimulationClock.new(config.start_date, config.day_start_ms)
	fleet = FleetManager.new(track)
	reset_day()


## Reinicia el día: reloj a la hora de inicio, flota en terminales y
## programación recalculada. Conserva la fecha actual y el multiplicador.
func reset_day() -> void:
	var speed := clock.speed_multiplier
	clock.reset(clock.date, config.day_start_ms)
	clock.set_speed_multiplier(speed)
	fleet.create_units(track.line_id, config.fleet_size, config)
	_start_service_day()


## Sustituye la configuración (p. ej. desde la UI) y reinicia el día.
func apply_config(new_config: OperationsConfig) -> void:
	config = new_config
	_one_way_time_s = -1.0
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
	for unit in fleet.units:
		_update_unit(unit, dt)
	_dispatch_due_departures()


# --- Consultas para la interfaz --------------------------------------------

## Unidades necesarias para cubrir el intervalo configurado sin salidas
## perdidas: cada unidad tarda ceil((T + R) / h) intervalos en volver a
## estar disponible en cada terminal (T = viaje, R = regulación).
func required_units() -> int:
	return required_units_for(one_way_time_s(), config)


static func required_units_for(one_way_s: float, cfg: OperationsConfig) -> int:
	return 2 * int(ceil((one_way_s + cfg.terminal_layover_s) / float(cfg.headway_s)))


## Duración de un viaje completo entre terminales (s), calculada con el
## mismo integrador que la simulación (valor exacto del modelo).
func one_way_time_s() -> float:
	if _one_way_time_s < 0.0:
		_one_way_time_s = measure_one_way_time_s(track, config)
	return _one_way_time_s


func commercial_speed_kmh() -> float:
	return track.length_m / one_way_time_s() * 3.6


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


func is_service_hours() -> bool:
	return clock.time_ms >= config.service_start_ms and clock.time_ms <= config.service_end_ms


## Tiempo estimado (s) hasta la siguiente estación; -1 si no circula.
func eta_to_next_station_s(unit: TrainUnit) -> float:
	var cruise := config.cruise_speed_mps()
	match unit.state:
		TrainUnit.State.RUNNING:
			var d := absf(track.station_chainage[unit.next_station_index] - unit.chainage_m)
			return TrainMotion.time_to_stop(d, unit.speed_mps, cruise, config.acceleration_mps2, config.deceleration_mps2)
		TrainUnit.State.DWELLING:
			var nxt := unit.station_index + unit.direction
			var d := absf(track.station_chainage[nxt] - unit.chainage_m)
			return unit.dwell_remaining_s + TrainMotion.time_to_stop(d, 0.0, cruise, config.acceleration_mps2, config.deceleration_mps2)
	return -1.0


## Estación anterior (la última dejada atrás) y próxima de una unidad, como
## índices (-1 si no aplica).
func neighbour_stations(unit: TrainUnit) -> Vector2i:
	match unit.state:
		TrainUnit.State.RUNNING:
			return Vector2i(unit.station_index, unit.next_station_index)
		TrainUnit.State.DWELLING:
			return Vector2i(unit.station_index - unit.direction, unit.station_index + unit.direction)
	return Vector2i(-1, -1)


# --- Lógica interna ---------------------------------------------------------

func _start_service_day() -> void:
	departures = ServiceSchedule.build(track.line_id, track, config)
	_next_departure = 0
	departures_done = 0
	departures_missed = 0
	events.clear()
	for direction: int in _departure_log:
		_departure_log[direction] = PackedInt64Array()
	# Salidas cuya hora ya pasó al empezar el día no se recuperan.
	while _next_departure < departures.size() and departures[_next_departure].time_ms < clock.time_ms:
		_next_departure += 1


func _on_new_day() -> void:
	# Maniobras nocturnas no simuladas: si la flota está en terminales se
	# redistribuye como al inicio del día.
	if fleet.all_in_terminals():
		fleet.create_units(track.line_id, config.fleet_size, config)
	_start_service_day()


func _dispatch_due_departures() -> void:
	while _next_departure < departures.size() and departures[_next_departure].time_ms <= clock.time_ms:
		var dep := departures[_next_departure]
		_next_departure += 1
		var unit := fleet.take_available(dep.origin_index, dep.direction)
		if unit == null:
			departures_missed += 1
			_log(EVENT_MISSED, "", dep.origin_index, dep.direction)
			continue
		unit.state = TrainUnit.State.RUNNING
		unit.trip_id = dep.trip_id
		unit.origin_station_id = track.station_ids[dep.origin_index]
		unit.destination_station_id = track.station_ids[track.destination_index(dep.direction)]
		unit.next_station_index = dep.origin_index + dep.direction
		unit.speed_mps = 0.0
		departures_done += 1
		# Los arrays empaquetados se copian por valor: se reasigna tras añadir.
		var log: PackedInt64Array = _departure_log[dep.direction]
		log.append(clock.time_ms)
		_departure_log[dep.direction] = log
		_log(EVENT_DEPARTURE, unit.id, dep.origin_index, dep.direction)


func _update_unit(unit: TrainUnit, dt: float) -> void:
	unit.previous_chainage_m = unit.chainage_m
	match unit.state:
		TrainUnit.State.LAYOVER:
			unit.layover_remaining_s -= dt
			if unit.layover_remaining_s <= 1e-6:
				unit.layover_remaining_s = 0.0
				unit.state = TrainUnit.State.AVAILABLE
				unit.available_since_ms = clock.time_ms
		TrainUnit.State.DWELLING:
			unit.dwell_remaining_s -= dt
			if unit.dwell_remaining_s <= 1e-6:
				unit.dwell_remaining_s = 0.0
				unit.state = TrainUnit.State.RUNNING
				unit.next_station_index = unit.station_index + unit.direction
				_log(EVENT_STATION_DEPARTURE, unit.id, unit.station_index, unit.direction)
		TrainUnit.State.RUNNING:
			_move(unit, dt)


func _move(unit: TrainUnit, dt: float) -> void:
	var target := track.station_chainage[unit.next_station_index]
	var remaining := absf(target - unit.chainage_m)
	var s := TrainMotion.step(remaining, unit.speed_mps, dt, config.cruise_speed_mps(), config.acceleration_mps2, config.deceleration_mps2)
	unit.chainage_m += unit.direction * s.distance_m
	unit.speed_mps = s.speed_mps
	if not s.arrived:
		return
	unit.chainage_m = target
	unit.speed_mps = 0.0
	unit.station_index = unit.next_station_index
	unit.next_station_index = -1
	_log(EVENT_ARRIVAL, unit.id, unit.station_index, unit.direction)
	if unit.station_index == track.destination_index(unit.direction):
		# Fin del viaje: regulación y cambio de sentido.
		unit.trips_completed += 1
		unit.direction = -unit.direction
		unit.state = TrainUnit.State.LAYOVER
		unit.layover_remaining_s = config.terminal_layover_s
		_log(EVENT_TRIP_END, unit.id, unit.station_index, unit.direction)
		unit.trip_id = ""
	else:
		unit.state = TrainUnit.State.DWELLING
		unit.dwell_remaining_s = config.dwell_time_s


func _log(kind: String, unit_id: String, station_index: int, direction: int) -> void:
	if record_events:
		events.append({"time_ms": clock.time_ms, "kind": kind, "unit": unit_id, "station": station_index, "direction": direction})


## Simula en seco un viaje completo con el mismo integrador y paso.
static func measure_one_way_time_s(track: LineTrack, config: OperationsConfig) -> float:
	var dt := SimulationClock.STEP_MS / 1000.0
	var cruise := config.cruise_speed_mps()
	var total := 0.0
	for i in range(1, track.station_count()):
		var remaining := track.station_chainage[i] - track.station_chainage[i - 1]
		var speed := 0.0
		while true:
			var s := TrainMotion.step(remaining, speed, dt, cruise, config.acceleration_mps2, config.deceleration_mps2)
			total += dt
			remaining -= s.distance_m
			speed = s.speed_mps
			if s.arrived:
				break
		if i < track.station_count() - 1:
			total += config.dwell_time_s
	return total
