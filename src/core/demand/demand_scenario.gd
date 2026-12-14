class_name DemandScenario
extends RefCounted
## Escenario de demanda (data/demand/*.json): franjas horarias, perfiles de
## día, perfiles y pesos de estación, modelo de distribución, relaciones
## origen-destino explícitas y niveles de servicio. Los datos viven fuera
## del código: cambiar la matriz OD no exige tocar el motor.

const SCHEMA_VERSION := 1
## Distribución temporal de los viajes dentro de una franja.
const DISTRIBUTIONS := ["uniforme", "creciente", "decreciente", "pico"]
const DIST_UNIFORM := 0
const DIST_RISING := 1
const DIST_FALLING := 2
const DIST_PEAK := 3
## gravitacional: la matriz se reparte con pesos de generación/atracción e
## impedancia (más las relaciones explícitas); explicito: sólo relaciones.
const MODELS := ["gravitacional", "explicito"]
const SHARE_TOLERANCE := 0.001
const MAX_DAILY_TRIPS := 5_000_000


class Band:
	extends RefCounted
	var id: String
	var name: String
	var start_ms: int
	var end_ms: int
	var distribution: int


class DayProfile:
	extends RefCounted
	var id: String
	var name: String
	var weekdays := PackedInt32Array()  # 1 = lunes … 7 = domingo
	var daily_trips: float
	var shares := PackedFloat64Array()  # por franja


class StationProfile:
	extends RefCounted
	var id: String
	var name: String
	var generation := PackedFloat64Array()  # multiplicador por franja
	var attraction := PackedFloat64Array()


class StationDemand:
	extends RefCounted
	var station_id: String
	var profile: int
	var generation: float
	var attraction: float
	var access_time_s: int


class Relation:
	extends RefCounted
	var from_id: String
	var to_id: String
	var trips: float
	var band: int
	var day_profile: String  # "" = todos los perfiles
	var distribution: int     # -1 = la de la franja


class Level:
	extends RefCounted
	var id: String
	var name: String
	var max_ratio: float  # INF en el último nivel


var id: String
var name: String
var status: String
var description: String
var lines := PackedStringArray()
var references: Array = []
## Parámetros predeterminados (los valida DemandConfig).
var parameters: Dictionary = {}
var bands: Array[Band] = []
var day_profiles: Array[DayProfile] = []
var station_profiles: Array[StationProfile] = []
var stations: Array[StationDemand] = []
var model: String
var trip_length_alpha: float
var trip_length_beta: float
var relations: Array[Relation] = []
var vehicle_levels: Array[Level] = []
var station_levels: Array[Level] = []


func band_index(band_id: String) -> int:
	for i in bands.size():
		if bands[i].id == band_id:
			return i
	return -1


## Franja que contiene `ms_of_day`.
func band_at(ms_of_day: int) -> int:
	for i in bands.size():
		if ms_of_day >= bands[i].start_ms and ms_of_day < bands[i].end_ms:
			return i
	return bands.size() - 1


## Perfil de día para un día de la semana (1 = lunes … 7 = domingo).
func day_profile_for_weekday(iso_weekday: int) -> int:
	for i in day_profiles.size():
		if day_profiles[i].weekdays.has(iso_weekday):
			return i
	return 0


func station_demand(station_id: String) -> StationDemand:
	for s in stations:
		if s.station_id == station_id:
			return s
	return null


## Fracción acumulada de los viajes de una franja en la posición relativa
## `x` ∈ [0, 1] según su distribución temporal.
static func distribution_cdf(distribution: int, x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	match distribution:
		DIST_RISING:
			return x * x
		DIST_FALLING:
			return 2.0 * x - x * x
		DIST_PEAK:
			return 2.0 * x * x if x <= 0.5 else 1.0 - 2.0 * (1.0 - x) * (1.0 - x)
	return x


## "HH:MM" con 24:00 admitido como fin del día. −1 si no es válido.
static func parse_band_time(text: Variant) -> int:
	if typeof(text) != TYPE_STRING:
		return -1
	if (text as String).strip_edges() == "24:00":
		return SimTime.MS_PER_DAY
	return SimTime.parse_clock(text)


# --- Validación --------------------------------------------------------------

static func validate_document(doc: Variant) -> PackedStringArray:
	var errors := PackedStringArray()
	var ctx := "Escenario de demanda"
	if typeof(doc) != TYPE_DICTIONARY:
		errors.append("%s: el documento debe ser un objeto JSON" % ctx)
		return errors
	if ValidationHelpers.require_integer(doc, "schema_version", ctx, errors) and int(doc["schema_version"]) != SCHEMA_VERSION:
		errors.append("%s: schema_version no soportada (se espera %d)" % [ctx, SCHEMA_VERSION])
	for key in ["id", "name", "status"]:
		ValidationHelpers.require_string(doc, key, ctx, errors)
	if ValidationHelpers.require_array(doc, "lines", ctx, errors, 1):
		for l: Variant in doc["lines"]:
			if typeof(l) != TYPE_STRING or (l as String).is_empty():
				errors.append("%s: 'lines' debe contener identificadores de línea" % ctx)
	if ValidationHelpers.require_dict(doc, "parameters", ctx, errors):
		var p: Dictionary = doc["parameters"]
		for e in DemandConfig.validate_values(p):
			errors.append("%s: parameters: %s" % [ctx, e])
	var band_ids := _validate_bands(doc, ctx, errors)
	_validate_day_profiles(doc, band_ids, ctx, errors)
	var profile_ids := _validate_station_profiles(doc, band_ids, ctx, errors)
	_validate_stations(doc, profile_ids, ctx, errors)
	if ValidationHelpers.require_dict(doc, "distribution", ctx, errors):
		var dist: Dictionary = doc["distribution"]
		ValidationHelpers.require_enum(dist, "model", MODELS, ctx + ": distribution", errors)
		for key in ["trip_length_alpha", "trip_length_beta"]:
			if ValidationHelpers.require_number(dist, key, ctx + ": distribution", errors) and (float(dist[key]) < 0.0 or float(dist[key]) > 10.0):
				errors.append("%s: distribution.%s fuera de rango [0, 10]" % [ctx, key])
	_validate_relations(doc, band_ids, ctx, errors)
	if ValidationHelpers.require_dict(doc, "service_levels", ctx, errors):
		for key in ["vehicle_occupancy", "station_saturation"]:
			_validate_levels(doc["service_levels"], key, ctx, errors)
	return errors


static func _validate_bands(doc: Dictionary, ctx: String, errors: PackedStringArray) -> PackedStringArray:
	var ids := PackedStringArray()
	if not ValidationHelpers.require_array(doc, "time_bands", ctx, errors, 1):
		return ids
	var expected_start := 0
	for i in (doc["time_bands"] as Array).size():
		var b: Variant = doc["time_bands"][i]
		var bctx := "%s: time_bands[%d]" % [ctx, i]
		if typeof(b) != TYPE_DICTIONARY:
			errors.append("%s debe ser un objeto" % bctx)
			continue
		ValidationHelpers.require_string(b, "id", bctx, errors)
		ValidationHelpers.require_string(b, "name", bctx, errors)
		ValidationHelpers.require_enum(b, "distribution", DISTRIBUTIONS, bctx, errors)
		var s := parse_band_time(b.get("start"))
		var e := parse_band_time(b.get("end"))
		if s < 0 or e < 0:
			errors.append("%s: 'start' y 'end' deben ser horas HH:MM (24:00 admitido como fin)" % bctx)
			continue
		if e <= s:
			errors.append("%s: el fin debe ser posterior al inicio" % bctx)
		if s != expected_start:
			errors.append("%s: las franjas deben ser consecutivas desde las 00:00 (se esperaba %s)" % [bctx, SimTime.format_hm(expected_start)])
		expected_start = e
		if typeof(b.get("id")) == TYPE_STRING:
			if ids.has(b["id"]):
				errors.append("%s: identificador '%s' repetido" % [bctx, b["id"]])
			ids.append(b["id"])
	if expected_start != SimTime.MS_PER_DAY:
		errors.append("%s: las franjas deben cubrir el día completo hasta las 24:00" % ctx)
	return ids


static func _validate_day_profiles(doc: Dictionary, band_ids: PackedStringArray, ctx: String, errors: PackedStringArray) -> void:
	if not ValidationHelpers.require_array(doc, "day_profiles", ctx, errors, 1):
		return
	var days_seen := {}
	var ids := {}
	for i in (doc["day_profiles"] as Array).size():
		var p: Variant = doc["day_profiles"][i]
		var pctx := "%s: day_profiles[%d]" % [ctx, i]
		if typeof(p) != TYPE_DICTIONARY:
			errors.append("%s debe ser un objeto" % pctx)
			continue
		if ValidationHelpers.require_string(p, "id", pctx, errors):
			if ids.has(p["id"]):
				errors.append("%s: identificador '%s' repetido" % [pctx, p["id"]])
			ids[p["id"]] = true
		ValidationHelpers.require_string(p, "name", pctx, errors)
		if ValidationHelpers.require_number(p, "daily_trips", pctx, errors) and (float(p["daily_trips"]) < 0.0 or float(p["daily_trips"]) > MAX_DAILY_TRIPS):
			errors.append("%s: 'daily_trips' fuera de rango [0, %d]" % [pctx, MAX_DAILY_TRIPS])
		if ValidationHelpers.require_array(p, "weekdays", pctx, errors, 1):
			for d: Variant in p["weekdays"]:
				if not ValidationHelpers.is_integer(d) or int(d) < 1 or int(d) > 7:
					errors.append("%s: 'weekdays' debe contener días 1 (lunes) a 7 (domingo)" % pctx)
				elif days_seen.has(int(d)):
					errors.append("%s: el día %d ya pertenece a otro perfil" % [pctx, int(d)])
				else:
					days_seen[int(d)] = true
		if ValidationHelpers.require_dict(p, "band_shares", pctx, errors):
			var shares: Dictionary = p["band_shares"]
			var total := 0.0
			for key: Variant in shares:
				if not band_ids.has(key):
					errors.append("%s: franja desconocida '%s' en band_shares" % [pctx, key])
				elif not ValidationHelpers.is_number(shares[key]) or float(shares[key]) < 0.0:
					errors.append("%s: la proporción de '%s' debe ser un número ≥ 0" % [pctx, key])
				else:
					total += float(shares[key])
			for b in band_ids:
				if not shares.has(b):
					errors.append("%s: falta la proporción de la franja '%s'" % [pctx, b])
			if absf(total - 1.0) > SHARE_TOLERANCE:
				errors.append("%s: las proporciones por franja deben sumar 1 (suman %.4f)" % [pctx, total])
	for d in range(1, 8):
		if not days_seen.has(d):
			errors.append("%s: el día %d de la semana no tiene perfil de demanda" % [ctx, d])


static func _validate_station_profiles(doc: Dictionary, band_ids: PackedStringArray, ctx: String, errors: PackedStringArray) -> PackedStringArray:
	var ids := PackedStringArray()
	if not ValidationHelpers.require_array(doc, "station_profiles", ctx, errors, 1):
		return ids
	for i in (doc["station_profiles"] as Array).size():
		var p: Variant = doc["station_profiles"][i]
		var pctx := "%s: station_profiles[%d]" % [ctx, i]
		if typeof(p) != TYPE_DICTIONARY:
			errors.append("%s debe ser un objeto" % pctx)
			continue
		if ValidationHelpers.require_string(p, "id", pctx, errors):
			if ids.has(p["id"]):
				errors.append("%s: identificador '%s' repetido" % [pctx, p["id"]])
			ids.append(p["id"])
		ValidationHelpers.require_string(p, "name", pctx, errors)
		for key in ["generation", "attraction"]:
			if not ValidationHelpers.require_dict(p, key, pctx, errors):
				continue
			var m: Dictionary = p[key]
			for band: Variant in m:
				if not band_ids.has(band):
					errors.append("%s: franja desconocida '%s' en %s" % [pctx, band, key])
				elif not ValidationHelpers.is_number(m[band]) or float(m[band]) < 0.0 or float(m[band]) > 20.0:
					errors.append("%s: el multiplicador %s.%s debe estar entre 0 y 20" % [pctx, key, band])
	return ids


static func _validate_stations(doc: Dictionary, profile_ids: PackedStringArray, ctx: String, errors: PackedStringArray) -> void:
	if not ValidationHelpers.require_array(doc, "stations", ctx, errors, 2):
		return
	var seen := {}
	for i in (doc["stations"] as Array).size():
		var s: Variant = doc["stations"][i]
		var sctx := "%s: stations[%d]" % [ctx, i]
		if typeof(s) != TYPE_DICTIONARY:
			errors.append("%s debe ser un objeto" % sctx)
			continue
		if ValidationHelpers.require_string(s, "station_id", sctx, errors):
			if seen.has(s["station_id"]):
				errors.append("%s: estación '%s' repetida" % [sctx, s["station_id"]])
			seen[s["station_id"]] = true
		if ValidationHelpers.require_string(s, "profile", sctx, errors) and not profile_ids.has(s["profile"]):
			errors.append("%s: perfil de estación desconocido '%s'" % [sctx, s["profile"]])
		for key in ["generation", "attraction"]:
			if ValidationHelpers.require_number(s, key, sctx, errors) and (float(s[key]) < 0.0 or float(s[key]) > 100.0):
				errors.append("%s: '%s' fuera de rango [0, 100]" % [sctx, key])
		if s.has("access_time_s") and (not ValidationHelpers.is_integer(s["access_time_s"]) or int(s["access_time_s"]) < 0 or int(s["access_time_s"]) > 1800):
			errors.append("%s: 'access_time_s' debe ser un entero entre 0 y 1800" % sctx)


static func _validate_relations(doc: Dictionary, band_ids: PackedStringArray, ctx: String, errors: PackedStringArray) -> void:
	if not ValidationHelpers.require_array(doc, "od_relations", ctx, errors):
		return
	var profiles := []
	for p: Variant in doc.get("day_profiles", []):
		if typeof(p) == TYPE_DICTIONARY:
			profiles.append(p.get("id"))
	for i in (doc["od_relations"] as Array).size():
		var r: Variant = doc["od_relations"][i]
		var rctx := "%s: od_relations[%d]" % [ctx, i]
		if typeof(r) != TYPE_DICTIONARY:
			errors.append("%s debe ser un objeto" % rctx)
			continue
		var ok_ids := ValidationHelpers.require_string(r, "from", rctx, errors) and ValidationHelpers.require_string(r, "to", rctx, errors)
		if ok_ids and r["from"] == r["to"]:
			errors.append("%s: el origen y el destino no pueden ser la misma estación" % rctx)
		if ValidationHelpers.require_number(r, "trips", rctx, errors) and (float(r["trips"]) < 0.0 or float(r["trips"]) > MAX_DAILY_TRIPS):
			errors.append("%s: 'trips' fuera de rango" % rctx)
		if ValidationHelpers.require_string(r, "band", rctx, errors) and not band_ids.has(r["band"]):
			errors.append("%s: franja desconocida '%s'" % [rctx, r["band"]])
		if r.has("day_profile") and not profiles.has(r["day_profile"]):
			errors.append("%s: perfil de día desconocido '%s'" % [rctx, r["day_profile"]])
		if r.has("distribution") and not DISTRIBUTIONS.has(r["distribution"]):
			errors.append("%s: distribución desconocida '%s'" % [rctx, r["distribution"]])


static func _validate_levels(levels_doc: Dictionary, key: String, ctx: String, errors: PackedStringArray) -> void:
	var lctx := "%s: service_levels.%s" % [ctx, key]
	if not ValidationHelpers.require_array(levels_doc, key, ctx + ": service_levels", errors, 2):
		return
	var arr: Array = levels_doc[key]
	var previous := 0.0
	for i in arr.size():
		var l: Variant = arr[i]
		if typeof(l) != TYPE_DICTIONARY:
			errors.append("%s[%d] debe ser un objeto" % [lctx, i])
			continue
		ValidationHelpers.require_string(l, "id", "%s[%d]" % [lctx, i], errors)
		ValidationHelpers.require_string(l, "name", "%s[%d]" % [lctx, i], errors)
		var r: Variant = l.get("max_ratio")
		if i == arr.size() - 1:
			if r != null:
				errors.append("%s: el último nivel no tiene límite (max_ratio = null)" % lctx)
		elif not ValidationHelpers.is_number(r) or float(r) <= previous:
			errors.append("%s[%d]: 'max_ratio' debe ser un número creciente > 0" % [lctx, i])
		else:
			previous = float(r)


## Errores que dependen de la red cargada (líneas y estaciones existentes).
func network_errors(network: TransportNetwork) -> PackedStringArray:
	var errors := PackedStringArray()
	for l in lines:
		if network.get_line(l) == null:
			errors.append("Escenario de demanda: la línea '%s' no existe en la red" % l)
	for s in stations:
		if network.get_station(s.station_id) == null:
			errors.append("Escenario de demanda: la estación '%s' no existe en la red" % s.station_id)
	for r in relations:
		for sid in [r.from_id, r.to_id]:
			if network.get_station(sid) == null:
				errors.append("Escenario de demanda: relación OD con estación desconocida '%s'" % sid)
	return errors


# --- Construcción --------------------------------------------------------------

static func from_document(doc: Dictionary) -> DemandScenario:
	var sc := DemandScenario.new()
	sc.id = doc["id"]
	sc.name = doc["name"]
	sc.status = doc["status"]
	sc.description = doc.get("description", "")
	sc.lines = PackedStringArray(doc["lines"])
	sc.references = doc.get("references", [])
	sc.parameters = doc["parameters"]
	for b: Dictionary in doc["time_bands"]:
		var band := Band.new()
		band.id = b["id"]
		band.name = b["name"]
		band.start_ms = parse_band_time(b["start"])
		band.end_ms = parse_band_time(b["end"])
		band.distribution = DISTRIBUTIONS.find(b["distribution"])
		sc.bands.append(band)
	for p: Dictionary in doc["day_profiles"]:
		var dp := DayProfile.new()
		dp.id = p["id"]
		dp.name = p["name"]
		for d: Variant in p["weekdays"]:
			dp.weekdays.append(int(d))
		dp.daily_trips = float(p["daily_trips"])
		for b in sc.bands:
			dp.shares.append(float(p["band_shares"][b.id]))
		sc.day_profiles.append(dp)
	var profile_ids := []
	for p: Dictionary in doc["station_profiles"]:
		var sp := StationProfile.new()
		sp.id = p["id"]
		sp.name = p["name"]
		for b in sc.bands:
			sp.generation.append(float(p["generation"].get(b.id, 1.0)))
			sp.attraction.append(float(p["attraction"].get(b.id, 1.0)))
		sc.station_profiles.append(sp)
		profile_ids.append(sp.id)
	var default_access := int(doc["parameters"]["default_access_time_s"])
	for s: Dictionary in doc["stations"]:
		var sd := StationDemand.new()
		sd.station_id = s["station_id"]
		sd.profile = profile_ids.find(s["profile"])
		sd.generation = float(s["generation"])
		sd.attraction = float(s["attraction"])
		sd.access_time_s = int(s.get("access_time_s", default_access))
		sc.stations.append(sd)
	sc.model = doc["distribution"]["model"]
	sc.trip_length_alpha = float(doc["distribution"]["trip_length_alpha"])
	sc.trip_length_beta = float(doc["distribution"]["trip_length_beta"])
	for r: Dictionary in doc["od_relations"]:
		var rel := Relation.new()
		rel.from_id = r["from"]
		rel.to_id = r["to"]
		rel.trips = float(r["trips"])
		rel.band = sc.band_index(r["band"])
		rel.day_profile = r.get("day_profile", "")
		rel.distribution = DISTRIBUTIONS.find(r["distribution"]) if r.has("distribution") else -1
		sc.relations.append(rel)
	sc.vehicle_levels = _levels(doc["service_levels"]["vehicle_occupancy"])
	sc.station_levels = _levels(doc["service_levels"]["station_saturation"])
	return sc


static func _levels(arr: Array) -> Array[Level]:
	var out: Array[Level] = []
	for l: Dictionary in arr:
		var level := Level.new()
		level.id = l["id"]
		level.name = l["name"]
		level.max_ratio = float(l["max_ratio"]) if l["max_ratio"] != null else INF
		out.append(level)
	return out


## Índice del nivel que corresponde a `ratio`.
static func level_for(levels: Array[Level], ratio: float) -> int:
	for i in levels.size():
		if ratio < levels[i].max_ratio:
			return i
	return levels.size() - 1
