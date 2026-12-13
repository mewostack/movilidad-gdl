class_name RouteSection
extends RefCounted
## Tramo continuo del trazado de una línea con un mismo nivel
## (superficie, subterráneo...). Coordenadas GeoJSON [[lon, lat], ...].

var level: String
var coordinates: Array


static func from_dict(data: Dictionary) -> RouteSection:
	var s := RouteSection.new()
	s.level = data["level"]
	s.coordinates = data["coordinates"]
	return s
