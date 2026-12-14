class_name VehicleType
extends RefCounted
## Tipo de unidad de transporte y su capacidad. La capacidad pertenece al
## tipo (no a cada tren ni a la interfaz): un tren de n vagones tiene n veces
## la capacidad de su tipo de vagón.

var id: String
var name: String
## Modo de transporte (TransportVocabulary.MODES).
var mode: String
## "vagon" (la capacidad se multiplica por los vagones) o "vehiculo".
var capacity_unit: String
var seated: int
## Capacidad de servicio cómoda (referencia de los niveles de ocupación).
var nominal_capacity: int
## Capacidad máxima admitida: ningún vehículo la supera.
var maximum_capacity: int
var status: String
var notes: String


static func from_dict(d: Dictionary) -> VehicleType:
	var t := VehicleType.new()
	t.id = d["id"]
	t.name = d["name"]
	t.mode = d["mode"]
	t.capacity_unit = d["capacity_unit"]
	t.seated = int(d["seated"])
	t.nominal_capacity = int(d["nominal_capacity"])
	t.maximum_capacity = int(d["maximum_capacity"])
	t.status = d.get("status", "")
	t.notes = d.get("notes", "")
	return t


## Capacidad nominal de una unidad formada por `units` vagones (o 1 vehículo).
func nominal_for(units: int) -> int:
	return nominal_capacity * (units if capacity_unit == "vagon" else 1)


func maximum_for(units: int) -> int:
	return maximum_capacity * (units if capacity_unit == "vagon" else 1)
