class_name OperationsConfig
extends RefCounted
## Parámetros operativos de una línea. Los valores predeterminados proceden
## de data/operations/*.json y, opcionalmente, de los ajustes guardados por
## el jugador.
##
## La flota se define por composición: cuántos trenes hay de cada número de
## vagones (p. ej. 10 trenes de 2 vagones y 6 de 3).
##
## La infraestructura de operación (vía de cada sentido, límites de velocidad
## y cantones de bloqueo) también se ajusta aquí: ver docs/OPERATIONS.md.

const SCHEMA_VERSION := 4

## Claves numéricas y sus límites [mínimo, máximo] de validación.
const NUMERIC_LIMITS := {
	"headway_s": [60, 3600],
	"max_speed_kmh": [10, 120],
	"operating_speed_kmh": [5, 120],
	"acceleration_mps2": [0.1, 2.0],
	"deceleration_mps2": [0.1, 2.0],
	"dwell_time_s": [0, 300],
	"terminal_layover_s": [0, 1800],
	"max_cars_per_train": [1, 10],
	"car_length_m": [5, 60],
	"lateral_acceleration_mps2": [0.3, 1.5],
	"max_block_length_m": [100, 5000],
}
const INTEGER_KEYS := ["headway_s", "dwell_time_s", "terminal_layover_s", "max_cars_per_train", "max_block_length_m"]
## Vía por la que circulan los trenes, mirando en su sentido de marcha.
const RUNNING_SIDE_KEY := "running_side"
const RUNNING_SIDES := ["derecha", "izquierda"]
## Límites de velocidad por tramo entre dos estaciones: [{from, to, max_speed_kmh}].
const SECTION_LIMITS_KEY := "section_speed_limits"
const SECTION_LIMIT_KMH := [5, 120]
const CLOCK_KEYS := ["service_start", "service_end"]
const COMPOSITION_KEY := "fleet_composition"
## Límites del total de trenes de la flota.
const FLEET_LIMITS := [1, 60]

var line_id: String
## Tipo de unidad (vagón) de la flota: fija su capacidad
## (data/fleet/vehicle_types.json).
var vehicle_type_id: String = ""
var start_date: String
var day_start_ms: int
var service_start_ms: int
var service_end_ms: int
var headway_s: int
var max_speed_kmh: float
var operating_speed_kmh: float
var acceleration_mps2: float
var deceleration_mps2: float
var dwell_time_s: int
var terminal_layover_s: int
var max_cars_per_train: int
var car_length_m: float
## Número de vagones -> número de trenes con esa composición (sin ceros).
var trains_by_cars: Dictionary = {}
## Total de trenes de la flota (derivado de la composición).
var fleet_size: int = 0
## "derecha" o "izquierda": lado de la doble vía por el que circula cada
## sentido, mirando en su sentido de marcha.
var running_side: String = "derecha"
## Aceleración lateral admisible en curva (m/s²): fija el límite de
## velocidad de cada curva, v = √(a·R).
var lateral_acceleration_mps2: float = 0.8
## Longitud máxima de un cantón de bloqueo (m).
var max_block_length_m: int = 500
## Límites de velocidad por tramo: [{from, to, max_speed_kmh}] con
## identificadores de estación; se aplican en ambas vías.
var section_speed_limits: Array = []


func headway_ms() -> int:
	return headway_s * SimTime.MS_PER_SECOND


## Velocidad de crucero efectiva (m/s): la operativa, limitada por la máxima.
func cruise_speed_mps() -> float:
	return minf(operating_speed_kmh, max_speed_kmh) / 3.6


func total_cars() -> int:
	var n := 0
	for cars: int in trains_by_cars:
		n += cars * int(trains_by_cars[cars])
	return n


## Vagones de cada tren de la flota, en orden de creación (de menos a más
## vagones). Su tamaño es `fleet_size`.
func cars_per_train() -> PackedInt32Array:
	var out := PackedInt32Array()
	var keys := trains_by_cars.keys()
	keys.sort()
	for cars: int in keys:
		for i in int(trains_by_cars[cars]):
			out.append(cars)
	return out


func train_length_m(cars: int) -> float:
	return cars * car_length_m


func duplicate_config() -> OperationsConfig:
	var c := OperationsConfig.new()
	c.apply_values(to_values())
	c.line_id = line_id
	c.vehicle_type_id = vehicle_type_id
	c.start_date = start_date
	c.day_start_ms = day_start_ms
	return c


## Composición en formato serializable: [{"cars": n, "trains": m}, ...]
## ordenada por número de vagones.
static func composition(by_cars: Dictionary) -> Array:
	var keys := by_cars.keys()
	keys.sort()
	var out := []
	for cars: Variant in keys:
		if int(by_cars[cars]) > 0:
			out.append({"cars": int(cars), "trains": int(by_cars[cars])})
	return out


## Valores editables en formato serializable (horas como "HH:MM").
func to_values() -> Dictionary:
	return {
		"service_start": SimTime.format_hm(service_start_ms),
		"service_end": SimTime.format_hm(service_end_ms),
		"headway_s": headway_s,
		COMPOSITION_KEY: composition(trains_by_cars),
		"max_speed_kmh": max_speed_kmh,
		"operating_speed_kmh": operating_speed_kmh,
		"acceleration_mps2": acceleration_mps2,
		"deceleration_mps2": deceleration_mps2,
		"dwell_time_s": dwell_time_s,
		"terminal_layover_s": terminal_layover_s,
		"max_cars_per_train": max_cars_per_train,
		"car_length_m": car_length_m,
		RUNNING_SIDE_KEY: running_side,
		"lateral_acceleration_mps2": lateral_acceleration_mps2,
		"max_block_length_m": max_block_length_m,
		SECTION_LIMITS_KEY: section_speed_limits.duplicate(true),
	}


## Aplica valores ya validados con validate_values().
func apply_values(values: Dictionary) -> void:
	service_start_ms = SimTime.parse_clock(values["service_start"])
	service_end_ms = SimTime.parse_clock(values["service_end"])
	headway_s = int(values["headway_s"])
	max_speed_kmh = float(values["max_speed_kmh"])
	operating_speed_kmh = float(values["operating_speed_kmh"])
	acceleration_mps2 = float(values["acceleration_mps2"])
	deceleration_mps2 = float(values["deceleration_mps2"])
	dwell_time_s = int(values["dwell_time_s"])
	terminal_layover_s = int(values["terminal_layover_s"])
	max_cars_per_train = int(values["max_cars_per_train"])
	car_length_m = float(values["car_length_m"])
	running_side = values[RUNNING_SIDE_KEY]
	lateral_acceleration_mps2 = float(values["lateral_acceleration_mps2"])
	max_block_length_m = int(values["max_block_length_m"])
	section_speed_limits = []
	for entry: Dictionary in values[SECTION_LIMITS_KEY]:
		section_speed_limits.append({"from": entry["from"], "to": entry["to"], "max_speed_kmh": float(entry["max_speed_kmh"])})
	trains_by_cars = {}
	fleet_size = 0
	for entry: Dictionary in values[COMPOSITION_KEY]:
		var trains := int(entry["trains"])
		if trains > 0:
			trains_by_cars[int(entry["cars"])] = trains
			fleet_size += trains


## Valida un conjunto completo de valores editables. Devuelve los errores.
static func validate_values(values: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	for key in CLOCK_KEYS:
		if typeof(values.get(key)) != TYPE_STRING or SimTime.parse_clock(values[key]) < 0:
			errors.append("'%s' debe ser una hora HH:MM válida" % key)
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
	if not RUNNING_SIDES.has(values.get(RUNNING_SIDE_KEY)):
		errors.append("'%s' debe ser uno de: %s" % [RUNNING_SIDE_KEY, ", ".join(RUNNING_SIDES)])
	errors.append_array(_validate_section_limits(values.get(SECTION_LIMITS_KEY)))
	if errors.is_empty():
		errors.append_array(_validate_composition(values.get(COMPOSITION_KEY), int(values["max_cars_per_train"])))
	if errors.is_empty():
		if SimTime.parse_clock(values["service_end"]) <= SimTime.parse_clock(values["service_start"]):
			errors.append("El fin del servicio debe ser posterior al inicio")
		if float(values["operating_speed_kmh"]) > float(values["max_speed_kmh"]):
			errors.append("La velocidad operativa no puede superar la velocidad máxima")
	return errors


static func _validate_composition(comp: Variant, max_cars: int) -> PackedStringArray:
	var errors := PackedStringArray()
	if typeof(comp) != TYPE_ARRAY:
		errors.append("'%s' debe ser una lista de {cars, trains}" % COMPOSITION_KEY)
		return errors
	var seen := {}
	var total := 0
	for i in (comp as Array).size():
		var entry: Variant = comp[i]
		var ctx := "%s[%d]" % [COMPOSITION_KEY, i]
		if typeof(entry) != TYPE_DICTIONARY:
			errors.append("%s debe ser un objeto {cars, trains}" % ctx)
			continue
		var cars: Variant = entry.get("cars")
		var trains: Variant = entry.get("trains")
		if not ValidationHelpers.is_integer(cars) or int(cars) < 1 or int(cars) > max_cars:
			errors.append("%s: los vagones por tren deben ser un entero entre 1 y %d" % [ctx, max_cars])
			continue
		if not ValidationHelpers.is_integer(trains) or int(trains) < 0:
			errors.append("%s: el número de trenes debe ser un entero ≥ 0" % ctx)
			continue
		if seen.has(int(cars)):
			errors.append("%s: composición de %d vagones repetida" % [ctx, int(cars)])
		seen[int(cars)] = true
		total += int(trains)
	if errors.is_empty() and (total < FLEET_LIMITS[0] or total > FLEET_LIMITS[1]):
		errors.append("La flota debe tener entre %d y %d trenes (hay %d)" % [FLEET_LIMITS[0], FLEET_LIMITS[1], total])
	return errors


static func _validate_section_limits(limits: Variant) -> PackedStringArray:
	var errors := PackedStringArray()
	if typeof(limits) != TYPE_ARRAY:
		errors.append("'%s' debe ser una lista de {from, to, max_speed_kmh}" % SECTION_LIMITS_KEY)
		return errors
	for i in (limits as Array).size():
		var entry: Variant = limits[i]
		var ctx := "%s[%d]" % [SECTION_LIMITS_KEY, i]
		if typeof(entry) != TYPE_DICTIONARY:
			errors.append("%s debe ser un objeto {from, to, max_speed_kmh}" % ctx)
			continue
		var from: Variant = entry.get("from")
		var to: Variant = entry.get("to")
		if typeof(from) != TYPE_STRING or typeof(to) != TYPE_STRING or (from as String).is_empty() or (to as String).is_empty():
			errors.append("%s: 'from' y 'to' deben ser identificadores de estación" % ctx)
		elif from == to:
			errors.append("%s: el tramo debe unir dos estaciones distintas" % ctx)
		var v: Variant = entry.get("max_speed_kmh")
		if not ValidationHelpers.is_number(v) or float(v) < SECTION_LIMIT_KMH[0] or float(v) > SECTION_LIMIT_KMH[1]:
			errors.append("%s: 'max_speed_kmh' debe estar entre %d y %d" % [ctx, SECTION_LIMIT_KMH[0], SECTION_LIMIT_KMH[1]])
	return errors


## Valida el documento JSON completo (estructura + valores).
static func validate_document(doc: Variant) -> PackedStringArray:
	var errors := PackedStringArray()
	var ctx := "Configuración operativa"
	if typeof(doc) != TYPE_DICTIONARY:
		errors.append("%s: el documento debe ser un objeto JSON" % ctx)
		return errors
	if ValidationHelpers.require_integer(doc, "schema_version", ctx, errors) and int(doc["schema_version"]) != SCHEMA_VERSION:
		errors.append("%s: schema_version no soportada (se espera %d)" % [ctx, SCHEMA_VERSION])
	ValidationHelpers.require_string(doc, "line_id", ctx, errors)
	ValidationHelpers.require_string(doc, "vehicle_type", ctx, errors)
	if ValidationHelpers.require_dict(doc, "clock", ctx, errors):
		var clock: Dictionary = doc["clock"]
		if typeof(clock.get("start_date")) != TYPE_STRING or not SimTime.is_valid_date(clock["start_date"]):
			errors.append("%s: clock.start_date debe ser AAAA-MM-DD" % ctx)
		if typeof(clock.get("day_start_time")) != TYPE_STRING or SimTime.parse_clock(clock["day_start_time"]) < 0:
			errors.append("%s: clock.day_start_time debe ser HH:MM:SS" % ctx)
	if not ValidationHelpers.require_dict(doc, "parameters", ctx, errors):
		return errors
	var params: Dictionary = doc["parameters"]
	for key in CLOCK_KEYS + NUMERIC_LIMITS.keys() + [COMPOSITION_KEY, RUNNING_SIDE_KEY, SECTION_LIMITS_KEY]:
		if not params.has(key):
			errors.append("%s: falta parameters.%s" % [ctx, key])
	if errors.is_empty():
		for e in validate_values(params):
			errors.append("%s: %s" % [ctx, e])
	return errors


## Construye la configuración a partir de un documento ya validado.
static func from_document(doc: Dictionary) -> OperationsConfig:
	var c := OperationsConfig.new()
	c.line_id = doc["line_id"]
	c.vehicle_type_id = doc["vehicle_type"]
	c.start_date = doc["clock"]["start_date"]
	c.day_start_ms = SimTime.parse_clock(doc["clock"]["day_start_time"])
	c.apply_values(doc["parameters"])
	return c
