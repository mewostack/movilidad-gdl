class_name GeoProjection
extends RefCounted
## Convierte coordenadas geográficas (WGS84, lon/lat en grados) a coordenadas
## del mundo de juego y viceversa.
##
## Usa Web Mercator (EPSG:3857) relativo a un origen y escalado por cos(lat₀),
## de modo que 1 unidad del mundo ≈ 1 metro real en la latitud de Guadalajara.
## El eje Y crece hacia el sur (convención de pantalla de Godot).
##
## Las operaciones se hacen en doble precisión (float de GDScript) y sólo el
## resultado relativo al origen se guarda en Vector2 (precisión simple), lo que
## evita la pérdida de precisión de los valores absolutos de Mercator (~1e7 m).

const EARTH_RADIUS_M := 6378137.0
const MEAN_EARTH_RADIUS_M := 6371008.8
const MAX_LATITUDE := 85.05112878

var origin_lon: float
var origin_lat: float
var _scale: float
var _origin_x: float
var _origin_y: float


func _init(p_origin_lon: float, p_origin_lat: float) -> void:
	assert(absf(p_origin_lat) < MAX_LATITUDE, "Latitud de origen fuera de rango Mercator")
	origin_lon = p_origin_lon
	origin_lat = p_origin_lat
	_scale = cos(deg_to_rad(origin_lat))
	_origin_x = _mercator_x(origin_lon)
	_origin_y = _mercator_y(origin_lat)


## lon/lat (grados) -> posición en el mundo (≈ metros desde el origen).
func project(lon: float, lat: float) -> Vector2:
	var x := (_mercator_x(lon) - _origin_x) * _scale
	var y := (_mercator_y(lat) - _origin_y) * _scale
	return Vector2(x, -y)


## Posición en el mundo -> Vector2(lon, lat) en grados.
func unproject(world: Vector2) -> Vector2:
	var mx := world.x / _scale + _origin_x
	var my := -world.y / _scale + _origin_y
	var lon := rad_to_deg(mx / EARTH_RADIUS_M)
	var lat := rad_to_deg(2.0 * atan(exp(my / EARTH_RADIUS_M)) - PI / 2.0)
	return Vector2(lon, lat)


## Proyecta una lista GeoJSON [[lon, lat], ...] a puntos del mundo.
func project_coordinates(coordinates: Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	points.resize(coordinates.size())
	for i in coordinates.size():
		var pair: Array = coordinates[i]
		points[i] = project(pair[0], pair[1])
	return points


## Rectángulo del mundo que cubre un bbox geográfico (lon_min, lat_min, lon_max, lat_max).
func project_bbox(lon_min: float, lat_min: float, lon_max: float, lat_max: float) -> Rect2:
	var a := project(lon_min, lat_max)  # esquina noroeste
	var b := project(lon_max, lat_min)  # esquina sureste
	return Rect2(a, b - a)


## Distancia geodésica aproximada (fórmula de haversine), en metros.
static func haversine_m(lon1: float, lat1: float, lon2: float, lat2: float) -> float:
	var p1 := deg_to_rad(lat1)
	var p2 := deg_to_rad(lat2)
	var dp := p2 - p1
	var dl := deg_to_rad(lon2 - lon1)
	var a := sin(dp / 2.0) ** 2 + cos(p1) * cos(p2) * sin(dl / 2.0) ** 2
	return 2.0 * MEAN_EARTH_RADIUS_M * asin(sqrt(a))


static func _mercator_x(lon: float) -> float:
	return EARTH_RADIUS_M * deg_to_rad(lon)


static func _mercator_y(lat: float) -> float:
	var clamped := clampf(lat, -MAX_LATITUDE, MAX_LATITUDE)
	return EARTH_RADIUS_M * log(tan(PI / 4.0 + deg_to_rad(clamped) / 2.0))
