class_name DemandConfig
extends RefCounted
## Parámetros del modelo de pasajeros. Los predeterminados vienen del
## escenario de demanda (bloque "parameters") y el jugador puede cambiar
## semilla, intensidad, política de abordaje y espera máxima.

const BOARDING_POLICIES := ["fifo", "proporcional"]
const POLICY_FIFO := 0
const POLICY_PROPORTIONAL := 1
## Claves numéricas y sus límites [mínimo, máximo].
const NUMERIC_LIMITS := {
	"seed": [0, 2147483647],
	"intensity": [0.0, 5.0],
	"max_wait_s": [300, 14400],
	"generation_interval_s": [10, 900],
	"merge_window_s": [0, 600],
	"default_access_time_s": [0, 1800],
}
const INTEGER_KEYS := ["seed", "max_wait_s", "generation_interval_s", "merge_window_s", "default_access_time_s"]
## Claves que el jugador puede modificar (las demás, sólo en el JSON).
const PLAYER_KEYS := ["seed", "intensity", "boarding_policy", "max_wait_s"]

var rng_seed: int = 1
## Multiplicador de toda la demanda del escenario (1 = escenario base).
var intensity: float = 1.0
var boarding_policy: String = "fifo"
## Tiempo tras el cual un pasajero que espera abandona (no atendido).
var max_wait_s: int = 2700
## Cada cuánto se genera la demanda de cada estación (s).
var generation_interval_s: int = 60
## Las llegadas a un andén con el mismo destino se agrupan si llegan con
## menos de esta diferencia (s).
var merge_window_s: int = 60
var default_access_time_s: int = 90


static func from_values(values: Dictionary) -> DemandConfig:
	var c := DemandConfig.new()
	c.apply_values(values)
	return c


func to_values() -> Dictionary:
	return {
		"seed": rng_seed,
		"intensity": intensity,
		"boarding_policy": boarding_policy,
		"max_wait_s": max_wait_s,
		"generation_interval_s": generation_interval_s,
		"merge_window_s": merge_window_s,
		"default_access_time_s": default_access_time_s,
	}


## Aplica valores ya validados.
func apply_values(values: Dictionary) -> void:
	rng_seed = int(values["seed"])
	intensity = float(values["intensity"])
	boarding_policy = values["boarding_policy"]
	max_wait_s = int(values["max_wait_s"])
	generation_interval_s = int(values["generation_interval_s"])
	merge_window_s = int(values["merge_window_s"])
	default_access_time_s = int(values["default_access_time_s"])


func duplicate_config() -> DemandConfig:
	return DemandConfig.from_values(to_values())


func policy_index() -> int:
	return BOARDING_POLICIES.find(boarding_policy)


static func validate_values(values: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	for key: String in NUMERIC_LIMITS:
		var v: Variant = values.get(key)
		if not ValidationHelpers.is_number(v):
			errors.append("'%s' debe ser un número" % key)
			continue
		if INTEGER_KEYS.has(key) and not ValidationHelpers.is_integer(v):
			errors.append("'%s' debe ser un número entero" % key)
		var lim: Array = NUMERIC_LIMITS[key]
		if float(v) < lim[0] or float(v) > lim[1]:
			errors.append("'%s' = %s fuera de rango [%s, %s]" % [key, v, lim[0], lim[1]])
	if not BOARDING_POLICIES.has(values.get("boarding_policy")):
		errors.append("'boarding_policy' debe ser uno de: %s" % ", ".join(BOARDING_POLICIES))
	return errors
