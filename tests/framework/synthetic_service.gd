class_name SyntheticService
extends RefCounted
## Servicio de prueba para el modelo de pasajeros sin trenes ni vías: en
## cada patrón de la red salen vehículos cada `headway_ms` y recorren sus
## paradas con tiempos fijos. Programa de antemano todas las llegadas y
## salidas del día como eventos de la PassengerSimulation.

var passengers: PassengerSimulation
var headway_ms := 360_000
var run_ms := 120_000        ## entre paradas consecutivas
var dwell_ms := 25_000
var first_departure_ms := 5 * SimTime.MS_PER_HOUR
var last_departure_ms := 23 * SimTime.MS_PER_HOUR
var nominal := 480
var maximum := 715
var trips := 0


func _init(p_passengers: PassengerSimulation) -> void:
	passengers = p_passengers


## Registra los vehículos, reinicia la simulación en `start_ms` y programa
## el servicio del día.
func start(start_ms: int, date: String = "2027-01-04") -> void:
	var net := passengers.network
	var names := PackedStringArray()
	var nom := PackedInt32Array()
	var mx := PackedInt32Array()
	var pools: Array[PackedInt32Array] = []
	for p in net.pattern_count():
		var stops := net.pattern_stops[p].size()
		var trip_ms := (stops - 1) * run_ms + (stops - 2) * dwell_ms
		var pool := PackedInt32Array()
		for i in int(ceil(float(trip_ms) / headway_ms)) + 1:
			pool.append(names.size())
			names.append("%s-V%02d" % [net.pattern_ids[p], i + 1])
			nom.append(nominal)
			mx.append(maximum)
		pools.append(pool)
	passengers.set_vehicles(names, nom, mx)
	passengers.reset(start_ms, date)
	trips = 0
	for p in net.pattern_count():
		for v in pools[p]:
			passengers.set_vehicle_pattern(v, p)
		var seq := net.pattern_stops[p]
		var k := 0
		var t0 := first_departure_ms
		while t0 <= last_departure_ms:
			if t0 >= start_ms:
				var v: int = pools[p][k % pools[p].size()]
				var t := t0
				for i in seq.size():
					passengers.vehicle_arrival(v, seq[i], t)
					if i < seq.size() - 1:
						var dep := t if i == 0 else t + dwell_ms
						passengers.vehicle_departure(v, seq[i], dep)
						t = dep + run_ms
				trips += 1
			k += 1
			t0 += headway_ms
