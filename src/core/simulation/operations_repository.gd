class_name OperationsRepository
extends RefCounted
## Carga la configuración operativa (valores predeterminados del juego) y los
## ajustes del jugador, y guarda estos últimos.
##
## Los ajustes del jugador sólo contienen valores; si son inválidos se
## ignoran (con aviso) y se usan los predeterminados.


class LoadResult:
	extends RefCounted
	var config: OperationsConfig
	var errors: PackedStringArray = []
	var warnings: PackedStringArray = []
	var has_overrides := false


static func load_config(default_path: String, override_path: String = "") -> LoadResult:
	var result := LoadResult.new()
	var loaded := JsonFileLoader.load_file(default_path)
	if not loaded.ok:
		result.errors.append(loaded.error)
		return result
	var doc_errors := OperationsConfig.validate_document(loaded.data)
	if not doc_errors.is_empty():
		result.errors.append_array(doc_errors)
		return result
	result.config = OperationsConfig.from_document(loaded.data)

	if override_path.is_empty() or not FileAccess.file_exists(override_path):
		return result
	var user := JsonFileLoader.load_file(override_path)
	if not user.ok or typeof(user.data) != TYPE_DICTIONARY:
		result.warnings.append("Ajustes del jugador ignorados: %s" % (user.error if not user.ok else "formato inválido"))
		return result
	var merged := result.config.to_values()
	for key: String in user.data:
		if merged.has(key):
			merged[key] = user.data[key]
	var value_errors := OperationsConfig.validate_values(merged)
	if not value_errors.is_empty():
		result.warnings.append("Ajustes del jugador ignorados: %s" % "; ".join(value_errors))
		return result
	result.config.apply_values(merged)
	result.has_overrides = true
	return result


## Guarda los valores editables. Devuelve un mensaje de error o "".
static func save_overrides(config: OperationsConfig, override_path: String) -> String:
	DirAccess.make_dir_recursive_absolute(override_path.get_base_dir())
	var file := FileAccess.open(override_path, FileAccess.WRITE)
	if file == null:
		return "No se pudo guardar %s (%s)" % [override_path, error_string(FileAccess.get_open_error())]
	file.store_string(JSON.stringify(config.to_values(), "  "))
	file.close()
	return ""


static func clear_overrides(override_path: String) -> void:
	if FileAccess.file_exists(override_path):
		DirAccess.remove_absolute(override_path)
