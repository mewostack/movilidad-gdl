class_name TransportVocabulary
extends RefCounted
## Valores permitidos en los datos de transporte y sus nombres para mostrar.
## Es la única fuente de verdad de estos catálogos (validador, UI y leyenda).

## Tipo de estación según su emplazamiento respecto al nivel de calle.
const STATION_TYPES := {
	"superficial": "Superficial",
	"subterranea": "Subterránea",
	"deprimida": "Deprimida (en trinchera)",
	"elevada": "Elevada",
}

## Nivel de un tramo del trazado.
const ROUTE_LEVELS := {
	"superficie": "Superficie",
	"subterraneo": "Subterráneo",
	"deprimido": "Deprimido (en trinchera)",
	"elevado": "Elevado",
}

## Modos de transporte (se ampliará con Macrobús, alimentadores, etc.).
const MODES := {
	"tren_ligero": "Tren ligero",
}


static func station_type_label(type_id: String) -> String:
	return STATION_TYPES.get(type_id, "Sin información")


static func route_level_label(level_id: String) -> String:
	return ROUTE_LEVELS.get(level_id, "Sin información")


static func mode_label(mode_id: String) -> String:
	return MODES.get(mode_id, mode_id)
