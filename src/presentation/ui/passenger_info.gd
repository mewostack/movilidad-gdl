class_name PassengerInfo
extends RefCounted
## Información visible de los pasajeros (textos y valores ya preparados para
## la interfaz) a partir de una PassengerSimulation. Funciones puras: no
## modifican la simulación y no conocen los nodos de la interfaz.

## Colores de estado para los niveles de servicio (de menor a mayor carga).
## Siempre acompañan una etiqueta: el color nunca es la única señal.
const LEVEL_COLORS: Array[Color] = [Color("#0aac23"), Color("#fbb315"), Color("#f18a59"), Color("#dc3c3d")]
## Series de las gráficas (orden categórico fijo, modo oscuro).
const SERIES_COLORS: Array[Color] = [Color("#338ced"), Color("#e76624"), Color("#00a888"), Color("#d28e05")]
## Destinos mostrados en la ficha de estación (el resto se agrupa en «Otros»).
const TOP_DESTINATIONS := 5


## Color del nivel `index` de una escala de `count` niveles.
static func level_color(index: int, count: int) -> Color:
	if count <= 1:
		return LEVEL_COLORS[0]
	var k := int(round(float(index) * (LEVEL_COLORS.size() - 1) / float(count - 1)))
	return LEVEL_COLORS[clampi(k, 0, LEVEL_COLORS.size() - 1)]


## «145,000»: separador de miles con coma.
static func format_count(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


## «2:51 min» a partir de segundos.
static func format_wait(seconds: float) -> String:
	if seconds <= 0.0:
		return "—"
	return "%s min" % SimTime.format_duration(seconds)


static func format_percent(ratio: float) -> String:
	return "%.0f %%" % (ratio * 100.0)


## Indicadores generales del día.
static func overview(ps: PassengerSimulation) -> Dictionary:
	var st := ps.stats
	var generated := st.generated
	var completed_ratio := float(st.completed) / generated if generated > 0 else 0.0
	return {
		"generated": generated,
		"transported": st.boarded,
		"completed": st.completed,
		"waiting": ps.waiting_total(),
		"in_transit": ps.onboard_total(),
		"unserved": st.unserved,
		"average_wait_s": st.average_wait_s(),
		"completed_ratio": completed_ratio,
		"day_demand": st.expected_day_demand,
		"profile": st.day_profile_name,
		"fields": {
			"generated": format_count(generated),
			"transported": format_count(st.boarded),
			"completed": format_count(st.completed),
			"waiting": format_count(ps.waiting_total()),
			"in_transit": format_count(ps.onboard_total()),
			"average_wait": format_wait(st.average_wait_s()),
			"completed_ratio": format_percent(completed_ratio) if generated > 0 else "—",
			"day_demand": "%s (%s)" % [format_count(int(round(st.expected_day_demand))), st.day_profile_name.to_lower()],
		},
	}


## Ficha de pasajeros de una parada.
static func station(ps: PassengerSimulation, stop: int) -> Dictionary:
	var st := ps.stats
	var level := ps.station_level(stop)
	var levels := ps.scenario.station_levels
	# Espera por sentido.
	var by_direction: Array[Dictionary] = []
	var by_pattern := ps.waiting_by_pattern(stop)
	for p: int in by_pattern:
		by_direction.append({"label": _direction_label(ps.network, p), "value": int(by_pattern[p])})
	by_direction.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.label < b.label)
	# Destinos: los principales y el resto agrupado.
	var by_dest := ps.waiting_by_destination(stop)
	var dests: Array[Dictionary] = []
	for d: int in by_dest:
		dests.append({"label": ps.network.stop_names[d], "value": int(by_dest[d])})
	dests.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.value > b.value or (a.value == b.value and a.label < b.label))
	if dests.size() > TOP_DESTINATIONS + 1:
		var rest := 0
		for i in range(TOP_DESTINATIONS, dests.size()):
			rest += int(dests[i].value)
		var others := dests.size() - TOP_DESTINATIONS
		dests.resize(TOP_DESTINATIONS)
		dests.append({"label": "Otros %d destinos" % others, "value": rest})
	var waiting := ps.waiting_at(stop)
	return {
		"waiting": waiting,
		"level": level,
		"level_name": levels[level].name,
		"level_color": level_color(level, levels.size()),
		"ratio": ps.station_ratio(stop),
		"by_direction": by_direction,
		"destinations": dests,
		"fields": {
			"waiting": format_count(waiting),
			"saturation": levels[level].name,
			"saturation_detail": "Andén más cargado: %.1f veces la capacidad nominal media de un tren" % ps.station_ratio(stop),
			"average_wait": format_wait(st.stop_average_wait_s(stop)),
			"max_wait": format_wait(st.stop_wait_max_ms[stop] / 1000.0),
			"arrived": format_count(st.stop_arrived[stop]),
			"served": format_count(st.stop_boarded[stop]),
			"alighted": format_count(st.stop_alighted[stop]),
			"denied": format_count(st.stop_denied[stop]),
			"unserved": format_count(st.stop_unserved[stop]),
			"peak": format_count(st.stop_peak_waiting[stop]),
		},
	}


## Ficha de pasajeros de un vehículo.
static func train(ps: PassengerSimulation, v: int) -> Dictionary:
	var load := ps.vehicle_load(v)
	var nominal := ps.vehicle_nominal[v]
	var maximum := ps.vehicle_maximum[v]
	var level := ps.vehicle_level(v)
	var levels := ps.scenario.vehicle_levels
	var ratio := ps.vehicle_ratio(v)
	return {
		"load": load,
		"nominal": nominal,
		"maximum": maximum,
		"ratio": ratio,
		"level": level,
		"level_name": levels[level].name,
		"level_color": level_color(level, levels.size()),
		"fields": {
			"onboard": format_count(load),
			"occupancy": "%s · %s" % [format_percent(ratio), levels[level].name],
			"capacity": "%s nominal · %s máxima" % [format_count(nominal), format_count(maximum)],
			"available": "%s hasta la nominal · %s hasta la máxima" % [format_count(maxi(nominal - load, 0)), format_count(maxi(maximum - load, 0))],
			"last_stop": "+%d suben · −%d bajan" % [ps.vehicle_last_boarded[v], ps.vehicle_last_alighted[v]],
			"day_total": "%s subieron · %s bajaron" % [format_count(ps.vehicle_boarded[v]), format_count(ps.vehicle_alighted[v])],
		},
	}


## Esperando y color de nivel por estación (para el mapa y la lista).
static func station_markers(ps: PassengerSimulation) -> Dictionary:
	var out := {}
	var count := ps.scenario.station_levels.size()
	for s in ps.network.stop_count():
		out[ps.network.stop_ids[s]] = {"waiting": ps.waiting_at(s), "color": level_color(ps.station_level(s), count),
			"level": ps.scenario.station_levels[ps.station_level(s)].name}
	return out


## Color de ocupación por vehículo (para el mapa).
static func vehicle_markers(ps: PassengerSimulation) -> Dictionary:
	var out := {}
	var count := ps.scenario.vehicle_levels.size()
	for v in ps.vehicle_count:
		out[ps.vehicle_names[v]] = {"ratio": ps.vehicle_ratio(v), "color": level_color(ps.vehicle_level(v), count),
			"fill": float(ps.vehicle_load(v)) / maxi(ps.vehicle_maximum[v], 1)}
	return out


## Series por hora para las gráficas de estadísticas.
static func hourly(ps: PassengerSimulation) -> Dictionary:
	var st := ps.stats
	var demand := PackedFloat64Array()
	var transported := PackedFloat64Array()
	var occupancy := PackedFloat64Array()
	var wait := PackedFloat64Array()
	for h in 24:
		demand.append(st.hourly_generated[h])
		transported.append(st.hourly_boarded[h])
		occupancy.append(st.hourly_average_occupancy(h) * 100.0 if st.hourly_occupancy_samples[h] > 0 else NAN)
		wait.append(st.hourly_average_wait_s(h) / 60.0 if st.hourly_boarded[h] > 0 else NAN)
	return {"demand": demand, "transported": transported, "occupancy": occupancy, "wait": wait}


## Paradas ordenadas por un indicador (las `n` primeras).
static func top_stations(ps: PassengerSimulation, values: PackedInt64Array, n: int) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for s in values.size():
		if values[s] > 0:
			rows.append({"label": ps.network.stop_names[s], "value": int(values[s])})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.value > b.value or (a.value == b.value and a.label < b.label))
	if rows.size() > n:
		rows.resize(n)
	return rows


static func _direction_label(network: ServiceNetwork, pattern: int) -> String:
	var stops := network.pattern_stops[pattern]
	return "Hacia %s" % network.stop_names[stops[stops.size() - 1]]
