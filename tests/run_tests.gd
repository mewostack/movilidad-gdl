extends SceneTree
## Runner de pruebas automatizadas (sin dependencias externas).
##
## Uso (desde la raíz del proyecto):
##   godot --headless --import            # sólo la primera vez (genera la caché de clases)
##   godot --headless -s res://tests/run_tests.gd
##
## Opcional: --filter=<texto> ejecuta sólo los archivos/pruebas que lo contengan.
## Código de salida 0 si todas pasan, 1 si alguna falla.

const TEST_DIR := "res://tests/unit"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var filter := ""
	for arg in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if arg.begins_with("--filter="):
			filter = arg.trim_prefix("--filter=")

	var files := _find_test_files(TEST_DIR)
	var passed := 0
	var failed := 0
	var failed_names := PackedStringArray()
	var start := Time.get_ticks_msec()
	print("\n=== Movilidad GDL · pruebas automatizadas ===")
	for path in files:
		var script: GDScript = load(path)
		if script == null or not script.can_instantiate():
			print("  ERROR  no se pudo cargar %s" % path)
			failed += 1
			failed_names.append(path)
			continue
		var methods: Array = []
		for m in script.get_script_method_list():
			if (m["name"] as String).begins_with("test_") and not methods.has(m["name"]):
				methods.append(m["name"])
		print("\n%s" % path.get_file())
		for method: String in methods:
			if not filter.is_empty() and not (path + method).contains(filter):
				continue
			var tc: TestCase = script.new()
			tc.tree = self
			tc.before_each()
			await tc.call(method)
			tc.after_each()
			var failures := tc.get_failures()
			if failures.is_empty():
				passed += 1
				print("  ok     %s" % method)
			else:
				failed += 1
				failed_names.append("%s::%s" % [path.get_file(), method])
				print("  FALLA  %s" % method)
				for f in failures:
					print("           - %s" % f)
	print("\n%d pruebas superadas, %d fallidas (%.1f s)" % [passed, failed, (Time.get_ticks_msec() - start) / 1000.0])
	for n in failed_names:
		print("  ✗ %s" % n)
	quit(0 if failed == 0 and passed > 0 else 1)


func _find_test_files(dir_path: String) -> PackedStringArray:
	var out := PackedStringArray()
	var dir := DirAccess.open(dir_path)
	if dir == null:
		push_error("No existe el directorio de pruebas %s" % dir_path)
		return out
	for f in dir.get_files():
		if f.begins_with("test_") and f.ends_with(".gd"):
			out.append(dir_path.path_join(f))
	out.sort()
	return out
