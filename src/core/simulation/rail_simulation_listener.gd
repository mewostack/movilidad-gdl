class_name RailSimulationListener
extends RefCounted
## Observador de RailSimulation (clase base sin efectos). Permite que otros
## módulos del núcleo (p. ej. la demanda de pasajeros) reaccionen a los
## hechos de la operación sin que la simulación ferroviaria los conozca.
##
## Todas las llamadas ocurren dentro de un paso fijo, con el reloj ya en el
## instante del paso; `unit_index` es el índice del tren en `sim.fleet.units`.


## Al terminar reset_day() (inicio de un día de simulación).
func on_day_start(_sim: RailSimulation) -> void:
	pass


## Al pasar la medianoche (la flota puede haberse recompuesto).
func on_new_day(_sim: RailSimulation) -> void:
	pass


## Un tren empieza un viaje en su terminal de origen.
func on_trip_start(_sim: RailSimulation, _unit_index: int, _unit: TrainUnit) -> void:
	pass


## Un tren llega a una estación (intermedia o terminal de destino).
func on_station_arrival(_sim: RailSimulation, _unit_index: int, _unit: TrainUnit) -> void:
	pass


## Un tren sale de una estación intermedia tras su permanencia.
func on_station_departure(_sim: RailSimulation, _unit_index: int, _unit: TrainUnit) -> void:
	pass


## Al final de cada paso fijo.
func on_step(_sim: RailSimulation) -> void:
	pass
