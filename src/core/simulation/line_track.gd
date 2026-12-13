class_name LineTrack
extends RefCounted
## Eje lineal referenciado (kilometraje en metros) de una vía.
##
## Se construye a partir de la infraestructura ya existente (TransitLine): con
## `build_from_geometry()` sobre una de las vías reales de la doble vía, con
## la estación situada en su punto de parada de esa vía; con `build()` sobre
## el trazado de la línea (eje único). No duplica datos. El kilometraje crece
## de la primera estación (Auditorio en la L1) a la última. Las distancias son
## geodésicas (haversine) para que la cinemática use metros reales; las
## posiciones se devuelven en coordenadas del mundo.

## Sentido de circulación: +1 = hacia la última estación (kilometraje creciente).
const FORWARD := 1
const BACKWARD := -1

var line_id: String
## Identificador y lado de la vía real ("" con el eje único del trazado).
var id: String = ""
var side: String = ""
var length_m: float = 0.0
var station_ids: PackedStringArray = []
var station_names: PackedStringArray = []
## Kilometraje de cada estación (estrictamente creciente).
var station_chainage: PackedFloat64Array = []
var _points: PackedVector2Array = []     # mundo
var _cumulative: PackedFloat64Array = [] # metros hasta cada punto


class BuildResult:
	extends RefCounted
	var track: LineTrack
	var errors: PackedStringArray = []


## Eje único a partir del trazado de la línea; cada estación se proyecta
## desde sus coordenadas.
static func build(line: TransitLine, projection: GeoProjection) -> BuildResult:
	var lonlat: Array = []
	for sec in line.sections:
		var coords: Array = sec.coordinates
		lonlat.append_array(coords if lonlat.is_empty() else coords.slice(1))
	var points: Array = []
	for st in line.stations:
		points.append([st.lon, st.lat])
	return _build(line, lonlat, points, projection, "Línea %s" % line.id)


## Eje de una de las vías reales; cada estación se sitúa en su punto de
## parada sobre esa vía.
static func build_from_geometry(line: TransitLine, geometry: TrackGeometry, projection: GeoProjection) -> BuildResult:
	var points: Array = []
	for stop in geometry.stops:
		points.append([stop["lon"], stop["lat"]])
	var result := _build(line, geometry.coordinates(), points, projection, "Línea %s, vía %s" % [line.id, geometry.id])
	if result.track:
		result.track.id = geometry.id
		result.track.side = geometry.side
	return result


static func _build(line: TransitLine, lonlat: Array, station_points: Array, projection: GeoProjection, ctx: String) -> BuildResult:
	var result := BuildResult.new()
	var track := LineTrack.new()
	track.line_id = line.id
	if lonlat.size() < 2:
		result.errors.append("%s: trazado vacío" % ctx)
		return result
	if station_points.size() != line.stations.size():
		result.errors.append("%s: %d puntos de parada para %d estaciones" % [ctx, station_points.size(), line.stations.size()])
		return result
	var acc := 0.0
	for i in lonlat.size():
		var p: Array = lonlat[i]
		if i > 0:
			var q: Array = lonlat[i - 1]
			acc += GeoProjection.haversine_m(q[0], q[1], p[0], p[1])
		track._points.append(projection.project(p[0], p[1]))
		track._cumulative.append(acc)
	track.length_m = acc

	for i in line.stations.size():
		var st := line.stations[i]
		var p: Array = station_points[i]
		track.station_ids.append(st.id)
		track.station_names.append(st.name)
		track.station_chainage.append(track._project_chainage(projection.project(p[0], p[1])))
	for i in range(1, track.station_chainage.size()):
		if track.station_chainage[i] <= track.station_chainage[i - 1]:
			result.errors.append("%s: la estación %s no avanza sobre el trazado" % [ctx, track.station_names[i]])
	if result.errors.is_empty():
		result.track = track
	return result


func station_count() -> int:
	return station_ids.size()


## Índice de la estación terminal en la que empieza un viaje en `direction`.
func origin_index(direction: int) -> int:
	return 0 if direction == FORWARD else station_count() - 1


func destination_index(direction: int) -> int:
	return station_count() - 1 if direction == FORWARD else 0


## Posición en el mundo correspondiente a un kilometraje.
func point_at(chainage_m: float) -> Vector2:
	var i := _segment_index(chainage_m)
	var seg := _cumulative[i + 1] - _cumulative[i]
	var t := 0.0 if seg <= 0.0 else clampf((chainage_m - _cumulative[i]) / seg, 0.0, 1.0)
	return _points[i].lerp(_points[i + 1], t)


## Dirección unitaria (mundo) del trazado en sentido de kilometraje creciente.
func tangent_at(chainage_m: float) -> Vector2:
	var i := _segment_index(chainage_m)
	var d := _points[i + 1] - _points[i]
	return d.normalized() if d.length_squared() > 0.0 else Vector2.RIGHT


## Puntos del eje (mundo) y kilometraje acumulado de cada uno.
func points() -> PackedVector2Array:
	return _points


func cumulative() -> PackedFloat64Array:
	return _cumulative


func _segment_index(chainage_m: float) -> int:
	var s := clampf(chainage_m, 0.0, length_m)
	var lo := 0
	var hi := _cumulative.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if _cumulative[mid] <= s:
			lo = mid
		else:
			hi = mid
	return lo


func _project_chainage(world: Vector2) -> float:
	var best_d := INF
	var best_s := 0.0
	for i in range(1, _points.size()):
		var c := Geometry2D.get_closest_point_to_segment(world, _points[i - 1], _points[i])
		var d := c.distance_squared_to(world)
		if d < best_d:
			best_d = d
			var seg_world := _points[i - 1].distance_to(_points[i])
			var t := 0.0 if seg_world <= 0.0 else _points[i - 1].distance_to(c) / seg_world
			best_s = _cumulative[i - 1] + t * (_cumulative[i] - _cumulative[i - 1])
	return best_s
