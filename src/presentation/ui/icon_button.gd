class_name IconButton
extends Button
## Botón con icono vectorial dibujado (no depende de glifos de la fuente).

enum Icon { PLAY, PAUSE, RESTART, GEAR }

var icon_kind: Icon


func _init(p_icon: Icon, tooltip: String) -> void:
	icon_kind = p_icon
	tooltip_text = tooltip
	custom_minimum_size = Vector2(34, 30)
	focus_mode = Control.FOCUS_NONE


func _draw() -> void:
	var c := size * 0.5
	var col := UiTheme.TEXT if not disabled else UiTheme.TEXT_FAINT
	match icon_kind:
		Icon.PLAY:
			draw_colored_polygon(PackedVector2Array([c + Vector2(-5, -7), c + Vector2(7, 0), c + Vector2(-5, 7)]), col)
		Icon.PAUSE:
			draw_rect(Rect2(c + Vector2(-6, -7), Vector2(4, 14)), col)
			draw_rect(Rect2(c + Vector2(2, -7), Vector2(4, 14)), col)
		Icon.RESTART:
			draw_arc(c, 7.0, deg_to_rad(-60), deg_to_rad(230), 24, col, 2.0, true)
			var tip := c + Vector2(cos(deg_to_rad(-60)), sin(deg_to_rad(-60))) * 7.0
			draw_colored_polygon(PackedVector2Array([tip + Vector2(-4, -3), tip + Vector2(3, -1), tip + Vector2(-1, 5)]), col)
		Icon.GEAR:
			draw_arc(c, 5.0, 0, TAU, 20, col, 2.0, true)
			for i in 8:
				var a := TAU * i / 8.0
				draw_line(c + Vector2(cos(a), sin(a)) * 6.0, c + Vector2(cos(a), sin(a)) * 9.0, col, 2.5, true)
