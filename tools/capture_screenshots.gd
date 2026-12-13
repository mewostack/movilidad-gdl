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
	main.hud.open_config_dialog(sim.track, sim.config)
	await _settle()
	await _shot(abs_dir.path_join("05_configurar_servicio.png"))
	main.hud.config_dialog.hide()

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
