class_name RailDemandAdapter
extends RailSimulationListener
## Conecta una RailSimulation con la PassengerSimulation: cada tren es un
## vehículo con la capacidad de su tipo de unidad por su número de vagones,
## y sus salidas de terminal, llegadas y salidas de estación se convierten
## en eventos de pasajeros con el instante exacto del paso.
##
## Es la única pieza que conoce a la vez los trenes y los pasajeros; otro
## medio de transporte (autobús, BRT) tendría su propio adaptador.

var passengers: PassengerSimulation
var vehicle_type: VehicleType
## La simulación ferroviaria no se guarda (la referencia mutua sería un
## ciclo de RefCounted): llega en cada llamada.
## Parada de la red de servicios de cada estación de la línea.
var _stops := PackedInt32Array()
var _pattern_by_direction := {}


func _init(p_passengers: PassengerSimulation, rail_sim: RailSimulation, p_vehicle_type: VehicleType) -> void:
	passengers = p_passengers
	vehicle_type = p_vehicle_type
	var net := passengers.network
	for sid in rail_sim.rail.station_ids:
		var s := net.stop_index(sid)
		assert(s >= 0, "estación %s fuera de la red de servicios" % sid)
		_stops.append(s)
	var line := rail_sim.rail.line_id
	var ids := rail_sim.rail.station_ids
	_pattern_by_direction[LineTrack.FORWARD] = net.pattern_index(ServiceNetwork.pattern_id_for(line, ids[ids.size() - 1]))
	_pattern_by_direction[LineTrack.BACKWARD] = net.pattern_index(ServiceNetwork.pattern_id_for(line, ids[0]))
	rail_sim.add_listener(self)
	on_day_start(rail_sim)


## Instante absoluto (ms) de la simulación ferroviaria.
static func absolute_ms(sim: RailSimulation) -> int:
	return sim.clock.day_index * SimTime.MS_PER_DAY + sim.clock.time_ms


## Índice de vehículo de un tren (el mismo que en fleet.units).
static func vehicle_of(sim: RailSimulation, unit_id: String) -> int:
	var units := sim.fleet.units
	for i in units.size():
		if units[i].id == unit_id:
			return i
	return -1


func stop_of_station(station_index: int) -> int:
	return _stops[station_index]


func on_day_start(sim: RailSimulation) -> void:
	_register_vehicles(sim)
	passengers.reset(absolute_ms(sim), sim.clock.date)


func on_new_day(sim: RailSimulation) -> void:
	# La flota puede haberse recreado (mismos trenes y composición): sólo se
	# actualizan las capacidades.
	var units := sim.fleet.units
	for i in mini(units.size(), passengers.vehicle_count):
		passengers.set_vehicle_capacity(i, vehicle_type.nominal_for(units[i].cars), vehicle_type.maximum_for(units[i].cars))


func on_trip_start(sim: RailSimulation, unit_index: int, unit: TrainUnit) -> void:
	var t := absolute_ms(sim)
	var stop := _stops[sim.rail.origin_index(unit.direction)]
	passengers.set_vehicle_pattern(unit_index, _pattern_by_direction[unit.direction])
	passengers.vehicle_arrival(unit_index, stop, t)
	passengers.vehicle_departure(unit_index, stop, t)


func on_station_arrival(sim: RailSimulation, unit_index: int, unit: TrainUnit) -> void:
	passengers.vehicle_arrival(unit_index, _stops[unit.station_index], absolute_ms(sim))


func on_station_departure(sim: RailSimulation, unit_index: int, unit: TrainUnit) -> void:
	passengers.vehicle_departure(unit_index, _stops[unit.station_index], absolute_ms(sim))


func on_step(sim: RailSimulation) -> void:
	passengers.advance_to(absolute_ms(sim))


func _register_vehicles(sim: RailSimulation) -> void:
	var names := PackedStringArray()
	var nominal := PackedInt32Array()
	var maximum := PackedInt32Array()
	for u in sim.fleet.units:
		names.append(u.id)
		nominal.append(vehicle_type.nominal_for(u.cars))
		maximum.append(vehicle_type.maximum_for(u.cars))
	passengers.set_vehicles(names, nominal, maximum)
