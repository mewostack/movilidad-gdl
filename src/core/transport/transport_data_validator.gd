class_name TransportDataValidator
extends RefCounted
## Valida los documentos de datos de transporte antes de construir modelos.
##
## Comprueba estructura, tipos, catálogos, coherencia del orden y de los
## enlaces anterior/siguiente, rango geográfico, continuidad del trazado y
## proximidad de cada estación al trazado. Devuelve la lista de errores
## (vacía si el documento es válido); nunca aborta.

const SUPPORTED_SCHEMA_VERSION := 1
## Distancia máxima permitida entre una estación y el trazado de su línea.
const MAX_STATION_TO_ROUTE_M := 100.0
## Tolerancia para considerar que dos tramos consecutivos están unidos (~0.1 m).
const CONTINUITY_TOLERANCE_DEG := 0.000001


static func validate_network_index(doc: Variant) -> PackedStringArray:
	var errors := PackedStringArray()
	var ctx := "Índice de red"
	if typeof(doc) != TYPE_DICTIONARY:
		errors.append("%s: el documento debe ser un objeto JSON" % ctx)
		return errors
	if ValidationHelpers.require_integer(doc, "schema_version", ctx, errors) and int(doc["schema_version"]) != SUPPORTED_SCHEMA_VERSION:
		errors.append("%s: schema_version %d no soportada" % [ctx, int(doc["schema_version"])])
	if not ValidationHelpers.require_array(doc, "lines", ctx, errors, 1):
		return errors
	var seen := {}
	for i in (doc["lines"] as Array).size():
		var entry: Variant = doc["lines"][i]
		var ectx := "%s, lines[%d]" % [ctx, i]
		if typeof(entry) != TYPE_DICTIONARY:
			errors.append("%s: debe ser un objeto" % ectx)
			continue
		if ValidationHelpers.require_string(entry, "id", ectx, errors):
			if seen.has(entry["id"]):
				errors.append("%s: línea '%s' duplicada" % [ectx, entry["id"]])
			seen[entry["id"]] = true
		if ValidationHelpers.require_string(entry, "file", ectx, errors) and (entry["file"] as String).contains(".."):
			errors.append("%s: la ruta no puede salir de la carpeta de datos" % ectx)
	return errors


static func validate_line_document(doc: Variant, bounds: GeoBounds) -> PackedStringArray:
	var errors := PackedStringArray()
	if typeof(doc) != TYPE_DICTIONARY:
		errors.append("Documento de línea: debe ser un objeto JSON")
		return errors
	if ValidationHelpers.require_integer(doc, "schema_version", "Documento de línea", errors) \
			and int(doc["schema_version"]) != SUPPORTED_SCHEMA_VERSION:
		errors.append("Documento de línea: schema_version %d no soportada" % int(doc["schema_version"]))

	var line_id := _validate_line_metadata(doc, errors)
	var stations_ok := _validate_stations(doc, line_id, bounds, errors)
	var route_ok := _validate_route(doc, bounds, errors)
	if stations_ok and route_ok:
		_validate_stations_on_route(doc, errors)
	return errors


static func _validate_line_metadata(doc: Dictionary, errors: PackedStringArray) -> String:
	if not ValidationHelpers.require_dict(doc, "line", "Documento de línea", errors):
		return ""
	var meta: Dictionary = doc["line"]
	var ctx := "line"
	for key in ["id", "name", "system_id", "system_name", "operator"]:
		ValidationHelpers.require_string(meta, key, ctx, errors)
	ValidationHelpers.require_enum(meta, "mode", TransportVocabulary.MODES.keys(), ctx, errors)
	if ValidationHelpers.require_string(meta, "color", ctx, errors) and not Color.html_is_valid(meta["color"]):
		errors.append("%s: 'color' no es un color HTML válido" % ctx)
	if meta.has("route_length_m") and not ValidationHelpers.is_number(meta["route_length_m"]):
		errors.append("%s: 'route_length_m' debe ser un número" % ctx)
	return meta.get("id", "") if typeof(meta.get("id")) == TYPE_STRING else ""


## Devuelve true si las estaciones son estructuralmente válidas (para poder
## hacer comprobaciones geométricas posteriores).
static func _validate_stations(doc: Dictionary, line_id: String, bounds: GeoBounds, errors: PackedStringArray) -> bool:
	if not ValidationHelpers.require_array(doc, "stations", "Documento de línea", errors, 2):
		return false
	var stations: Array = doc["stations"]
	var start_errors := errors.size()
	var ids := {}
	for i in stations.size():
		var st: Variant = stations[i]
		var ctx := "stations[%d]" % i
		if typeof(st) != TYPE_DICTIONARY:
			errors.append("%s: debe ser un objeto" % ctx)
			continue
		if ValidationHelpers.require_string(st, "id", ctx, errors):
			ctx = "Estación '%s'" % st["id"]
			if ids.has(st["id"]):
				errors.append("%s: identificador duplicado" % ctx)
			ids[st["id"]] = true
		ValidationHelpers.require_string(st, "name", ctx, errors)
		ValidationHelpers.require_integer(st, "order", ctx, errors)
		var lat_ok := ValidationHelpers.require_number(st, "lat", ctx, errors)
		var lon_ok := ValidationHelpers.require_number(st, "lon", ctx, errors)
		if lat_ok and lon_ok and not bounds.contains(st["lon"], st["lat"]):
			errors.append("%s: coordenadas (%s, %s) fuera del área %s" % [ctx, st["lat"], st["lon"], bounds])
		ValidationHelpers.require_enum(st, "type", TransportVocabulary.STATION_TYPES.keys(), ctx, errors)
		if ValidationHelpers.require_string(st, "line_id", ctx, errors) and not line_id.is_empty() and st["line_id"] != line_id:
			errors.append("%s: line_id '%s' no coincide con la línea '%s'" % [ctx, st["line_id"], line_id])
		ValidationHelpers.require_optional_string(st, "previous_station_id", ctx, errors)
		ValidationHelpers.require_optional_string(st, "next_station_id", ctx, errors)
	if errors.size() > start_errors:
		return false

	# Orden: la lista debe estar ordenada y numerada 1..N sin huecos.
	for i in stations.size():
		if int(stations[i]["order"]) != i + 1:
			errors.append("Estación '%s': order=%d, se esperaba %d (la lista debe estar en orden 1..N)" % [stations[i]["id"], int(stations[i]["order"]), i + 1])
	# Enlaces anterior/siguiente coherentes con el orden.
	for i in stations.size():
		var st: Dictionary = stations[i]
		var expected_prev: Variant = stations[i - 1]["id"] if i > 0 else null
		var expected_next: Variant = stations[i + 1]["id"] if i < stations.size() - 1 else null
		if st["previous_station_id"] != expected_prev:
			errors.append("Estación '%s': previous_station_id=%s, se esperaba %s" % [st["id"], st["previous_station_id"], expected_prev])
		if st["next_station_id"] != expected_next:
			errors.append("Estación '%s': next_station_id=%s, se esperaba %s" % [st["id"], st["next_station_id"], expected_next])
	return errors.size() == start_errors


static func _validate_route(doc: Dictionary, bounds: GeoBounds, errors: PackedStringArray) -> bool:
	if not ValidationHelpers.require_dict(doc, "route", "Documento de línea", errors):
		return false
	if not ValidationHelpers.require_array(doc["route"], "sections", "route", errors, 1):
		return false
	var start_errors := errors.size()
	var sections: Array = doc["route"]["sections"]
	for i in sections.size():
		var sec: Variant = sections[i]
		var ctx := "route.sections[%d]" % i
		if typeof(sec) != TYPE_DICTIONARY:
			errors.append("%s: debe ser un objeto" % ctx)
			continue
		ValidationHelpers.require_enum(sec, "level", TransportVocabulary.ROUTE_LEVELS.keys(), ctx, errors)
		if not ValidationHelpers.require_array(sec, "coordinates", ctx, errors, 2):
			continue
		for pair in sec["coordinates"]:
			if not ValidationHelpers.validate_lon_lat_pair(pair, bounds, ctx, errors):
				break
	if errors.size() > start_errors:
		return false
	# Continuidad: cada tramo empieza donde terminó el anterior.
	for i in range(1, sections.size()):
		var prev_end: Array = sections[i - 1]["coordinates"][-1]
		var start: Array = sections[i]["coordinates"][0]
		if absf(prev_end[0] - start[0]) > CONTINUITY_TOLERANCE_DEG or absf(prev_end[1] - start[1]) > CONTINUITY_TOLERANCE_DEG:
			errors.append("route.sections[%d]: el trazado no es continuo (hueco tras el tramo %d)" % [i, i - 1])
	return errors.size() == start_errors


static func _validate_stations_on_route(doc: Dictionary, errors: PackedStringArray) -> void:
	var sections: Array = doc["route"]["sections"]
	for st: Dictionary in doc["stations"]:
		var d := distance_to_route_m(st["lon"], st["lat"], sections)
		if d > MAX_STATION_TO_ROUTE_M:
			errors.append("Estación '%s': está a %.0f m del trazado (máximo %.0f m)" % [st["id"], d, MAX_STATION_TO_ROUTE_M])


## Distancia mínima (m) de un punto al trazado formado por `sections`.
static func distance_to_route_m(lon: float, lat: float, sections: Array) -> float:
	var proj := GeoProjection.new(lon, lat)  # origen en el punto: distancias locales exactas
	var best := INF
	for sec in sections:
		var pts := proj.project_coordinates(sec["coordinates"])
		for i in range(1, pts.size()):
			var closest := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, pts[i - 1], pts[i])
			best = minf(best, closest.length())
	return best
