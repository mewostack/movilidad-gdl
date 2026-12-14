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


# --- Demanda de pasajeros (v0.3) ---------------------------------------------

const DEMAND_PATH := "res://data/demand/linea_1_demanda.json"
const VEHICLE_TYPES_PATH := "res://data/fleet/vehicle_types.json"


static func demand_document() -> Dictionary:
	var r := JsonFileLoader.load_file(DEMAND_PATH)
	assert(r.ok, r.error)
	return r.data


static func demand_scenario() -> DemandScenario:
	return DemandScenario.from_document(demand_document())


static func demand_config(overrides: Dictionary = {}) -> DemandConfig:
	var values := DemandConfig.from_values(demand_document()["parameters"]).to_values()
	values.merge(overrides, true)
	var errors := DemandConfig.validate_values(values)
	assert(errors.is_empty(), str(errors))
	return DemandConfig.from_values(values)


static func light_rail_car() -> VehicleType:
	return VehicleTypeCatalog.load_file(VEHICLE_TYPES_PATH).catalog.get_type("vagon_tren_ligero")


static func line_1_service_network() -> ServiceNetwork:
	var lines: Array[TransitLine] = [line_1()]
	return ServiceNetwork.from_lines(lines)


## Simulación de la L1 con pasajeros: {"sim": RailSimulation,
## "passengers": PassengerSimulation, "adapter": RailDemandAdapter}.
static func line_1_with_passengers(ops_overrides: Dictionary = {}, demand_overrides: Dictionary = {}) -> Dictionary:
	var sim := line_1_simulation(ops_overrides)
	var ps := PassengerSimulation.new(line_1_service_network(), demand_scenario(), demand_config(demand_overrides))
	var adapter := RailDemandAdapter.new(ps, sim, light_rail_car())
	return {"sim": sim, "passengers": ps, "adapter": adapter}


## Red mínima de prueba: una línea «T» de 4 paradas (T-A … T-D, 1 km entre
## paradas) con un patrón por sentido.
static func toy_network() -> ServiceNetwork:
	var net := ServiceNetwork.new()
	var ids := PackedStringArray(["T-A", "T-B", "T-C", "T-D"])
	for id in ids:
		net.add_stop(id, "Parada " + id.substr(2), "T")
	net.add_pattern(ServiceNetwork.pattern_id_for("T", "T-D"), "T hacia D", "T", "tren_ligero", ids, PackedFloat64Array([0, 1000, 2000, 3000]))
	var rev := ids.duplicate()
	rev.reverse()
	net.add_pattern(ServiceNetwork.pattern_id_for("T", "T-A"), "T hacia A", "T", "tren_ligero", rev, PackedFloat64Array([0, 1000, 2000, 3000]))
	return net


## Escenario sobre la red mínima. Por defecto sólo relaciones explícitas
## (`relations`: [{from, to, trips, band}]) y sin demanda gravitacional.
static func toy_scenario_document(relations: Array = [], model: String = "explicito", daily_trips: float = 0.0) -> Dictionary:
	var doc := demand_document().duplicate(true)
	doc["lines"] = ["T"]
	var stations := []
	for id in ["T-A", "T-B", "T-C", "T-D"]:
		stations.append({"station_id": id, "profile": "mixto", "generation": 1.0, "attraction": 1.0, "access_time_s": 60})
	doc["stations"] = stations
	doc["distribution"]["model"] = model
	doc["od_relations"] = relations
	for p: Dictionary in doc["day_profiles"]:
		p["daily_trips"] = daily_trips
	return doc


static func toy_passengers(relations: Array = [], overrides: Dictionary = {}, model: String = "explicito", daily_trips: float = 0.0) -> PassengerSimulation:
	var doc := toy_scenario_document(relations, model, daily_trips)
	var errors := DemandScenario.validate_document(doc)
	assert(errors.is_empty(), str(errors))
	return PassengerSimulation.new(toy_network(), DemandScenario.from_document(doc), demand_config(overrides))
