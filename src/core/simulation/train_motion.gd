class_name TrainMotion
extends RefCounted
## Cinemática ferroviaria simplificada y determinista: aceleración constante
## hasta la velocidad de crucero, crucero y frenado hasta detenerse
## exactamente en el punto de parada (nunca lo rebasa).

## Distancia por debajo de la cual se considera que el tren llegó (m).
const ARRIVAL_EPSILON_M := 0.01


## Resultado de un paso de integración.
class Step:
	extends RefCounted
	var distance_m: float = 0.0   ## avance en este paso (>= 0)
	var speed_mps: float = 0.0    ## velocidad al final del paso
	var arrived: bool = false


## Avanza `dt` segundos hacia un punto de parada situado a `remaining_m`.
static func step(remaining_m: float, speed: float, dt: float, cruise: float, accel: float, decel: float) -> Step:
	var r := Step.new()
	if remaining_m <= ARRIVAL_EPSILON_M:
		r.distance_m = maxf(remaining_m, 0.0)
		r.arrived = true
		return r
	if speed > 0.0 and speed * speed / (2.0 * decel) >= remaining_m:
		# Fase de frenado: deceleración exacta para parar en el punto.
		var needed := speed * speed / (2.0 * remaining_m)
		var v_new := speed - needed * dt
		if v_new <= 0.0:
			r.distance_m = remaining_m
			r.arrived = true
			return r
		r.speed_mps = v_new
		r.distance_m = minf((speed + v_new) * 0.5 * dt, remaining_m)
	else:
		# Aceleración/crucero, sin superar la velocidad desde la que aún se
		# puede frenar a tiempo: v²/(2b) + (v0 + v)·dt/2 <= d.
		var v_new := minf(speed + accel * dt, cruise)
		var qa := 1.0 / (2.0 * decel)
		var qb := dt * 0.5
		var qc := speed * dt * 0.5 - remaining_m
		var v_limit := (-qb + sqrt(maxf(qb * qb - 4.0 * qa * qc, 0.0))) / (2.0 * qa)
		v_new = clampf(minf(v_new, v_limit), 0.0, cruise)
		r.speed_mps = v_new
		r.distance_m = minf((speed + v_new) * 0.5 * dt, remaining_m)
	if remaining_m - r.distance_m <= ARRIVAL_EPSILON_M and r.speed_mps < 0.5:
		r.distance_m = remaining_m
		r.speed_mps = 0.0
		r.arrived = true
	return r


## Tiempo estimado (s) para recorrer `distance_m` desde `speed` y detenerse.
## Fórmula analítica del perfil trapezoidal/triangular (para mostrar ETA).
static func time_to_stop(distance_m: float, speed: float, cruise: float, accel: float, decel: float) -> float:
	if distance_m <= ARRIVAL_EPSILON_M:
		return 0.0
	if speed > 0.0 and speed * speed / (2.0 * decel) >= distance_m:
		return 2.0 * distance_m / speed
	# Velocidad pico si no hubiera límite: acelerar de v0 a vp y frenar a 0.
	var vp := sqrt((distance_m + speed * speed / (2.0 * accel)) / (1.0 / (2.0 * accel) + 1.0 / (2.0 * decel)))
	if vp <= cruise:
		return (vp - speed) / accel + vp / decel
	var d_acc := (cruise * cruise - speed * speed) / (2.0 * accel)
	var d_dec := cruise * cruise / (2.0 * decel)
	return (cruise - speed) / accel + (distance_m - d_acc - d_dec) / cruise + cruise / decel
