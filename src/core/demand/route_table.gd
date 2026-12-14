class_name RouteTable
extends RefCounted
## Rutas de los pasajeros entre pares de paradas, calculadas una sola vez
## sobre la ServiceNetwork.
##
## Una ruta es una lista de tramos (legs): en cada tramo el pasajero aborda
## un vehículo de un patrón en una parada y desciende en otra. Esta versión
## sólo busca rutas directas (un tramo) en cualquier patrón que sirva el
## origen antes que el destino; el formato ya admite varios tramos para los
## transbordos futuros. Entre varias rutas directas elige la de menor
## distancia a bordo (empate: el patrón de menor índice).

var stop_count := 0
var route_origin := PackedInt32Array()
var route_destination := PackedInt32Array()
## Tramos de la ruta r: [route_leg_start[r], route_leg_start[r + 1]).
var route_leg_start := PackedInt32Array([0])
var leg_pattern := PackedInt32Array()
var leg_board := PackedInt32Array()
var leg_alight := PackedInt32Array()
## Paradas recorridas a bordo en cada ruta (para la longitud de viaje).
var route_stops := PackedInt32Array()
var _route_of := PackedInt32Array()  # origen * stop_count + destino -> ruta o -1


static func build(network: ServiceNetwork) -> RouteTable:
	var rt := RouteTable.new()
	var n := network.stop_count()
	rt.stop_count = n
	rt._route_of.resize(n * n)
	rt._route_of.fill(-1)
	for o in n:
		for d in n:
			if o == d:
				continue
			var best := -1
			var best_cost := INF
			for p in network.pattern_count():
				var a := network.position_in_pattern(p, o)
				var b := network.position_in_pattern(p, d)
				if a < 0 or b <= a:
					continue
				var cost: float = network.pattern_distance[p][b] - network.pattern_distance[p][a]
				if cost < best_cost:
					best_cost = cost
					best = p
			if best < 0:
				continue
			var route := rt.route_origin.size()
			rt.route_origin.append(o)
			rt.route_destination.append(d)
			rt.leg_pattern.append(best)
			rt.leg_board.append(o)
			rt.leg_alight.append(d)
			rt.route_leg_start.append(rt.leg_pattern.size())
			rt.route_stops.append(network.position_in_pattern(best, d) - network.position_in_pattern(best, o))
			rt._route_of[o * n + d] = route
	return rt


## Ruta entre dos paradas (−1 si no hay).
func route_between(origin: int, destination: int) -> int:
	if origin < 0 or destination < 0 or origin >= stop_count or destination >= stop_count:
		return -1
	return _route_of[origin * stop_count + destination]


func route_count() -> int:
	return route_origin.size()


func leg_count(route: int) -> int:
	return route_leg_start[route + 1] - route_leg_start[route]


## Índice global del tramo `leg` (0..leg_count-1) de la ruta.
func leg_index(route: int, leg: int) -> int:
	return route_leg_start[route] + leg


func is_last_leg(route: int, leg: int) -> bool:
	return leg >= leg_count(route) - 1
