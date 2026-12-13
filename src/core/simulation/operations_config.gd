class_name OperationsConfig
extends RefCounted
## Parámetros operativos de una línea. Los valores proceden de
## data/operations/*.json (con su clasificación) y, opcionalmente, de los
## ajustes guardados por el jugador.

## Claves editables y sus límites [mínimo, máximo] de validación.
const NUMERIC_LIMITS := {
	"headway_s": [60, 3600],
	"fleet_size": [1, 60],
	"max_speed_kmh": [10, 120],
	"operating_speed_kmh": [5, 120],
	"acceleration_mps2": [0.1, 2.0],
	"deceleration_mps2": [0.1, 2.0],
	"dwell_time_s": [0, 300],
	"terminal_layover_s": [0, 1800],
	"train_length_m": [10, 200],
}
const INTEGER_KEYS := ["headway_s", "fleet_size", "dwell_time_s", "terminal_layover_s"]
const CLOCK_KEYS := ["service_start", "service_end"]
const CLASSIFICATIONS := ["oficial_verificado", "referencia_secundaria", "estimado"]

var line_id: String
var start_date: String
var day_start_ms: int
var service_start_ms: int
var service_end_ms: int
var headway_s: int
var fleet_size: int
var max_speed_kmh: float
var operating_speed_kmh: float
var acceleration_mps2: float
var deceleration_mps2: float
var dwell_time_s: int
var terminal_layover_s: int
var train_length_m: float
## clave -> {"classification": String, "note": String}
var provenance: Dictionary = {}


func headway_ms() -> int:
	return headway_s * SimTime.MS_PER_SECOND


## Velocidad de crucero efectiva (m/s): la operativa, limitada por la máxima.
func cruise_speed_mps() -> float:
	return minf(operating_speed_kmh, max_speed_kmh) / 3.6


func classification_of(key: String) -> String:
	return provenance.get(key, {}).get("classification", "estimado")


func duplicate_config() -> OperationsConfig:
	var c := OperationsConfig.new()
	c.apply_values(to_values())
	c.line_id = line_id
	c.start_date = start_date
	c.day_start_ms = day_start_ms
	c.provenance = provenance.duplicate(true)
	return c


## Valores editables en formato serializable (horas como "HH:MM").
func to_values() -> Dictionary:
	return {
		"service_start": SimTime.format_hm(service_start_ms),
		"service_end": SimTime.format_hm(service_end_ms),
		"headway_s": headway_s,
		"fleet_size": fleet_size,
		"max_speed_kmh": max_speed_kmh,
		"operating_speed_kmh": operating_speed_kmh,
		"acceleration_mps2": acceleration_mps2,
		"deceleration_mps2": deceleration_mps2,
		"dwell_time_s": dwell_time_s,
		"terminal_layover_s": terminal_layover_s,
		"train_length_m": train_length_m,
	}


## Aplica valores ya validados con validate_values().
func apply_values(values: Dictionary) -> void:
	service_start_ms = SimTime.parse_clock(values["service_start"])
	service_end_ms = SimTime.parse_clock(values["service_end"])
	headway_s = int(values["headway_s"])
	fleet_size = int(values["fleet_size"])
	max_speed_kmh = float(values["max_speed_kmh"])
	operating_speed_kmh = float(values["operating_speed_kmh"])
	acceleration_mps2 = float(values["acceleration_mps2"])
	deceleration_mps2 = float(values["deceleration_mps2"])
	dwell_time_s = int(values["dwell_time_s"])
	terminal_layover_s = int(values["terminal_layover_s"])
	train_length_m = float(values["train_length_m"])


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
	if errors.is_empty():
		if SimTime.parse_clock(values["service_end"]) <= SimTime.parse_clock(values["service_start"]):
			errors.append("El fin del servicio debe ser posterior al inicio")
		if float(values["operating_speed_kmh"]) > float(values["max_speed_kmh"]):
			errors.append("La velocidad operativa no puede superar la velocidad máxima")
	return errors


## Valida el documento JSON completo (estructura + valores + clasificaciones).
static func validate_document(doc: Variant) -> PackedStringArray:
	var errors := PackedStringArray()
	var ctx := "Configuración operativa"
	if typeof(doc) != TYPE_DICTIONARY:
		errors.append("%s: el documento debe ser un objeto JSON" % ctx)
		return errors
	if ValidationHelpers.require_integer(doc, "schema_version", ctx, errors) and int(doc["schema_version"]) != 1:
		errors.append("%s: schema_version no soportada" % ctx)
	ValidationHelpers.require_string(doc, "line_id", ctx, errors)
	if ValidationHelpers.require_dict(doc, "simulation", ctx, errors):
		var sim: Dictionary = doc["simulation"]
		if typeof(sim.get("start_date")) != TYPE_STRING or not SimTime.is_valid_date(sim["start_date"]):
			errors.append("%s: simulation.start_date debe ser AAAA-MM-DD" % ctx)
		if typeof(sim.get("day_start_time")) != TYPE_STRING or SimTime.parse_clock(sim["day_start_time"]) < 0:
			errors.append("%s: simulation.day_start_time debe ser HH:MM:SS" % ctx)
	if not ValidationHelpers.require_dict(doc, "parameters", ctx, errors):
		return errors
	var params: Dictionary = doc["parameters"]
	var values := {}
	for key in CLOCK_KEYS + NUMERIC_LIMITS.keys():
		var pctx := "%s: parameters.%s" % [ctx, key]
		if typeof(params.get(key)) != TYPE_DICTIONARY:
			errors.append("%s: falta o no es un objeto" % pctx)
			continue
		var p: Dictionary = params[key]
		if not p.has("value"):
			errors.append("%s: falta 'value'" % pctx)
			continue
		values[key] = p["value"]
		ValidationHelpers.require_enum(p, "classification", CLASSIFICATIONS, pctx, errors)
		ValidationHelpers.require_string(p, "note", pctx, errors)
	if errors.is_empty():
		errors.append_array(validate_values(values))
	return errors


## Construye la configuración a partir de un documento ya validado.
static func from_document(doc: Dictionary) -> OperationsConfig:
	var c := OperationsConfig.new()
	c.line_id = doc["line_id"]
	c.start_date = doc["simulation"]["start_date"]
	c.day_start_ms = SimTime.parse_clock(doc["simulation"]["day_start_time"])
	var values := {}
	for key: String in doc["parameters"]:
		var p: Dictionary = doc["parameters"][key]
		values[key] = p["value"]
		c.provenance[key] = {"classification": p.get("classification", "estimado"), "note": p.get("note", "")}
	c.apply_values(values)
	return c
