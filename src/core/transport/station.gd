class_name Station
extends RefCounted
## Estación de una línea. Datos puros: no depende de nodos ni de la escena.

var id: String
var name: String
## Posición en la línea, comenzando en 1.
var order: int
var lat: float
var lon: float
## Clave de TransportVocabulary.STATION_TYPES.
var type: String
var line_id: String
## Cadena vacía cuando la estación es terminal.
var previous_station_id: String
var next_station_id: String
## Trazabilidad de la fuente (identificadores OSM, método de clasificación).
var source: Dictionary


## Crea una estación a partir de un diccionario ya validado.
static func from_dict(data: Dictionary) -> Station:
	var s := Station.new()
	s.id = data["id"]
	s.name = data["name"]
	s.order = int(data["order"])
	s.lat = float(data["lat"])
	s.lon = float(data["lon"])
	s.type = data["type"]
	s.line_id = data["line_id"]
	s.previous_station_id = data["previous_station_id"] if data["previous_station_id"] != null else ""
	s.next_station_id = data["next_station_id"] if data["next_station_id"] != null else ""
	s.source = data.get("source", {})
	return s


func is_terminal() -> bool:
	return previous_station_id.is_empty() or next_station_id.is_empty()


func type_label() -> String:
	return TransportVocabulary.station_type_label(type)


func _to_string() -> String:
	return "Station(%s %s #%d)" % [id, name, order]
