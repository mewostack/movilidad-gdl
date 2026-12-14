class_name VehicleTypeCatalog
extends RefCounted
## Catálogo de tipos de unidad (data/fleet/vehicle_types.json).

const SCHEMA_VERSION := 1
const CAPACITY_UNITS := ["vagon", "vehiculo"]
## Límite de validación de las capacidades por vagón o vehículo.
const CAPACITY_LIMIT := 2000


class LoadResult:
	extends RefCounted
	var catalog: VehicleTypeCatalog
	var errors: PackedStringArray = []


var _types: Dictionary = {}  # id -> VehicleType


static func load_file(path: String) -> LoadResult:
	var result := LoadResult.new()
	var loaded := JsonFileLoader.load_file(path)
	if not loaded.ok:
		result.errors.append(loaded.error)
		return result
	result.errors = validate_document(loaded.data)
	if result.errors.is_empty():
		result.catalog = from_document(loaded.data)
	return result


static func validate_document(doc: Variant) -> PackedStringArray:
	var errors := PackedStringArray()
	var ctx := "Tipos de unidad"
	if typeof(doc) != TYPE_DICTIONARY:
		errors.append("%s: el documento debe ser un objeto JSON" % ctx)
		return errors
	if ValidationHelpers.require_integer(doc, "schema_version", ctx, errors) and int(doc["schema_version"]) != SCHEMA_VERSION:
		errors.append("%s: schema_version no soportada (se espera %d)" % [ctx, SCHEMA_VERSION])
	if not ValidationHelpers.require_array(doc, "vehicle_types", ctx, errors, 1):
		return errors
	var seen := {}
	for i in (doc["vehicle_types"] as Array).size():
		var t: Variant = doc["vehicle_types"][i]
		var tctx := "%s[%d]" % [ctx, i]
		if typeof(t) != TYPE_DICTIONARY:
			errors.append("%s: debe ser un objeto" % tctx)
			continue
		for key in ["id", "name"]:
			ValidationHelpers.require_string(t, key, tctx, errors)
		ValidationHelpers.require_enum(t, "mode", TransportVocabulary.MODES.keys(), tctx, errors)
		ValidationHelpers.require_enum(t, "capacity_unit", CAPACITY_UNITS, tctx, errors)
		var ok := true
		for key in ["seated", "nominal_capacity", "maximum_capacity"]:
			if not ValidationHelpers.require_integer(t, key, tctx, errors):
				ok = false
			elif int(t[key]) < 0 or int(t[key]) > CAPACITY_LIMIT:
				errors.append("%s: '%s' fuera de rango [0, %d]" % [tctx, key, CAPACITY_LIMIT])
				ok = false
		if ok:
			if int(t["nominal_capacity"]) < 1:
				errors.append("%s: la capacidad nominal debe ser al menos 1" % tctx)
			if int(t["maximum_capacity"]) < int(t["nominal_capacity"]):
				errors.append("%s: la capacidad máxima no puede ser menor que la nominal" % tctx)
			if int(t["seated"]) > int(t["maximum_capacity"]):
				errors.append("%s: los asientos no pueden superar la capacidad máxima" % tctx)
		if typeof(t.get("id")) == TYPE_STRING:
			if seen.has(t["id"]):
				errors.append("%s: identificador '%s' repetido" % [tctx, t["id"]])
			seen[t["id"]] = true
	return errors


static func from_document(doc: Dictionary) -> VehicleTypeCatalog:
	var c := VehicleTypeCatalog.new()
	for t: Dictionary in doc["vehicle_types"]:
		var vt := VehicleType.from_dict(t)
		c._types[vt.id] = vt
	return c


func get_type(type_id: String) -> VehicleType:
	return _types.get(type_id)


func has_type(type_id: String) -> bool:
	return _types.has(type_id)


func ids() -> PackedStringArray:
	return PackedStringArray(_types.keys())
