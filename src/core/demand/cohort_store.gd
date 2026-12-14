class_name CohortStore
extends RefCounted
## Grupos de pasajeros (Passenger Cohorts) en estructura de arreglos.
##
## Un grupo reúne pasajeros con la misma ruta, el mismo tramo pendiente y
## el mismo estado. Cada campo es un arreglo empaquetado indexado por la
## ranura del grupo; las ranuras libres se reutilizan. No existe un objeto
## por pasajero ni por grupo.
##
## Los grupos que esperan en un andén o viajan en un vehículo forman listas
## doblemente enlazadas (andén = cola FIFO; vehículo = pasajeros a bordo).
## Cada lista lleva la suma de sus pasajeros, de modo que los contadores
## nunca se recalculan.
##
## Origen, destino y modo no se guardan: se derivan de la ruta
## (RouteTable) y del patrón del tramo; así no hay datos redundantes.
##
## Conservación: los pasajeros sólo nacen en create() y sólo cambian de
## estado; split() y merge_into() reparten o juntan sin crear ni destruir.
## Por eso, en todo momento, generados = Σ pasajeros por estado.

enum State { GENERATED, WAITING, BOARDING, TRAVELING, COMPLETED, UNSERVED }
const STATE_NAMES := ["Generated", "Waiting", "Boarding", "Traveling", "Completed", "Unserved"]
const STATE_COUNT := 6
const NONE := -1

## Campos por ranura.
var ids := PackedInt32Array()          ## identificador único (no se reutiliza)
var route := PackedInt32Array()
var leg := PackedInt32Array()          ## tramo pendiente o en curso
var state := PackedInt32Array()
var count := PackedInt32Array()
var list := PackedInt32Array()         ## lista a la que pertenece (andén o vehículo) o NONE
var prev := PackedInt32Array()
var next := PackedInt32Array()
var generated_first_ms := PackedInt64Array()  ## generación del primer integrante
var generated_sum_ms := PackedInt64Array()    ## Σ instantes de generación
var arrival_first_ms := PackedInt64Array()    ## llegada al andén del primero
var arrival_sum_ms := PackedInt64Array()      ## Σ instantes de llegada al andén
var wait_total_ms := PackedInt64Array()       ## espera acumulada de todos los integrantes

## Listas.
var list_head := PackedInt32Array()
var list_tail := PackedInt32Array()
var list_pax := PackedInt64Array()
var list_cohorts := PackedInt32Array()

## Pasajeros por estado (COMPLETED y UNSERVED son acumulados: sus grupos se
## liberan al terminar).
var state_pax := PackedInt64Array()
var generated_pax := 0
var alive_cohorts := 0
var peak_alive_cohorts := 0
var cohorts_created := 0
var merges := 0
var splits := 0

var _free := PackedInt32Array()
var _next_id := 1


func _init() -> void:
	clear(0)


func clear(list_count: int) -> void:
	ids = PackedInt32Array()
	route = PackedInt32Array()
	leg = PackedInt32Array()
	state = PackedInt32Array()
	count = PackedInt32Array()
	list = PackedInt32Array()
	prev = PackedInt32Array()
	next = PackedInt32Array()
	generated_first_ms = PackedInt64Array()
	generated_sum_ms = PackedInt64Array()
	arrival_first_ms = PackedInt64Array()
	arrival_sum_ms = PackedInt64Array()
	wait_total_ms = PackedInt64Array()
	list_head = PackedInt32Array()
	list_tail = PackedInt32Array()
	list_pax = PackedInt64Array()
	list_cohorts = PackedInt32Array()
	ensure_lists(list_count)
	state_pax = PackedInt64Array()
	state_pax.resize(STATE_COUNT)
	generated_pax = 0
	alive_cohorts = 0
	peak_alive_cohorts = 0
	cohorts_created = 0
	merges = 0
	splits = 0
	_free = PackedInt32Array()
	_next_id = 1


## Asegura que existan al menos `n` listas.
func ensure_lists(n: int) -> void:
	var old := list_head.size()
	if n <= old:
		return
	list_head.resize(n)
	list_tail.resize(n)
	list_pax.resize(n)
	list_cohorts.resize(n)
	for i in range(old, n):
		list_head[i] = NONE
		list_tail[i] = NONE
		list_pax[i] = 0
		list_cohorts[i] = 0


func capacity() -> int:
	return ids.size()


# --- Ciclo de vida ------------------------------------------------------------

## Crea un grupo de `n` pasajeros recién generados (no enlazado).
func create(p_route: int, n: int, generated_ms: int) -> int:
	assert(n > 0)
	var slot := _alloc()
	route[slot] = p_route
	leg[slot] = 0
	state[slot] = State.GENERATED
	count[slot] = n
	generated_first_ms[slot] = generated_ms
	generated_sum_ms[slot] = generated_ms * n
	arrival_first_ms[slot] = 0
	arrival_sum_ms[slot] = 0
	wait_total_ms[slot] = 0
	generated_pax += n
	state_pax[State.GENERATED] += n
	cohorts_created += 1
	return slot


## Libera un grupo terminado (completado o no atendido). Debe estar fuera
## de toda lista.
func release(slot: int) -> void:
	assert(list[slot] == NONE, "el grupo sigue en una lista")
	assert(state[slot] == State.COMPLETED or state[slot] == State.UNSERVED, "sólo se liberan grupos terminados")
	ids[slot] = 0
	count[slot] = 0
	_free.append(slot)
	alive_cohorts -= 1


func is_alive(slot: int) -> bool:
	return slot >= 0 and slot < ids.size() and ids[slot] != 0


func set_state(slot: int, new_state: int) -> void:
	var n := count[slot]
	state_pax[state[slot]] -= n
	state_pax[new_state] += n
	state[slot] = new_state


## Registra la llegada al andén de todos los integrantes en `t_ms`.
func set_arrival(slot: int, t_ms: int) -> void:
	arrival_first_ms[slot] = t_ms
	arrival_sum_ms[slot] = t_ms * count[slot]


## Espera total (ms·pasajero) de los integrantes si abordan en `t_ms`.
func pending_wait_ms(slot: int, t_ms: int) -> int:
	return t_ms * count[slot] - arrival_sum_ms[slot]


func add_wait(slot: int, wait_ms: int) -> void:
	wait_total_ms[slot] += wait_ms


# --- Listas ---------------------------------------------------------------

func link_back(slot: int, l: int) -> void:
	assert(list[slot] == NONE)
	list[slot] = l
	prev[slot] = list_tail[l]
	next[slot] = NONE
	if list_tail[l] != NONE:
		next[list_tail[l]] = slot
	else:
		list_head[l] = slot
	list_tail[l] = slot
	list_pax[l] += count[slot]
	list_cohorts[l] += 1


func unlink(slot: int) -> void:
	var l := list[slot]
	assert(l != NONE)
	var p := prev[slot]
	var n := next[slot]
	if p != NONE:
		next[p] = n
	else:
		list_head[l] = n
	if n != NONE:
		prev[n] = p
	else:
		list_tail[l] = p
	list[slot] = NONE
	prev[slot] = NONE
	next[slot] = NONE
	list_pax[l] -= count[slot]
	list_cohorts[l] -= 1


## Inserta `slot` justo antes de `before` (en la lista de este).
func link_before(slot: int, before: int) -> void:
	var l := list[before]
	assert(list[slot] == NONE and l != NONE)
	var p := prev[before]
	list[slot] = l
	prev[slot] = p
	next[slot] = before
	prev[before] = slot
	if p != NONE:
		next[p] = slot
	else:
		list_head[l] = slot
	list_pax[l] += count[slot]
	list_cohorts[l] += 1


# --- División y fusión -------------------------------------------------------

## Separa `k` pasajeros (0 < k < count) en un grupo nuevo con la misma ruta,
## tramo y estado, fuera de toda lista. Las sumas de tiempos se reparten en
## proporción; los totales por estado no cambian.
func split(slot: int, k: int) -> int:
	var n := count[slot]
	assert(k > 0 and k < n, "división inválida")
	var part := _alloc()
	route[part] = route[slot]
	leg[part] = leg[slot]
	state[part] = state[slot]
	count[part] = k
	generated_first_ms[part] = generated_first_ms[slot]
	arrival_first_ms[part] = arrival_first_ms[slot]
	var g := generated_sum_ms[slot] * k / n
	var a := arrival_sum_ms[slot] * k / n
	var w := wait_total_ms[slot] * k / n
	generated_sum_ms[part] = g
	arrival_sum_ms[part] = a
	wait_total_ms[part] = w
	generated_sum_ms[slot] -= g
	arrival_sum_ms[slot] -= a
	wait_total_ms[slot] -= w
	count[slot] = n - k
	if list[slot] != NONE:
		list_pax[list[slot]] -= k
	splits += 1
	return part


## true si dos grupos pueden fusionarse: misma ruta, mismo tramo pendiente y
## mismo estado (y, por tanto, mismo origen, destino y siguiente paso).
func can_merge(a: int, b: int) -> bool:
	return a != b and route[a] == route[b] and leg[a] == leg[b] and state[a] == state[b]


## Fusiona `source` en `target` (compatibles). `source` se libera; si
## estaba en una lista, se retira de ella. Devuelve false si no son
## compatibles.
func merge_into(target: int, source: int) -> bool:
	if not can_merge(target, source):
		return false
	if list[source] != NONE:
		unlink(source)
	var n := count[source]
	count[target] += n
	if list[target] != NONE:
		list_pax[list[target]] += n
	generated_first_ms[target] = mini(generated_first_ms[target], generated_first_ms[source])
	arrival_first_ms[target] = mini(arrival_first_ms[target], arrival_first_ms[source])
	generated_sum_ms[target] += generated_sum_ms[source]
	arrival_sum_ms[target] += arrival_sum_ms[source]
	wait_total_ms[target] += wait_total_ms[source]
	ids[source] = 0
	count[source] = 0
	_free.append(source)
	alive_cohorts -= 1
	merges += 1
	return true


## Pasajeros en el estado `s` (acumulado para COMPLETED y UNSERVED).
func pax_in_state(s: int) -> int:
	return state_pax[s]


# --- Validación -------------------------------------------------------------

## Pasajeros generados menos la suma de todos los estados (0 si se conservan).
func conservation_gap() -> int:
	var total := 0
	for s in STATE_COUNT:
		total += state_pax[s]
	return generated_pax - total


## Recorre todos los grupos vivos y comprueba totales, listas y estados.
## Coste lineal: para pruebas y diagnóstico, no para cada paso.
func audit() -> PackedStringArray:
	var errors := PackedStringArray()
	if conservation_gap() != 0:
		errors.append("conservación: generados %d ≠ suma por estado (diferencia %d)" % [generated_pax, conservation_gap()])
	var live := PackedInt64Array()
	live.resize(STATE_COUNT)
	var alive := 0
	for slot in ids.size():
		if ids[slot] == 0:
			continue
		alive += 1
		if count[slot] <= 0:
			errors.append("grupo %d con %d pasajeros" % [ids[slot], count[slot]])
		live[state[slot]] += count[slot]
		var waiting_or_onboard := state[slot] == State.WAITING or state[slot] == State.BOARDING or state[slot] == State.TRAVELING
		if waiting_or_onboard != (list[slot] != NONE):
			errors.append("grupo %d en estado %s %s lista" % [ids[slot], STATE_NAMES[state[slot]], "sin" if list[slot] == NONE else "con"])
	if alive != alive_cohorts:
		errors.append("grupos vivos: contados %d, registrados %d" % [alive, alive_cohorts])
	for s in [State.GENERATED, State.WAITING, State.BOARDING, State.TRAVELING]:
		if live[s] != state_pax[s]:
			errors.append("estado %s: grupos suman %d, contador %d" % [STATE_NAMES[s], live[s], state_pax[s]])
	var seen := {}
	for l in list_head.size():
		var pax := 0
		var n := 0
		var slot := list_head[l]
		var last := NONE
		while slot != NONE:
			if seen.has(slot):
				errors.append("lista %d con ciclo o grupo repetido" % l)
				break
			seen[slot] = true
			if list[slot] != l:
				errors.append("grupo %d enlazado en la lista %d pero marcado en %d" % [ids[slot], l, list[slot]])
			if prev[slot] != last:
				errors.append("lista %d: enlace anterior roto" % l)
			pax += count[slot]
			n += 1
			last = slot
			slot = next[slot]
		if last != list_tail[l]:
			errors.append("lista %d: cola incorrecta" % l)
		if pax != list_pax[l] or n != list_cohorts[l]:
			errors.append("lista %d: suma %d/%d grupos, contador %d/%d" % [l, pax, n, list_pax[l], list_cohorts[l]])
	return errors


func _alloc() -> int:
	var slot: int
	if not _free.is_empty():
		slot = _free[_free.size() - 1]
		_free.resize(_free.size() - 1)
	else:
		slot = ids.size()
		ids.append(0)
		route.append(0)
		leg.append(0)
		state.append(0)
		count.append(0)
		list.append(NONE)
		prev.append(NONE)
		next.append(NONE)
		generated_first_ms.append(0)
		generated_sum_ms.append(0)
		arrival_first_ms.append(0)
		arrival_sum_ms.append(0)
		wait_total_ms.append(0)
	ids[slot] = _next_id
	_next_id += 1
	list[slot] = NONE
	prev[slot] = NONE
	next[slot] = NONE
	alive_cohorts += 1
	peak_alive_cohorts = maxi(peak_alive_cohorts, alive_cohorts)
	return slot
