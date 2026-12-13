extends TestCase
## Reloj de simulación y multiplicadores de velocidad (puntos 8 y 9).


func test_time_formatting_and_parsing() -> void:
	assert_eq(SimTime.format_hms(TestData.hms(5, 3, 9)), "05:03:09")
	assert_eq(SimTime.format_hm(TestData.hms(23, 0)), "23:00")
	assert_eq(SimTime.parse_clock("05:00"), TestData.hms(5, 0))
	assert_eq(SimTime.parse_clock("04:55:30"), TestData.hms(4, 55, 30))
	assert_eq(SimTime.parse_clock("25:00"), -1)
	assert_eq(SimTime.parse_clock("5h"), -1)
	assert_eq(SimTime.format_duration(125.0), "2:05")


func test_date_formatting() -> void:
	assert_eq(SimTime.format_date("2027-01-04"), "lun 4 ene 2027")
	assert_eq(SimTime.add_days("2027-12-31", 1), "2028-01-01")
	assert_true(SimTime.is_valid_date("2027-02-28"))
	assert_false(SimTime.is_valid_date("2027-02-30"))


func test_paused_clock_does_not_advance() -> void:
	var c := SimulationClock.new("2027-01-04", 0)
	assert_eq(c.consume_real_time(5.0), 0)
	c.start()
	assert_eq(c.consume_real_time(1.0), 10, "1 s real a 1x = 10 pasos de 100 ms")


func test_speed_multipliers() -> void:
	for m in [1, 2, 5, 10, 30]:
		var c := SimulationClock.new("2027-01-04", 0)
		assert_true(c.set_speed_multiplier(m))
		c.start()
		var steps := c.consume_real_time(2.0)
		assert_eq(steps * SimulationClock.STEP_MS, 2000 * m, "multiplicador %dx" % m)
	var c2 := SimulationClock.new("2027-01-04", 0)
	assert_false(c2.set_speed_multiplier(3), "3x no está permitido")
	assert_eq(c2.speed_multiplier, 1)


func test_simulation_advance_uses_multiplier() -> void:
	var sim := TestData.line_1_simulation()
	var t0 := sim.clock.time_ms
	sim.clock.set_speed_multiplier(10)
	sim.clock.start()
	sim.advance(1.5)
	assert_eq(sim.clock.time_ms - t0, 15000, "1.5 s reales a 10x = 15 s simulados")
	sim.clock.pause()
	sim.advance(10.0)
	assert_eq(sim.clock.time_ms - t0, 15000, "en pausa no avanza")


func test_accumulates_fractional_frames() -> void:
	var c := SimulationClock.new("2027-01-04", 0)
	c.start()
	var steps := 0
	for i in 60:
		steps += c.consume_real_time(1.0 / 60.0)
	assert_eq(steps, 10, "60 fotogramas de 1/60 s = 1 s = 10 pasos")
	assert_between(c.interpolation_alpha(), 0.0, 1.0)


func test_midnight_rollover() -> void:
	var c := SimulationClock.new("2027-01-04", TestData.hms(23, 59, 59) + 900)
	assert_true(c.commit_step())
	assert_eq(c.time_ms, 0)
	assert_eq(c.date, "2027-01-05")
	assert_eq(c.day_index, 1)


func test_reset() -> void:
	var c := SimulationClock.new("2027-01-04", 0)
	c.start()
	c.commit_step()
	c.reset("2027-01-04", TestData.hms(4, 55))
	assert_false(c.running)
	assert_eq(c.formatted_time(), "04:55:00")
