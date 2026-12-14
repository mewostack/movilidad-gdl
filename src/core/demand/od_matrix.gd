class_name OdMatrix
extends RefCounted
## Matriz origen-destino de un perfil de día: viajes deseados entre pares
## de paradas en cada franja horaria, con su distribución temporal.
##
## Se guarda como lista de relaciones en arreglos paralelos (una relación =
## origen, destino, franja, viajes, distribución, procedencia). Se calcula
## una vez por día a partir del escenario; nunca durante la simulación.
## Nunca contiene relaciones con el mismo origen y destino.

const SOURCE_GRAVITY := 0    ## repartida por el modelo gravitacional
const SOURCE_EXPLICIT := 1   ## relación explícita del escenario

var day_profile := 0
var day_profile_id := ""
var origin := PackedInt32Array()
var destination := PackedInt32Array()
var band := PackedInt32Array()
var trips := PackedFloat64Array()
var distribution := PackedInt32Array()
var source := PackedInt32Array()
## Viajes del escenario sin ruta posible en la red (no se generan).
var unroutable_trips := 0.0


## Construye la matriz del perfil `profile_index` del escenario sobre la red,
## con la demanda multiplicada por `intensity`.
static func build(scenario: DemandScenario, profile_index: int, network: ServiceNetwork, routes: RouteTable, intensity: float) -> OdMatrix:
	var m := OdMatrix.new()
	var profile := scenario.day_profiles[profile_index]
	m.day_profile = profile_index
	m.day_profile_id = profile.id
	if scenario.model == "gravitacional":
		_add_gravity(m, scenario, profile, network, routes, intensity)
	for rel in scenario.relations:
		if not rel.day_profile.is_empty() and rel.day_profile != profile.id:
			continue
		var o := network.stop_index(rel.from_id)
		var d := network.stop_index(rel.to_id)
		var value := rel.trips * intensity
		if value <= 0.0:
			continue
		if routes.route_between(o, d) < 0:
			m.unroutable_trips += value
			continue
		var dist := rel.distribution if rel.distribution >= 0 else scenario.bands[rel.band].distribution
		m.add(o, d, rel.band, value, dist, SOURCE_EXPLICIT)
	return m


## Reparto de cada franja: T_od = T × Pₒ·A_d·f(k) / Σ(P·A·f), con Pₒ y A_d
## los pesos de generación y atracción de la estación por el multiplicador de
## su perfil en la franja, y f(k) = k^α·e^(−βk) la impedancia por número de
## paradas recorridas.
static func _add_gravity(m: OdMatrix, scenario: DemandScenario, profile: DemandScenario.DayProfile,
		network: ServiceNetwork, routes: RouteTable, intensity: float) -> void:
	var stops := PackedInt32Array()
	var demand: Array[DemandScenario.StationDemand] = []
	for sd in scenario.stations:
		var s := network.stop_index(sd.station_id)
		if s >= 0:
			stops.append(s)
			demand.append(sd)
	for b in scenario.bands.size():
		var band_total := profile.daily_trips * profile.shares[b] * intensity
		if band_total <= 0.0:
			continue
		var pairs := PackedInt32Array()
		var weights := PackedFloat64Array()
		var sum := 0.0
		for i in stops.size():
			var sp_o := scenario.station_profiles[demand[i].profile]
			var p := demand[i].generation * sp_o.generation[b]
			if p <= 0.0:
				continue
			for j in stops.size():
				if i == j:
					continue
				var route := routes.route_between(stops[i], stops[j])
				if route < 0:
					continue
				var sp_d := scenario.station_profiles[demand[j].profile]
				var a := demand[j].attraction * sp_d.attraction[b]
				var k := float(routes.route_stops[route])
				var w := p * a * pow(k, scenario.trip_length_alpha) * exp(-scenario.trip_length_beta * k)
				if w <= 0.0:
					continue
				pairs.append(i)
				pairs.append(j)
				weights.append(w)
				sum += w
		if sum <= 0.0:
			m.unroutable_trips += band_total
			continue
		var dist := scenario.bands[b].distribution
		for n in weights.size():
			m.add(stops[pairs[2 * n]], stops[pairs[2 * n + 1]], b, band_total * weights[n] / sum, dist, SOURCE_GRAVITY)


func add(o: int, d: int, p_band: int, p_trips: float, p_distribution: int, p_source: int) -> void:
	assert(o != d, "relación con el mismo origen y destino")
	origin.append(o)
	destination.append(d)
	band.append(p_band)
	trips.append(p_trips)
	distribution.append(p_distribution)
	source.append(p_source)


func relation_count() -> int:
	return origin.size()


func total_trips() -> float:
	var t := 0.0
	for v in trips:
		t += v
	return t


func trips_between(o: int, d: int) -> float:
	var t := 0.0
	for i in origin.size():
		if origin[i] == o and destination[i] == d:
			t += trips[i]
	return t


func trips_from(o: int) -> float:
	var t := 0.0
	for i in origin.size():
		if origin[i] == o:
			t += trips[i]
	return t


func trips_to(d: int) -> float:
	var t := 0.0
	for i in origin.size():
		if destination[i] == d:
			t += trips[i]
	return t


func band_trips(b: int) -> float:
	var t := 0.0
	for i in origin.size():
		if band[i] == b:
			t += trips[i]
	return t
