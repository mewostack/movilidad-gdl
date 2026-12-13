class_name ValidationHelpers
extends RefCounted
## Comprobaciones de tipo reutilizables por los validadores de datos.
## Cada función añade un mensaje a `errors` si la comprobación falla y
## devuelve si fue válida.


static func is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT


## JSON no distingue enteros: se aceptan floats con valor entero.
static func is_integer(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or (typeof(value) == TYPE_FLOAT and is_finite(value) and value == floorf(value))


static func require_dict(container: Dictionary, key: String, ctx: String, errors: PackedStringArray) -> bool:
	if not container.has(key):
		errors.append("%s: falta el campo '%s'" % [ctx, key])
		return false
	if typeof(container[key]) != TYPE_DICTIONARY:
		errors.append("%s: '%s' debe ser un objeto" % [ctx, key])
		return false
	return true


static func require_array(container: Dictionary, key: String, ctx: String, errors: PackedStringArray, min_size: int = 0) -> bool:
	if not container.has(key):
		errors.append("%s: falta el campo '%s'" % [ctx, key])
		return false
	if typeof(container[key]) != TYPE_ARRAY:
		errors.append("%s: '%s' debe ser una lista" % [ctx, key])
		return false
	if (container[key] as Array).size() < min_size:
		errors.append("%s: '%s' debe tener al menos %d elementos" % [ctx, key, min_size])
		return false
	return true


static func require_string(container: Dictionary, key: String, ctx: String, errors: PackedStringArray) -> bool:
	if not container.has(key):
		errors.append("%s: falta el campo '%s'" % [ctx, key])
		return false
	if typeof(container[key]) != TYPE_STRING or (container[key] as String).strip_edges().is_empty():
		errors.append("%s: '%s' debe ser un texto no vacío" % [ctx, key])
		return false
	return true


## Texto no vacío o null (p. ej. estación anterior de una terminal).
static func require_optional_string(container: Dictionary, key: String, ctx: String, errors: PackedStringArray) -> bool:
	if not container.has(key):
		errors.append("%s: falta el campo '%s' (use null si no aplica)" % [ctx, key])
		return false
	var value: Variant = container[key]
	if value == null:
		return true
	if typeof(value) != TYPE_STRING or (value as String).is_empty():
		errors.append("%s: '%s' debe ser un texto o null" % [ctx, key])
		return false
	return true


static func require_integer(container: Dictionary, key: String, ctx: String, errors: PackedStringArray) -> bool:
	if not container.has(key):
		errors.append("%s: falta el campo '%s'" % [ctx, key])
		return false
	if not is_integer(container[key]):
		errors.append("%s: '%s' debe ser un número entero" % [ctx, key])
		return false
	return true


static func require_number(container: Dictionary, key: String, ctx: String, errors: PackedStringArray) -> bool:
	if not container.has(key):
		errors.append("%s: falta el campo '%s'" % [ctx, key])
		return false
	if not is_number(container[key]) or not is_finite(float(container[key])):
		errors.append("%s: '%s' debe ser un número" % [ctx, key])
		return false
	return true


static func require_enum(container: Dictionary, key: String, allowed: Array, ctx: String, errors: PackedStringArray) -> bool:
	if not require_string(container, key, ctx, errors):
		return false
	if not allowed.has(container[key]):
		errors.append("%s: '%s' = '%s' no es válido (permitidos: %s)" % [ctx, key, container[key], ", ".join(PackedStringArray(allowed))])
		return false
	return true


## Valida un par GeoJSON [lon, lat] numérico y dentro de `bounds`.
static func validate_lon_lat_pair(pair: Variant, bounds: GeoBounds, ctx: String, errors: PackedStringArray) -> bool:
	if typeof(pair) != TYPE_ARRAY or (pair as Array).size() < 2 or not is_number(pair[0]) or not is_number(pair[1]):
		errors.append("%s: coordenada inválida (se espera [lon, lat])" % ctx)
		return false
	if not bounds.contains(pair[0], pair[1]):
		errors.append("%s: coordenada [%s, %s] fuera del área %s" % [ctx, pair[0], pair[1], bounds])
		return false
	return true
