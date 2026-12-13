class_name TestData
extends RefCounted
## Utilidades compartidas por las pruebas.

const LINE_1_PATH := "res://data/transport/tren_ligero/linea_1.json"


static func load_line_1_document() -> Dictionary:
	var r := JsonFileLoader.load_file(LINE_1_PATH)
	assert(r.ok, r.error)
	return r.data


## Documento válido pequeño: las tres primeras estaciones reales de la L1 con
## el trazado real (que pasa por ellas). Sirve de base para mutaciones.
static func small_line_document() -> Dictionary:
	var doc: Dictionary = load_line_1_document().duplicate(true)
	var stations: Array = doc["stations"].slice(0, 3)
	stations[-1]["next_station_id"] = null
	doc["stations"] = stations
	return doc
