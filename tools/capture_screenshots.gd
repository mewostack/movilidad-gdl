extends SceneTree
## Herramienta de desarrollo: abre la escena principal y guarda capturas.
## Requiere un entorno con GPU/OpenGL (no funciona con --headless):
##   godot -s res://tools/capture_screenshots.gd -- --out=screenshots
## En Linux sin pantalla: xvfb-run -s "-screen 0 1600x900x24" godot ...

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out_dir := "screenshots"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
	var abs_dir := out_dir if out_dir.is_absolute_path() else ProjectSettings.globalize_path("res://").path_join(out_dir)
	DirAccess.make_dir_recursive_absolute(abs_dir)

	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _settle(main)
	await _shot(abs_dir.path_join("01_vista_general.png"))

	main.select_station("L1-09", true)  # Juárez
	await _settle(main)
	await _shot(abs_dir.path_join("02_estacion_juarez.png"))

	main.select_station("L1-20", true)  # Periférico Sur (terminal)
	await _settle(main)
	await _shot(abs_dir.path_join("03_terminal_periferico_sur.png"))

	main.clear_selection()
	var cam: MapCamera = main.map_view.camera
	cam.animate_to(cam.position, MapCamera.MIN_ZOOM * 2.2, 0.0)
	await _settle(main)
	await _shot(abs_dir.path_join("04_zmg_completa.png"))
	quit(0)


func _settle(_main: Node) -> void:
	for i in 40:
		await process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(path)
	print("captura: ", path)
