class_name GeoJsonValidator
extends RefCounted
## Validación estructural de FeatureCollections GeoJSON (subconjunto usado
## por el juego: LineString y MultiPolygon).

const MAX_REPORTED_ERRORS := 20


static func validate_feature_collection(doc: Variant, ctx: String, allowed_geometries: Array,
		required_properties: Array, bounds: GeoBounds) -> PackedStringArray:
	var errors := PackedStringArray()
	if typeof(doc) != TYPE_DICTIONARY or doc.get("type") != "FeatureCollection":
		errors.append("%s: se esperaba un FeatureCollection GeoJSON" % ctx)
		return errors
	if not ValidationHelpers.require_array(doc, "features", ctx, errors, 1):
		return errors
	var features: Array = doc["features"]
	for i in features.size():
		if errors.size() >= MAX_REPORTED_ERRORS:
			errors.append("%s: demasiados errores, se omiten los restantes" % ctx)
			break
		var f: Variant = features[i]
		var fctx := "%s, feature %d" % [ctx, i]
		if typeof(f) != TYPE_DICTIONARY or typeof(f.get("geometry")) != TYPE_DICTIONARY or typeof(f.get("properties")) != TYPE_DICTIONARY:
			errors.append("%s: debe tener 'geometry' y 'properties'" % fctx)
			continue
		for key in required_properties:
			if not f["properties"].has(key):
				errors.append("%s: falta la propiedad '%s'" % [fctx, key])
		var geom: Dictionary = f["geometry"]
		if not allowed_geometries.has(geom.get("type")):
			errors.append("%s: geometría '%s' no soportada" % [fctx, geom.get("type")])
			continue
		_validate_geometry(geom, bounds, fctx, errors)
	return errors


static func _validate_geometry(geom: Dictionary, bounds: GeoBounds, ctx: String, errors: PackedStringArray) -> void:
	if typeof(geom.get("coordinates")) != TYPE_ARRAY:
		errors.append("%s: 'coordinates' debe ser una lista" % ctx)
		return
	match geom["type"]:
		"LineString":
			_validate_ring(geom["coordinates"], 2, bounds, ctx, errors)
		"MultiPolygon":
			for polygon in geom["coordinates"]:
				if typeof(polygon) != TYPE_ARRAY or polygon.is_empty():
					errors.append("%s: polígono vacío o inválido" % ctx)
					return
				for ring in polygon:
					if not _validate_ring(ring, 4, bounds, ctx, errors):
						return


static func _validate_ring(coords: Variant, min_points: int, bounds: GeoBounds, ctx: String, errors: PackedStringArray) -> bool:
	if typeof(coords) != TYPE_ARRAY or (coords as Array).size() < min_points:
		errors.append("%s: se requieren al menos %d coordenadas" % [ctx, min_points])
		return false
	for pair in coords:
		if not ValidationHelpers.validate_lon_lat_pair(pair, bounds, ctx, errors):
			return false
	return true
