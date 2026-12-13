class_name SimulationClock
extends RefCounted
## Reloj de simulación independiente del reloj del sistema y de los FPS.
##
## El tiempo real transcurrido (multiplicado por la velocidad) se acumula y se
## convierte en un número entero de pasos fijos (`STEP_MS`). La simulación
## sólo avanza por pasos completos: el resultado depende del tiempo simulado,
## nunca de cómo se reparta en fotogramas. El resto del acumulador sirve a la
## presentación para interpolar posiciones (`interpolation_alpha`).

## Paso fijo de la simulación (ms de tiempo simulado).
const STEP_MS := 100
## Multiplicadores de velocidad disponibles.
const SPEED_MULTIPLIERS: Array[int] = [1, 2, 5, 10, 30]
## Límite de pasos por llamada (evita la "espiral de la muerte" tras un bloqueo).
const MAX_STEPS_PER_ADVANCE := 3000

var date: String
## Hora simulada, ms desde la medianoche del día `date`.
var time_ms: int = 0
var running := false
var speed_multiplier: int = 1
## Número de días transcurridos desde el inicio (0 el primer día).
var day_index := 0
var _accumulator_us: int = 0


func _init(p_date: String, p_time_ms: int) -> void:
	date = p_date
	time_ms = p_time_ms


func start() -> void:
	running = true


func pause() -> void:
	running = false


func toggle() -> void:
	running = not running


## Devuelve false si el multiplicador no está permitido.
func set_speed_multiplier(multiplier: int) -> bool:
	if not SPEED_MULTIPLIERS.has(multiplier):
		return false
	speed_multiplier = multiplier
	return true


func reset(p_date: String, p_time_ms: int) -> void:
	date = p_date
	time_ms = p_time_ms
	_accumulator_us = 0
	running = false
	day_index = 0


## Acumula tiempo real y devuelve cuántos pasos fijos deben ejecutarse.
## No avanza `time_ms`: lo hace `commit_step()` paso a paso.
func consume_real_time(real_delta_s: float) -> int:
	if not running or real_delta_s <= 0.0:
		return 0
	_accumulator_us += int(round(real_delta_s * speed_multiplier * 1_000_000.0))
	var steps := _accumulator_us / (STEP_MS * 1000)
	if steps > MAX_STEPS_PER_ADVANCE:
		steps = MAX_STEPS_PER_ADVANCE
		_accumulator_us = 0
	else:
		_accumulator_us -= steps * STEP_MS * 1000
	return steps


## Avanza el reloj un paso. Devuelve true si se cruzó la medianoche.
func commit_step() -> bool:
	time_ms += STEP_MS
	if time_ms >= SimTime.MS_PER_DAY:
		time_ms -= SimTime.MS_PER_DAY
		date = SimTime.add_days(date, 1)
		day_index += 1
		return true
	return false


## Fracción [0, 1) del siguiente paso ya transcurrida (para interpolar).
func interpolation_alpha() -> float:
	return clampf(float(_accumulator_us) / (STEP_MS * 1000.0), 0.0, 1.0)


func formatted_time() -> String:
	return SimTime.format_hms(time_ms)


func formatted_date() -> String:
	return SimTime.format_date(date)
