class_name TransitLine
extends RefCounted
## Línea de transporte: metadatos, estaciones ordenadas y trazado.

var id: String
var name: String
var system_id: String
var system_name: String
var mode: String
var color: Color
var route_length_m: float
## Ordenadas por `Station.order`.
var stations: Array[Station] = []
var sections: Array[RouteSection] = []
## Vías físicas (doble vía), en el orden del documento. Vacío si la línea no
## tiene vías detalladas.
var tracks: Array[TrackGeometry] = []
var source: Dictionary


## Construye la línea a partir de un documento ya validado por
## TransportDataValidator.validate_line_document().
static func from_document(doc: Dictionary) -> TransitLine:
	var meta: Dictionary = doc["line"]
	var line := TransitLine.new()
	line.id = meta["id"]
	line.name = meta["name"]
	line.system_id = meta["system_id"]
	line.system_name = meta["system_name"]
	line.mode = meta["mode"]
	line.color = Color.html(meta["color"])
	line.route_length_m = float(meta.get("route_length_m", 0.0))
	line.source = doc.get("source", {})
	for st in doc["stations"]:
		line.stations.append(Station.from_dict(st))
	line.stations.sort_custom(func(a: Station, b: Station) -> bool: return a.order < b.order)
	for sec in doc["route"]["sections"]:
		line.sections.append(RouteSection.from_dict(sec))
	for tr in doc["route"].get("tracks", []):
		line.tracks.append(TrackGeometry.from_dict(tr))
	return line


func station_count() -> int:
	return stations.size()


func first_station() -> Station:
	return stations[0] if not stations.is_empty() else null


func last_station() -> Station:
	return stations[-1] if not stations.is_empty() else null


## Vía situada en `side` (TrackGeometry.SIDE_*), o null.
func track_on_side(side: String) -> TrackGeometry:
	for t in tracks:
		if t.side == side:
			return t
	return null


## Niveles presentes en el trazado (para construir la leyenda).
func route_levels() -> PackedStringArray:
	var levels := PackedStringArray()
	for s in sections:
		if not levels.has(s.level):
			levels.append(s.level)
	return levels
