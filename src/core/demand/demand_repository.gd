class_name DemandRepository
extends RefCounted
## Carga el escenario de demanda y los ajustes del jugador (semilla,
## intensidad, política de abordaje y espera máxima), y guarda estos últimos.


class LoadResult:
	extends RefCounted
	var scenario: DemandScenario
	var config: DemandConfig
	var errors: PackedStringArray = []
	var warnings: PackedStringArray = []
	var has_overrides := false


static func load_scenario(path: String, override_path: String = "") -> LoadResult:
	var result := LoadResult.new()
	var loaded := JsonFileLoader.load_file(path)
	if not loaded.ok:
		result.errors.append(loaded.error)
		return result
	var errors := DemandScenario.validate_document(loaded.data)
	if not errors.is_empty():
		result.errors = errors
		return result
	result.scenario = DemandScenario.from_document(loaded.data)
	result.config = DemandConfig.from_values(result.scenario.parameters)
	if override_path.is_empty() or not FileAccess.file_exists(override_path):
		return result
	var user := JsonFileLoader.load_file(override_path)
	if not user.ok or typeof(user.data) != TYPE_DICTIONARY:
		result.warnings.append("Ajustes de demanda ignorados: %s" % (user.error if not user.ok else "formato inválido"))
		return result
	var merged := result.config.to_values()
	for key: String in user.data:
		if DemandConfig.PLAYER_KEYS.has(key):
			merged[key] = user.data[key]
	var value_errors := DemandConfig.validate_values(merged)
	if not value_errors.is_empty():
		result.warnings.append("Ajustes de demanda ignorados: %s" % "; ".join(value_errors))
		return result
	result.config.apply_values(merged)
	result.has_overrides = true
	return result


## Guarda los valores que el jugador puede cambiar. Devuelve un error o "".
static func save_overrides(config: DemandConfig, override_path: String) -> String:
	DirAccess.make_dir_recursive_absolute(override_path.get_base_dir())
	var file := FileAccess.open(override_path, FileAccess.WRITE)
	if file == null:
		return "No se pudo guardar %s (%s)" % [override_path, error_string(FileAccess.get_open_error())]
	var values := config.to_values()
	var out := {}
	for key: String in DemandConfig.PLAYER_KEYS:
		out[key] = values[key]
	file.store_string(JSON.stringify(out, "  "))
	file.close()
	return ""


static func clear_overrides(override_path: String) -> void:
	if FileAccess.file_exists(override_path):
		DirAccess.remove_absolute(override_path)
