class_name JsonFileLoader
extends RefCounted
## Lectura de archivos JSON con errores descriptivos (nunca lanza ni aborta).


## Resultado de una carga: `ok` indica éxito; si falla, `error` lo explica.
class Result:
	extends RefCounted
	var ok: bool = false
	var data: Variant = null
	var error: String = ""

	static func success(p_data: Variant) -> Result:
		var r := Result.new()
		r.ok = true
		r.data = p_data
		return r

	static func failure(message: String) -> Result:
		var r := Result.new()
		r.error = message
		return r


static func load_file(path: String) -> Result:
	if not FileAccess.file_exists(path):
		return Result.failure("No existe el archivo: %s" % path)
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return Result.failure("No se pudo abrir %s (%s)" % [path, error_string(FileAccess.get_open_error())])
	var text := file.get_as_text()
	file.close()
	return parse_text(text, path)


static func parse_text(text: String, origin: String = "<texto>") -> Result:
	if text.strip_edges().is_empty():
		return Result.failure("El archivo %s está vacío" % origin)
	var json := JSON.new()
	var err := json.parse(text)
	if err != OK:
		return Result.failure("JSON inválido en %s, línea %d: %s" % [origin, json.get_error_line(), json.get_error_message()])
	return Result.success(json.data)
