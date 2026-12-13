class_name SpeedProfile
extends RefCounted
## Límites de velocidad de una vía recorrida en un sentido, expresados en la
## coordenada de marcha `x` (metros desde la terminal de origen, creciente en
## el sentido de circulación).
##
## Dos orígenes:
## - **Curvas**, calculadas de la geometría real de la vía: el radio R sale
##   del cambio de rumbo a lo largo de una ventana de CURVE_WINDOW_M y el
##   límite es v = √(a·R), con `a` la aceleración lateral admisible
##   (parámetro de operación), redondeado hacia abajo a múltiplos de 5 km/h.
## - **Tramos** configurados entre dos estaciones.
##
## Sólo se guardan las restricciones por debajo de la velocidad de crucero
## (`cap`), como intervalos ordenados y disjuntos. Un tren respeta el límite
## mientras cualquier parte de él esté dentro de la restricción.

const KIND_CURVE := "curva"
const KIND_SECTION := "tramo"
## Resolución del muestreo de la vía (m).
const SAMPLE_STEP_M := 5.0
## Longitud sobre la que se mide el cambio de rumbo (m).
const CURVE_WINDOW_M := 40.0
## Semicuerda para medir el rumbo en un punto (m).
const HEADING_HALF_CHORD_M := 5.0
const LIMIT_STEP_KMH := 5.0
## Límite mínimo por curvatura (km/h).
const MIN_CURVE_LIMIT_KMH := 15.0
## Escalones más cortos que esto se funden con el vecino más restrictivo.
const MIN_RUN_M := 20.0

var from_x: PackedFloat64Array = []
var to_x: PackedFloat64Array = []
var limit_mps: PackedFloat64Array = []
var kinds: PackedStringArray = []


## Límite (km/h) para una curva de radio `radius_m`.
static func curve_limit_kmh(radius_m: float, lateral_accel: float) -> float:
	if is_inf(radius_m):
		return INF
	var v := sqrt(lateral_accel * radius_m) * 3.6
	return maxf(floorf(v / LIMIT_STEP_KMH) * LIMIT_STEP_KMH, MIN_CURVE_LIMIT_KMH)


## Radio de curvatura (m) en cada muestra de la vía (cada SAMPLE_STEP_M desde
## el kilometraje 0). INF en recta y en los extremos, donde la ventana no
## cabe. Depende sólo de la geometría: se calcula una vez por vía.
static func curve_radii(track: LineTrack) -> PackedFloat64Array:
	var n := int(floor(track.length_m / SAMPLE_STEP_M)) + 1
	var radii := PackedFloat64Array()
	radii.resize(n)
	var half := CURVE_WINDOW_M * 0.5
	var margin := half + HEADING_HALF_CHORD_M
	for i in n:
		var s := i * SAMPLE_STEP_M
		if s < margin or s > track.length_m - margin:
			radii[i] = INF
			continue
		var turn := absf(angle_difference(_heading(track, s - half), _heading(track, s + half)))
		radii[i] = CURVE_WINDOW_M / turn if turn > 1e-9 else INF
	return radii


static func _heading(track: LineTrack, s: float) -> float:
	var d := track.point_at(s + HEADING_HALF_CHORD_M) - track.point_at(s - HEADING_HALF_CHORD_M)
	return d.angle()


## Construye el perfil de `track` recorrida en `direction`.
## `radii`: resultado de curve_radii(track). `sections`: tramos en kilometraje
## de la vía, como Vector3(desde_m, hasta_m, límite_kmh).
static func build(track: LineTrack, direction: int, radii: PackedFloat64Array, cap_kmh: float,
		lateral_accel: float, sections: Array[Vector3]) -> SpeedProfile:
	var n := radii.size()
	var curve_raw := PackedFloat64Array()
	curve_raw.resize(n)
	for i in n:
		curve_raw[i] = curve_limit_kmh(radii[i], lateral_accel)
	# Mínimo en ±ventana/2: el límite cubre toda la curva, incluidas sus
	# transiciones.
	var reach := int(round(CURVE_WINDOW_M * 0.5 / SAMPLE_STEP_M))
	var values := PackedFloat64Array()
	values.resize(n)
	var kinds_at := PackedStringArray()
	kinds_at.resize(n)
	for i in n:
		var curve := INF
		for j in range(maxi(i - reach, 0), mini(i + reach, n - 1) + 1):
			curve = minf(curve, curve_raw[j])
		var section := INF
		var s := i * SAMPLE_STEP_M
		for sec in sections:
			if s >= sec.x and s <= sec.y:
				section = minf(section, sec.z)
		var v := minf(curve, section)
		if v < cap_kmh:
			values[i] = v
			kinds_at[i] = KIND_SECTION if section <= curve else KIND_CURVE
		else:
			values[i] = INF
			kinds_at[i] = ""

	# Escalones contiguos de igual límite y origen, en kilometraje.
	var runs: Array[Dictionary] = []
	for i in n:
		if is_inf(values[i]):
			continue
		var a := maxf(i * SAMPLE_STEP_M - SAMPLE_STEP_M * 0.5, 0.0)
		var b := minf(i * SAMPLE_STEP_M + SAMPLE_STEP_M * 0.5, track.length_m)
		if not runs.is_empty():
			var last: Dictionary = runs[-1]
			if absf(last["to"] - a) < 1e-6 and last["v"] == values[i] and last["kind"] == kinds_at[i]:
				last["to"] = b
				continue
		runs.append({"from": a, "to": b, "v": values[i], "kind": kinds_at[i]})
	runs = _absorb_short_runs(runs)

	var p := SpeedProfile.new()
	var ordered := runs if direction == LineTrack.FORWARD else _reversed(runs)
	for r in ordered:
		var x0: float = r["from"] if direction == LineTrack.FORWARD else track.length_m - r["to"]
		var x1: float = r["to"] if direction == LineTrack.FORWARD else track.length_m - r["from"]
		p.from_x.append(x0)
		p.to_x.append(x1)
		p.limit_mps.append(r["v"] / 3.6)
		p.kinds.append(r["kind"])
	return p


## Los escalones cortos intermedios (que no son el mínimo local) adoptan el
## límite de su vecino contiguo más restrictivo, y se funden los iguales,
## hasta que no queda ninguno (cada pasada sólo baja límites: termina).
static func _absorb_short_runs(runs: Array[Dictionary]) -> Array[Dictionary]:
	var changed := true
	while changed:
		changed = false
		for i in runs.size():
			var r := runs[i]
			if r["to"] - r["from"] >= MIN_RUN_M:
				continue
			var best: Dictionary = {}
			for j in [i - 1, i + 1]:
				if j < 0 or j >= runs.size():
					continue
				var nb := runs[j]
				var touching := absf(nb["to"] - r["from"]) < 1e-6 or absf(nb["from"] - r["to"]) < 1e-6
				if touching and nb["v"] < r["v"] and (best.is_empty() or nb["v"] < best["v"]):
					best = nb
			if not best.is_empty():
				r["v"] = best["v"]
				r["kind"] = best["kind"]
				changed = true
		runs = _merge_equal(runs)
	return runs


static func _merge_equal(runs: Array[Dictionary]) -> Array[Dictionary]:
	var merged: Array[Dictionary] = []
	for r in runs:
		if not merged.is_empty():
			var last: Dictionary = merged[-1]
			if absf(last["to"] - r["from"]) < 1e-6 and last["v"] == r["v"] and last["kind"] == r["kind"]:
				last["to"] = r["to"]
				continue
		merged.append(r)
	return merged


static func _reversed(runs: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = runs.duplicate()
	out.reverse()
	return out


func count() -> int:
	return from_x.size()


## Número de restricciones de un origen (KIND_*).
func count_kind(kind: String) -> int:
	var n := 0
	for k in kinds:
		if k == kind:
			n += 1
	return n


## Límite más restrictivo (m/s) en el intervalo [a, b]; INF si no hay.
func min_limit(a: float, b: float) -> float:
	var out := INF
	var i := _first_ending_after(a)
	while i < from_x.size() and from_x[i] <= b:
		out = minf(out, limit_mps[i])
		i += 1
	return out


## Límite en un punto (m/s); INF si no hay restricción.
func limit_at(x: float) -> float:
	return min_limit(x, x)


## Restricciones que empiezan por delante de `front` y a menos de `horizon`
## metros, como pares consecutivos (distancia, límite m/s).
func targets_ahead(front: float, horizon: float) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	var i := _first_ending_after(front)
	while i < from_x.size() and from_x[i] <= front + horizon:
		if from_x[i] > front:
			out.append(from_x[i] - front)
			out.append(limit_mps[i])
		i += 1
	return out


## Índice de la primera restricción que termina en o después de `x`.
func _first_ending_after(x: float) -> int:
	var lo := 0
	var hi := to_x.size()
	while lo < hi:
		var mid := (lo + hi) / 2
		if to_x[mid] < x:
			lo = mid + 1
		else:
			hi = mid
	return lo
