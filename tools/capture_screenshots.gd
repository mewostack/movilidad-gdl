extends SceneTree
## Herramienta de desarrollo: abre la escena principal y guarda capturas.
## Requiere un entorno con GPU/OpenGL (no funciona con --headless):
##   godot -s res://tools/capture_screenshots.gd -- --out=docs/screenshots
## En Linux sin pantalla: xvfb-run -s "-screen 0 1600x900x24" godot ...
## Opción --sequence: guarda además una secuencia de fotogramas de un tren
## en movimiento (comprobación visual del desplazamiento).

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out_dir := "screenshots"
	var sequence := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
		elif arg == "--sequence":
			sequence = true
	var abs_dir := out_dir if out_dir.is_absolute_path() else ProjectSettings.globalize_path("res://").path_join(out_dir)
	DirAccess.make_dir_recursive_absolute(abs_dir)

	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.operations_override_path = "user://capturas/override.json"  # usa los valores predeterminados
	main.demand_override_path = "user://capturas/demanda.json"
	root.add_child(main)
	await _settle()
	var sim: RailSimulation = main.simulation

	# 1. Operación en hora de servicio, vista general.
	sim.run_until(7 * 3600000 + 12 * 60000)
	main.runner.set_speed(10)
	main.runner.play()
	await _settle()
	await _shot(abs_dir.path_join("01_operacion_vista_general.png"))

	# 2. Tren seleccionado (sentido Periférico Sur) con zoom.
	var forward := _first_unit(sim, LineTrack.FORWARD, 6)
	main.select_train(forward.id, true)
	await _settle()
	await _shot(abs_dir.path_join("02_tren_hacia_periferico_sur.png"))

	# 3. Tren en sentido contrario.
	var backward := _first_unit(sim, LineTrack.BACKWARD, 12)
	main.select_train(backward.id, true)
	await _settle()
	await _shot(abs_dir.path_join("03_tren_hacia_auditorio.png"))

	# 3b. Detalle de vagones: un tren de 3 vagones en marcha, muy de cerca.
	main.runner.pause()
	var long_train := _first_unit_with_cars(sim, 3)
	main.select_train(long_train.id, false)
	main.map_view.center_on(main.map_view.train_layer.get_train_position(long_train.id), 1.6, false)
	await _settle()
	await _shot(abs_dir.path_join("06_detalle_vagones.png"))
	main.runner.play()

	# 4. Estación seleccionada (funcionalidad v0.1).
	main.runner.pause()
	main.select_station("L1-09", true)
	await _settle()
	await _shot(abs_dir.path_join("04_estacion_juarez.png"))

	# 5. Diálogo de configuración del servicio.
	main.clear_selection()
	main.hud.open_config_dialog(sim.rail, sim.config, main.passengers.config if main.passengers else null)
	await _settle()
	await _shot(abs_dir.path_join("05_configurar_servicio.png"))
	main.hud.config_dialog.hide()

	# 7. Terminal Periférico Sur con zoom: doble vía y trenes en sus andenes.
	main.select_station("L1-20", false)
	var terminal: Vector2 = sim.rail.tracks[0].point_at(sim.rail.platform_chainage(19, 0) - 60.0)
	main.map_view.center_on(terminal, 1.4, false)
	main.map_view.update_trains(sim.fleet.units, 0.0)
	await _settle()
	await _shot(abs_dir.path_join("07_doble_via_terminal.png"))

	# 8. Incidencia: un tren retenido y el siguiente detenido en señal.
	main.clear_selection()
	var leader: TrainUnit = null
	for u in sim.fleet.units:
		if u.is_in_trip() and u.direction == LineTrack.FORWARD and u.station_index >= 6 and u.station_index <= 12:
			leader = u
			break
	sim.hold_unit(leader.id, 900.0)
	var follower: TrainUnit = null
	for i in 120:
		sim.run_until(sim.clock.time_ms + 10000)
		for u in sim.fleet.units:
			if u.held_at_signal and u.direction == LineTrack.FORWARD:
				follower = u
		if follower:
			break
	if follower:
		main.select_train(follower.id, false)
		main.map_view.update_trains(sim.fleet.units, 0.0)
		var a: Vector2 = main.map_view.train_layer.get_train_position(follower.id)
		var b: Vector2 = main.map_view.train_layer.get_train_position(leader.id)
		main.map_view.center_on((a + b) * 0.5, clampf(500.0 / maxf(a.distance_to(b), 1.0), 0.15, 1.0), false)
		await _settle()
		await _shot(abs_dir.path_join("08_detenido_en_senal.png"))

	# 9–11. Pasajeros en la hora pico vespertina: estación, tren y estadísticas.
	if main.passengers:
		var ps: PassengerSimulation = main.passengers
		if leader:
			leader.incident_remaining_s = 0.0
		main.clear_selection()
		sim.run_until(18 * 3600000 + 20 * 60000)
		main.map_view.update_trains(sim.fleet.units, 0.0)
		main._refresh_panels()
		main.map_view.go_home(false)
		await _settle()
		await _shot(abs_dir.path_join("09_pasajeros_hora_pico.png"))
		main.select_station("L1-09", true)
		main._refresh_panels()
		await _settle()
		await _shot(abs_dir.path_join("10_estacion_pasajeros.png"))
		var loaded := 0
		for v in ps.vehicle_count:
			if ps.vehicle_load(v) > ps.vehicle_load(loaded):
				loaded = v
		main.select_train(ps.vehicle_names[loaded], true)
		main._refresh_panels()
		await _settle()
		await _shot(abs_dir.path_join("11_tren_ocupacion.png"))
		main.clear_selection()
		main.hud.open_statistics(ps)
		await _settle()
		await _shot(abs_dir.path_join("12_estadisticas.png"))
		main.hud.statistics_dialog.hide()

	if sequence:
		main.select_train(forward.id, true)
		await _settle()
		for i in 4:
			sim.run_until(sim.clock.time_ms + 20000)
			main.map_view.update_trains(sim.fleet.units, 0.0)
			await _settle(5)
			await _shot(abs_dir.path_join("seq_%d.png" % i))
	quit(0)


func _first_unit(sim: RailSimulation, direction: int, min_station: int) -> TrainUnit:
	for u in sim.fleet.units:
		if u.is_in_trip() and u.direction == direction:
			var progress := u.station_index if direction > 0 else 19 - u.station_index
			if progress >= min_station:
				return u
	for u in sim.fleet.units:
		if u.is_in_trip() and u.direction == direction:
			return u
	return sim.fleet.units[0]


func _first_unit_with_cars(sim: RailSimulation, cars: int) -> TrainUnit:
	for u in sim.fleet.units:
		if u.state == TrainUnit.State.RUNNING and u.cars == cars:
			return u
	return sim.fleet.units[sim.fleet.units.size() - 1]


func _settle(frames: int = 40) -> void:
	for i in frames:
		await process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(path)
	print("captura: ", path)
