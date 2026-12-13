class_name StationPicker
extends RefCounted
## Selección de estaciones por proximidad (lógica pura, probada en tests).


## Devuelve el id de la estación más cercana a `point` dentro de
## `max_distance` (unidades del mundo), o "" si no hay ninguna.
static func pick(positions: Dictionary, point: Vector2, max_distance: float) -> String:
	var best_id := ""
	var best_d := max_distance
	for id: String in positions:
		var d := (positions[id] as Vector2).distance_to(point)
		if d <= best_d:
			best_d = d
			best_id = id
	return best_id
