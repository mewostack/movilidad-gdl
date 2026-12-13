class_name TestCase
extends RefCounted
## Clase base de las pruebas. Cada método cuyo nombre empieza por "test_"
## se ejecuta como una prueba independiente (ver tests/run_tests.gd).
##
## Un método de prueba puede ser una corrutina (usar `await`); para ello el
## runner expone `tree` (el SceneTree en ejecución).

var tree: SceneTree
var _failures: PackedStringArray = []


func before_each() -> void:
	pass


func after_each() -> void:
	pass


func get_failures() -> PackedStringArray:
	return _failures


func clear_failures() -> void:
	_failures.clear()


func fail(message: String) -> void:
	_failures.append(message)


func assert_true(condition: bool, message: String = "se esperaba true") -> void:
	if not condition:
		fail(message)


func assert_false(condition: bool, message: String = "se esperaba false") -> void:
	if condition:
		fail(message)


func assert_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	if typeof(actual) != typeof(expected) and not (_is_num(actual) and _is_num(expected)):
		fail("%s esperado <%s> (%s), obtenido <%s> (%s)" % [_prefix(message), expected, type_string(typeof(expected)), actual, type_string(typeof(actual))])
	elif actual != expected:
		fail("%s esperado <%s>, obtenido <%s>" % [_prefix(message), expected, actual])


func assert_ne(actual: Variant, unexpected: Variant, message: String = "") -> void:
	if actual == unexpected:
		fail("%s no se esperaba <%s>" % [_prefix(message), unexpected])


func assert_almost_eq(actual: float, expected: float, tolerance: float, message: String = "") -> void:
	if absf(actual - expected) > tolerance:
		fail("%s esperado %s ± %s, obtenido %s" % [_prefix(message), expected, tolerance, actual])


func assert_between(value: float, low: float, high: float, message: String = "") -> void:
	if value < low or value > high:
		fail("%s se esperaba un valor en [%s, %s], obtenido %s" % [_prefix(message), low, high, value])


func assert_null(value: Variant, message: String = "se esperaba null") -> void:
	if value != null:
		fail("%s (obtenido <%s>)" % [message, value])


func assert_not_null(value: Variant, message: String = "no se esperaba null") -> void:
	if value == null:
		fail(message)


func assert_no_errors(errors: PackedStringArray, message: String = "") -> void:
	if not errors.is_empty():
		fail("%s se esperaban 0 errores, hay %d: %s" % [_prefix(message), errors.size(), " | ".join(errors.slice(0, 5))])


## Comprueba que algún error contiene `fragment` (búsqueda sin mayúsculas).
func assert_error_contains(errors: PackedStringArray, fragment: String) -> void:
	for e in errors:
		if e.to_lower().contains(fragment.to_lower()):
			return
	fail("ningún error contiene '%s'; errores: %s" % [fragment, " | ".join(errors)])


func _prefix(message: String) -> String:
	return message + ":" if not message.is_empty() else ""


static func _is_num(v: Variant) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT
