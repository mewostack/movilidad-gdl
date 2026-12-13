class_name TransportNetwork
extends RefCounted
## Registro de líneas y estaciones con consultas de navegación.
##
## Es el punto de acceso a la infraestructura para la presentación. En
## versiones futuras el motor de simulación (Rust/GDExtension) consumirá la
## misma estructura; la UI sólo depende de esta API.

var _lines: Dictionary = {}       # id -> TransitLine (en orden de registro)
var _stations: Dictionary = {}    # id -> Station


## Registra una línea. Devuelve un mensaje de error o "" si tuvo éxito.
func add_line(line: TransitLine) -> String:
	if _lines.has(line.id):
		return "La línea '%s' ya está registrada" % line.id
	for st in line.stations:
		if _stations.has(st.id):
			return "El identificador de estación '%s' ya existe en otra línea" % st.id
	_lines[line.id] = line
	for st in line.stations:
		_stations[st.id] = st
	return ""


func get_lines() -> Array[TransitLine]:
	var out: Array[TransitLine] = []
	out.assign(_lines.values())
	return out


func get_line(line_id: String) -> TransitLine:
	return _lines.get(line_id)


func get_station(station_id: String) -> Station:
	return _stations.get(station_id)


func get_all_stations() -> Array[Station]:
	var out: Array[Station] = []
	for line: TransitLine in _lines.values():
		out.append_array(line.stations)
	return out


func get_previous_station(station: Station) -> Station:
	return get_station(station.previous_station_id) if station and not station.previous_station_id.is_empty() else null


func get_next_station(station: Station) -> Station:
	return get_station(station.next_station_id) if station and not station.next_station_id.is_empty() else null


func line_of(station: Station) -> TransitLine:
	return get_line(station.line_id) if station else null


func is_empty() -> bool:
	return _lines.is_empty()
