class_name LegendSwatch
extends Control
## Muestra gráfica de un elemento del mapa, dibujada con el mismo estilo
## (MapStyle) que el mapa para que la leyenda nunca se desincronice.

enum Kind { ROUTE, STATION, TERMINAL, ROAD, CONTEXT_RAIL, MUNICIPALITY, TRAIN }

var kind: Kind
var color: Color
var variant: String  # nivel del trazado o clase de vialidad


func _init(p_kind: Kind, p_color: Color = Color.WHITE, p_variant: String = "") -> void:
	kind = p_kind
	color = p_color
	variant = p_variant
	custom_minimum_size = Vector2(38, 18)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var cy := size.y * 0.5
	var line := PackedVector2Array([Vector2(3, cy), Vector2(size.x - 3, cy)])
	match kind:
		Kind.ROUTE:
			MapStyle.draw_route_casing(self, line, 1.0)
			MapStyle.draw_route(self, line, color, variant, 1.0)
		Kind.STATION, Kind.TERMINAL:
			draw_line(line[0], line[1], color, MapStyle.LINE_PX, true)
			MapStyle.draw_station_marker(self, Vector2(size.x * 0.5, cy), color, kind == Kind.TERMINAL, false, false, 1.0)
		Kind.ROAD:
			var style: Dictionary = MapStyle.ROADS[variant]
			draw_line(line[0], line[1], style["color"].lightened(0.1), style["px"] + 0.5, true)
		Kind.CONTEXT_RAIL:
			draw_line(line[0], line[1], MapStyle.CONTEXT_RAIL, MapStyle.CONTEXT_RAIL_PX + 0.5, true)
		Kind.TRAIN:
			var dir := 1 if variant == "forward" else -1
			MapStyle.draw_train(self, Vector2(size.x * 0.5, cy), Vector2(dir, 0), 26.0, MapStyle.TRAIN_WIDTH_PX, MapStyle.train_color(dir), false, false, 1.0)
		Kind.MUNICIPALITY:
			var r := Rect2(Vector2(4, 2), Vector2(size.x - 8, size.y - 4))
			draw_rect(r, MapStyle.municipality_fill("guadalajara"))
			draw_rect(r, MapStyle.MUNICIPALITY_BORDER, false, MapStyle.MUNICIPALITY_BORDER_PX)
