class_name TransportRepository
extends RefCounted
## Carga la red de transporte desde el índice JSON y los archivos de línea.
##
## Una línea con errores se descarta (y se informa) sin impedir la carga de
## las demás, de modo que un error de datos no bloquea el juego completo.


class LoadResult:
	extends RefCounted
	var network: TransportNetwork = TransportNetwork.new()
	var errors: PackedStringArray = []

	func ok() -> bool:
		return errors.is_empty() and not network.is_empty()


static func load_network(index_path: String, bounds: GeoBounds) -> LoadResult:
	var result := LoadResult.new()
	var index := JsonFileLoader.load_file(index_path)
	if not index.ok:
		result.errors.append(index.error)
		return result
	var index_errors := TransportDataValidator.validate_network_index(index.data)
	if not index_errors.is_empty():
		result.errors.append_array(index_errors)
		return result

	var base_dir := index_path.get_base_dir()
	for entry: Dictionary in index.data["lines"]:
		var path := base_dir.path_join(entry["file"])
		var loaded := JsonFileLoader.load_file(path)
		if not loaded.ok:
			result.errors.append(loaded.error)
			continue
		var line_errors := TransportDataValidator.validate_line_document(loaded.data, bounds)
		if not line_errors.is_empty():
			for e in line_errors:
				result.errors.append("%s: %s" % [path.get_file(), e])
			continue
		var line := TransitLine.from_document(loaded.data)
		if line.id != entry["id"]:
			result.errors.append("%s: el índice declara la línea '%s' pero el archivo contiene '%s'" % [path.get_file(), entry["id"], line.id])
			continue
		var add_error := result.network.add_line(line)
		if not add_error.is_empty():
			result.errors.append(add_error)
	return result
