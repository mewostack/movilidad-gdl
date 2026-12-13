class_name MapData
extends RefCounted
## Datos cartográficos base (sin proyectar): municipios, vialidad y vías
## férreas de contexto. Coordenadas GeoJSON [[lon, lat], ...].

## Clases de vialidad en orden de jerarquía (de menor a mayor).
const ROAD_CLASSES: Array[String] = ["tertiary", "secondary", "primary", "trunk", "motorway"]


class Municipality:
	extends RefCounted
	var id: String
	var name: String
	var label_lon: float
	var label_lat: float
	## Lista de anillos exteriores (cada uno, lista de [lon, lat]).
	var rings: Array = []


var municipalities: Array[Municipality] = []
## clase de vialidad -> Array de LineStrings (listas de [lon, lat]).
var roads_by_class: Dictionary = {}
## categoría ("mainline" | "urban_rail") -> Array de LineStrings.
var railways_by_category: Dictionary = {}
var attribution: String = ""


func get_municipality(municipality_id: String) -> Municipality:
	for m in municipalities:
		if m.id == municipality_id:
			return m
	return null


func road_count() -> int:
	var n := 0
	for lines: Array in roads_by_class.values():
		n += lines.size()
	return n
