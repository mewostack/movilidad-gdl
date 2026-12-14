class_name AppConfig
extends RefCounted
## Configuración global de la aplicación: rutas de datos y parámetros del mapa.

const GAME_TITLE := "Movilidad GDL"
const GAME_SUBTITLE := "Simulador de transporte público · Zona Metropolitana de Guadalajara"

const TRANSPORT_INDEX_PATH := "res://data/transport/network.json"
const MUNICIPALITIES_PATH := "res://data/map/municipalities.geojson"
const ROADS_PATH := "res://data/map/roads.geojson"
const RAILWAYS_PATH := "res://data/map/railways.geojson"
## Parámetros operativos predeterminados (versionados) y ajustes del jugador.
const OPERATIONS_PATH := "res://data/operations/linea_1_operacion.json"
const OPERATIONS_OVERRIDE_PATH := "user://operacion_linea_1.json"
## Escenario de demanda (versionado) y ajustes de demanda del jugador.
const DEMAND_PATH := "res://data/demand/linea_1_demanda.json"
const DEMAND_OVERRIDE_PATH := "user://demanda_linea_1.json"
## Catálogo de tipos de vehículo (capacidades por vagón).
const VEHICLE_TYPES_PATH := "res://data/fleet/vehicle_types.json"
## Línea simulada en esta versión.
const SIMULATED_LINE_ID := "L1"

## Origen de la proyección del mapa (centro histórico de Guadalajara).
const PROJECTION_ORIGIN_LON := -103.3475
const PROJECTION_ORIGIN_LAT := 20.6767

## Área válida para cualquier coordenada de datos (envolvente de la ZMG).
const DATA_BOUNDS := [-103.70, 20.30, -103.10, 21.05]
## Vista inicial y del botón "centrar": núcleo urbano de la ZMG.
const HOME_VIEW_BOUNDS := [-103.47, 20.56, -103.24, 20.76]


static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.0.0"))


static func data_bounds() -> GeoBounds:
	return GeoBounds.new(DATA_BOUNDS[0], DATA_BOUNDS[1], DATA_BOUNDS[2], DATA_BOUNDS[3])


static func create_projection() -> GeoProjection:
	return GeoProjection.new(PROJECTION_ORIGIN_LON, PROJECTION_ORIGIN_LAT)
