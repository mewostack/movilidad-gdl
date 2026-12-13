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
	for track: Dictionary in doc["route"]["tracks"]:
		track["stops"] = track["stops"].slice(0, 3)
	return doc


const OPERATIONS_PATH := "res://data/operations/linea_1_operacion.json"


static var _rail_cache: RailLine


static func line_1() -> TransitLine:
	var net := TransportRepository.load_network(AppConfig.TRANSPORT_INDEX_PATH, AppConfig.data_bounds()).network
	return net.get_line("L1")


## Eje único del trazado de la L1 (v0.1).
static func line_1_track() -> LineTrack:
	return LineTrack.build(line_1(), AppConfig.create_projection()).track


## Infraestructura de doble vía de la L1 (sin configurar; compartida: las
## simulaciones trabajan sobre copias configuradas).
static func line_1_rail() -> RailLine:
	if _rail_cache == null:
		var built := RailLine.build(line_1(), AppConfig.create_projection())
		assert(built.errors.is_empty(), str(built.errors))
		_rail_cache = built.rail
	return _rail_cache


## Copia configurada de la doble vía de la L1.
static func line_1_rail_configured(cfg: OperationsConfig = null) -> RailLine:
	return line_1_rail().configured(cfg if cfg else default_operations())


static func default_operations() -> OperationsConfig:
	return OperationsRepository.load_config(OPERATIONS_PATH).config


## Simulación de la L1 con la configuración por defecto y cambios opcionales
## (claves de OperationsConfig.to_values()).
static func line_1_simulation(overrides: Dictionary = {}, record_events: bool = false) -> RailSimulation:
	var cfg := default_operations()
	if not overrides.is_empty():
		var values := cfg.to_values()
		values.merge(overrides, true)
		var errors := OperationsConfig.validate_values(values)
		assert(errors.is_empty(), str(errors))
		cfg.apply_values(values)
	var sim := RailSimulation.new(line_1_rail(), cfg)
	sim.record_events = record_events
	return sim


## Cambio de flota para line_1_simulation(): {vagones: trenes}.
static func fleet(by_cars: Dictionary) -> Dictionary:
	return {OperationsConfig.COMPOSITION_KEY: OperationsConfig.composition(by_cars)}


static func hms(h: int, m: int, s: int = 0) -> int:
	return ((h * 60 + m) * 60 + s) * 1000
