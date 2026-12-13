class_name MapRepository
extends RefCounted
## Carga y valida las capas cartográficas GeoJSON.
## Los municipios son obligatorios; vialidad y vías férreas son opcionales
## (si fallan se informa el error y el mapa se dibuja sin ellas).


class LoadResult:
	extends RefCounted
	var map_data: MapData = MapData.new()
	var errors: PackedStringArray = []
	## true si se pudo cargar al menos la capa obligatoria (municipios).
	var usable: bool = false


static func load_map(municipalities_path: String, roads_path: String, railways_path: String, bounds: GeoBounds) -> LoadResult:
	var result := LoadResult.new()
	var data := result.map_data

	var munis := _load_layer(municipalities_path, "Municipios", ["MultiPolygon"], ["id", "name", "label_lon", "label_lat"], bounds, result.errors)
	if munis.is_empty():
		return result
	result.usable = true
	data.attribution = munis.get("source", {}).get("attribution", "")
	for f: Dictionary in munis["features"]:
		var m := MapData.Municipality.new()
		m.id = f["properties"]["id"]
		m.name = f["properties"]["name"]
		m.label_lon = f["properties"]["label_lon"]
		m.label_lat = f["properties"]["label_lat"]
		for polygon: Array in f["geometry"]["coordinates"]:
			m.rings.append(polygon[0])
		data.municipalities.append(m)

	var roads := _load_layer(roads_path, "Vialidad", ["LineString"], ["class"], bounds, result.errors)
	for f: Dictionary in roads.get("features", []):
		var cls: String = f["properties"]["class"]
		if not MapData.ROAD_CLASSES.has(cls):
			continue
		if not data.roads_by_class.has(cls):
			data.roads_by_class[cls] = []
		data.roads_by_class[cls].append(f["geometry"]["coordinates"])

	var rail := _load_layer(railways_path, "Vías férreas", ["LineString"], ["category"], bounds, result.errors)
	for f: Dictionary in rail.get("features", []):
		var cat: String = f["properties"]["category"]
		if not data.railways_by_category.has(cat):
			data.railways_by_category[cat] = []
		data.railways_by_category[cat].append(f["geometry"]["coordinates"])
	return result


## Devuelve el documento validado o {} (registrando el error).
static func _load_layer(path: String, ctx: String, geometries: Array, props: Array, bounds: GeoBounds, errors: PackedStringArray) -> Dictionary:
	var loaded := JsonFileLoader.load_file(path)
	if not loaded.ok:
		errors.append("%s: %s" % [ctx, loaded.error])
		return {}
	var layer_errors := GeoJsonValidator.validate_feature_collection(loaded.data, ctx, geometries, props, bounds)
	if not layer_errors.is_empty():
		errors.append_array(layer_errors)
		return {}
	return loaded.data
