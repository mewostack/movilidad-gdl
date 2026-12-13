class_name RailLine
extends RefCounted
## Infraestructura de operación de una línea de doble vía: las dos vías
## reales (ejes de OpenStreetMap), la vía que recorre cada sentido y los
## andenes de las terminales.
##
## Cada sentido circula por una vía distinta (`running_side` de la
## configuración: por la derecha o por la izquierda mirando en el sentido de
## la marcha). Cada terminal tiene un andén por vía; el cambio de vía en las
## terminales (escape) se resuelve en la propia estación.

## Margen entre el extremo del tren más largo en el andén y el escape (m).
const CROSSOVER_MARGIN_M := 20.0


class BuildResult:
	extends RefCounted
	var rail: RailLine
	var errors: PackedStringArray = []


var line_id: String
var station_ids: PackedStringArray = []
var station_names: PackedStringArray = []
## Las dos vías, en el orden de TransitLine.tracks.
var tracks: Array[LineTrack] = []
## Distancia entre el andén de una terminal y su escape (cambio de vía), en
## metros: un tren que entra o sale por el andén de la otra vía cambia de
## vía a esa distancia. Se fija al configurar (tren más largo + margen).
var crossover_m: float = 0.0
var _radii: Array[PackedFloat64Array] = []
var _running: Dictionary = {}  # sentido -> RunningTrack


static func build(line: TransitLine, projection: GeoProjection) -> BuildResult:
	var result := BuildResult.new()
	if line.tracks.size() != 2:
		result.errors.append("Línea %s: la operación necesita las dos vías (route.tracks)" % line.id)
		return result
	var rail := RailLine.new()
	rail.line_id = line.id
	for geometry in line.tracks:
		var built := LineTrack.build_from_geometry(line, geometry, projection)
		result.errors.append_array(built.errors)
		if built.track:
			rail.tracks.append(built.track)
	if not result.errors.is_empty():
		return result
	rail.station_ids = rail.tracks[0].station_ids
	rail.station_names = rail.tracks[0].station_names
	for t in rail.tracks:
		rail._radii.append(SpeedProfile.curve_radii(t))
	result.rail = rail
	return result


## Errores de la configuración que dependen de la infraestructura
## (estaciones de los límites por tramo).
func config_errors(config: OperationsConfig) -> PackedStringArray:
	var errors := PackedStringArray()
	for entry: Dictionary in config.section_speed_limits:
		for key in ["from", "to"]:
			if not station_ids.has(entry[key]):
				errors.append("Límite por tramo: la estación '%s' no existe en la línea %s" % [entry[key], line_id])
	return errors


## Prepara las vías de circulación (sentido → vía, límites y cantones)
## según la configuración. La configuración debe estar validada.
func configure(config: OperationsConfig) -> void:
	_running.clear()
	var cars := config.cars_per_train()
	crossover_m = config.train_length_m(cars[-1] if not cars.is_empty() else 1) + CROSSOVER_MARGIN_M
	var forward_track := _track_index_on_side(config.running_side, LineTrack.FORWARD)
	for direction in [LineTrack.FORWARD, LineTrack.BACKWARD]:
		var idx := forward_track if direction == LineTrack.FORWARD else 1 - forward_track
		var t := tracks[idx]
		var rt := RunningTrack.create(t, idx, direction, config.max_block_length_m)
		rt.profile = SpeedProfile.build(t, direction, _radii[idx], config.cruise_speed_mps() * 3.6,
			config.lateral_acceleration_mps2, _section_limits(t, config))
		_running[direction] = rt


## Copia que comparte la geometría, configurada con `config` (para
## estimaciones sin tocar la simulación en curso).
func configured(config: OperationsConfig) -> RailLine:
	var copy := RailLine.new()
	copy.line_id = line_id
	copy.station_ids = station_ids
	copy.station_names = station_names
	copy.tracks = tracks
	copy._radii = _radii
	copy.configure(config)
	return copy


func running(direction: int) -> RunningTrack:
	return _running[direction]


func is_configured() -> bool:
	return not _running.is_empty()


## Vía (índice en `tracks`) por la que circula `direction`.
func track_index_for(direction: int) -> int:
	return running(direction).track_index


func station_count() -> int:
	return station_ids.size()


## Índice de la estación terminal en la que empieza un viaje en `direction`.
func origin_index(direction: int) -> int:
	return 0 if direction == LineTrack.FORWARD else station_count() - 1


func destination_index(direction: int) -> int:
	return station_count() - 1 if direction == LineTrack.FORWARD else 0


func is_terminal(station_index: int) -> bool:
	return station_index == 0 or station_index == station_count() - 1


## Kilometraje del andén de la terminal `station_index` sobre la vía `track_index`.
func platform_chainage(station_index: int, track_index: int) -> float:
	return tracks[track_index].station_chainage[station_index]


func length_m(direction: int) -> float:
	return running(direction).length_m


## Kilometraje equivalente en otra vía, medido desde la misma estación
## (para dibujar un tren que cambia de vía al entrar en una terminal).
func chainage_on_track(chainage_m: float, from_track: int, to_track: int, station_index: int) -> float:
	return platform_chainage(station_index, to_track) + (chainage_m - platform_chainage(station_index, from_track))


## Vía y kilometraje en que se dibuja un tren cuyo frente está en
## `chainage_m` (kilometraje de su vía): durante un viaje que empezó en el
## andén de la otra vía, o que termina en él, el tren aparece en la vía del
## andén hasta el escape. Devuelve {"track": int, "chainage": float}.
func display_position(unit: TrainUnit, chainage_m: float) -> Dictionary:
	if unit.is_in_trip() and is_configured():
		var rt := running(unit.direction)
		var x := rt.x_of(chainage_m)
		if unit.origin_platform >= 0 and unit.origin_platform != rt.track_index and x < crossover_m:
			var t := origin_index(unit.direction)
			return {"track": unit.origin_platform, "chainage": chainage_on_track(chainage_m, rt.track_index, unit.origin_platform, t)}
		if unit.reserved_platform >= 0 and unit.reserved_platform != rt.track_index and x > rt.length_m - crossover_m:
			var t := destination_index(unit.direction)
			return {"track": unit.reserved_platform, "chainage": chainage_on_track(chainage_m, rt.track_index, unit.reserved_platform, t)}
	return {"track": unit.track_index, "chainage": chainage_m}


## La vía del lado `side` mirando en el sentido `direction`.
func _track_index_on_side(side: String, direction: int) -> int:
	# Los lados de los datos se miden mirando de la primera a la última
	# estación (sentido FORWARD); en sentido contrario se invierten.
	var wanted := side
	if direction == LineTrack.BACKWARD:
		wanted = TrackGeometry.SIDE_LEFT if side == TrackGeometry.SIDE_RIGHT else TrackGeometry.SIDE_RIGHT
	for i in tracks.size():
		if tracks[i].side == wanted:
			return i
	return 0


## Límites por tramo de la configuración en kilometraje de la vía `t`.
func _section_limits(t: LineTrack, config: OperationsConfig) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for entry: Dictionary in config.section_speed_limits:
		var a := station_ids.find(entry["from"])
		var b := station_ids.find(entry["to"])
		if a < 0 or b < 0:
			continue
		var sa := t.station_chainage[a]
		var sb := t.station_chainage[b]
		out.append(Vector3(minf(sa, sb), maxf(sa, sb), float(entry["max_speed_kmh"])))
	return out
