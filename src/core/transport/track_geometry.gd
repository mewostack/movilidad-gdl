class_name TrackGeometry
extends RefCounted
## Una de las vías físicas de una línea de doble vía (eje real procedente de
## OpenStreetMap). El kilometraje crece de la primera a la última estación,
## igual que en el trazado de la línea.

## Lados posibles de una vía mirando de la primera a la última estación.
const SIDE_RIGHT := "derecha"
const SIDE_LEFT := "izquierda"
const SIDES := [SIDE_RIGHT, SIDE_LEFT]

var id: String
## SIDE_RIGHT o SIDE_LEFT.
var side: String
var length_m: float
## Punto de parada de cada estación sobre esta vía, en el orden de las
## estaciones: {station_id, lon, lat, osm_stop_position}.
var stops: Array[Dictionary] = []
var sections: Array[RouteSection] = []


## Construye la vía a partir de un diccionario ya validado.
static func from_dict(data: Dictionary) -> TrackGeometry:
	var t := TrackGeometry.new()
	t.id = data["id"]
	t.side = data["side"]
	t.length_m = float(data.get("length_m", 0.0))
	for stop: Dictionary in data["stops"]:
		t.stops.append(stop)
	for sec in data["sections"]:
		t.sections.append(RouteSection.from_dict(sec))
	return t


## Coordenadas [lon, lat] de la vía completa (tramos concatenados).
func coordinates() -> Array:
	var out: Array = []
	for sec in sections:
		out.append_array(sec.coordinates if out.is_empty() else sec.coordinates.slice(1))
	return out
