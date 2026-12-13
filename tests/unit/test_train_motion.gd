extends TestCase
## Cinemática: parada exacta, límites de velocidad y estimación de tiempo.

const DT := 0.1
const CRUISE := 12.5
const ACC := 0.9
const DEC := 0.9


func _simulate(distance: float) -> Dictionary:
	var remaining := distance
	var speed := 0.0
	var t := 0.0
	var max_speed := 0.0
	while true:
		var s := TrainMotion.step(remaining, speed, DT, CRUISE, ACC, DEC)
		if s.distance_m < 0.0 or s.distance_m > remaining + 1e-9:
			return {"error": "avance inválido"}
		remaining -= s.distance_m
		speed = s.speed_mps
		max_speed = maxf(max_speed, speed)
		t += DT
		if s.arrived:
			break
		if t > 3600.0:
			return {"error": "no llega"}
	return {"time": t, "remaining": remaining, "max_speed": max_speed}


func test_stops_exactly_without_overshoot() -> void:
	for d in [5.0, 60.0, 250.0, 840.0, 1534.0]:
		var r := _simulate(d)
		assert_false(r.has("error"), "distancia %s: %s" % [d, r.get("error", "")])
		assert_almost_eq(r["remaining"], 0.0, 1e-6, "parada exacta a %s m" % d)


func test_never_exceeds_cruise_speed() -> void:
	assert_true(_simulate(2000.0)["max_speed"] <= CRUISE + 1e-9)


func test_short_distance_does_not_reach_cruise() -> void:
	assert_true(_simulate(60.0)["max_speed"] < CRUISE)


func test_time_estimate_matches_integration() -> void:
	for d in [100.0, 840.0, 1500.0]:
		var analytic := TrainMotion.time_to_stop(d, 0.0, CRUISE, ACC, DEC)
		assert_almost_eq(_simulate(d)["time"], analytic, analytic * 0.02 + 0.3, "ETA a %s m" % d)


func test_time_estimate_while_moving() -> void:
	assert_almost_eq(TrainMotion.time_to_stop(500.0, CRUISE, CRUISE, ACC, DEC), (500.0 - CRUISE * CRUISE / (2 * DEC)) / CRUISE + CRUISE / DEC, 0.01)
	assert_eq(TrainMotion.time_to_stop(0.0, 0.0, CRUISE, ACC, DEC), 0.0)
