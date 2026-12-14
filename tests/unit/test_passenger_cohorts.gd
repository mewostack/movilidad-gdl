extends TestCase
## Grupos de pasajeros (CohortStore): creación, división, fusión, listas y
## conservación (puntos 1, 6, 7, 10 y 11 de las pruebas de 0.3).

const S := CohortStore.State


func _store(lists: int = 4) -> CohortStore:
	var s := CohortStore.new()
	s.clear(lists)
	return s


func test_create_assigns_unique_ids_and_counts_generated() -> void:
	var s := _store()
	var a := s.create(3, 10, 1000)
	var b := s.create(3, 5, 2000)
	assert_ne(s.ids[a], s.ids[b], "identificadores distintos")
	assert_eq(s.count[a], 10)
	assert_eq(s.state[a], S.GENERATED)
	assert_eq(s.generated_pax, 15)
	assert_eq(s.state_pax[S.GENERATED], 15)
	assert_eq(s.alive_cohorts, 2)
	assert_eq(s.generated_sum_ms[a], 10 * 1000)
	assert_eq(s.conservation_gap(), 0)
	assert_no_errors(s.audit())


func test_split_350_into_200_and_150_conserves_passengers() -> void:
	# Ejemplo de la especificación: 350 esperan y caben 200.
	var s := _store()
	var g := s.create(1, 350, 0)
	s.set_state(g, S.WAITING)
	s.set_arrival(g, 60_000)
	s.link_back(g, 0)
	var part := s.split(g, 200)
	assert_eq(s.count[part], 200, "200 pasan al tren")
	assert_eq(s.count[g], 150, "150 siguen esperando")
	assert_eq(s.list[g], 0, "el resto sigue en el andén")
	assert_eq(s.list[part], CohortStore.NONE, "la parte nueva aún no está en ninguna lista")
	assert_eq(s.list_pax[0], 150)
	assert_eq(s.state[part], S.WAITING, "misma ruta, tramo y estado")
	assert_eq(s.route[part], 1)
	assert_eq(s.arrival_sum_ms[part] + s.arrival_sum_ms[g], 350 * 60_000, "las sumas de tiempos se reparten")
	assert_eq(s.state_pax[S.WAITING], 350, "dividir no cambia los totales")
	s.link_back(part, 1)
	s.set_state(part, S.BOARDING)
	assert_eq(s.state_pax[S.WAITING], 150)
	assert_eq(s.state_pax[S.BOARDING], 200)
	assert_eq(s.conservation_gap(), 0)
	assert_no_errors(s.audit())


func test_merge_only_equivalent_groups() -> void:
	var s := _store()
	var a := s.create(7, 4, 0)
	var b := s.create(7, 6, 500)
	var other_route := s.create(8, 3, 0)
	var other_state := s.create(7, 2, 0)
	for c in [a, b, other_route]:
		s.set_state(c, S.WAITING)
	s.link_back(other_route, 1)
	assert_false(s.merge_into(a, other_route), "otro destino/ruta: no se fusiona")
	assert_false(s.merge_into(a, other_state), "otro estado: no se fusiona")
	s.leg[b] = 1
	assert_false(s.merge_into(a, b), "otro tramo pendiente: no se fusiona")
	s.leg[b] = 0
	s.link_back(a, 2)
	s.link_back(b, 2)
	assert_true(s.merge_into(a, b))
	assert_eq(s.count[a], 10)
	assert_false(s.is_alive(b), "el grupo absorbido se libera")
	assert_eq(s.list_pax[2], 10, "la lista conserva el total")
	assert_eq(s.list_cohorts[2], 1)
	assert_eq(s.generated_first_ms[a], 0)
	assert_eq(s.generated_sum_ms[a], 6 * 500)
	assert_eq(s.generated_pax, 15)
	assert_eq(s.conservation_gap(), 0)
	assert_no_errors(s.audit())


func test_lists_keep_fifo_order_and_totals() -> void:
	var s := _store()
	var slots := []
	for i in 5:
		var c := s.create(0, i + 1, i)
		s.set_state(c, S.WAITING)
		s.link_back(c, 3)
		slots.append(c)
	assert_eq(s.list_head[3], slots[0])
	assert_eq(s.list_tail[3], slots[4])
	assert_eq(s.list_pax[3], 15)
	s.unlink(slots[2])
	assert_eq(s.next[slots[1]], slots[3], "el enlace salta el grupo retirado")
	assert_eq(s.list_pax[3], 12)
	s.link_before(slots[2], slots[0])
	assert_eq(s.list_head[3], slots[2])
	assert_no_errors(s.audit())


func test_released_slots_are_reused_with_new_ids() -> void:
	var s := _store()
	var a := s.create(0, 3, 0)
	var first_id := s.ids[a]
	s.set_state(a, S.COMPLETED)
	s.release(a)
	assert_eq(s.alive_cohorts, 0)
	assert_eq(s.state_pax[S.COMPLETED], 3, "los completados se acumulan")
	var b := s.create(0, 2, 0)
	assert_eq(b, a, "la ranura se reutiliza")
	assert_ne(s.ids[b], first_id, "pero el identificador es nuevo")
	assert_eq(s.generated_pax, 5)
	assert_eq(s.conservation_gap(), 0)


func test_audit_detects_inconsistencies() -> void:
	var s := _store()
	var a := s.create(0, 4, 0)
	s.set_state(a, S.WAITING)
	s.link_back(a, 0)
	s.list_pax[0] = 99
	s.count[a] = 5  # sin pasar por las operaciones
	var errors := s.audit()
	assert_error_contains(errors, "estado Waiting")
	assert_error_contains(errors, "lista 0")
