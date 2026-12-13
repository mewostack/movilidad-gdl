class_name TopBar
extends PanelContainer
## Barra superior: identidad del juego e indicador de versión.

const HEIGHT := 56.0

var time_controls: TimeControls


func _init() -> void:
	name = "TopBar"
	custom_minimum_size.y = HEIGHT
	var style := UiTheme.box(Color(0.055, 0.075, 0.1, 0.97), 0, Color.TRANSPARENT, 18, 6)
	style.border_color = UiTheme.PANEL_BORDER
	style.border_width_bottom = 1
	add_theme_stylebox_override("panel", style)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	add_child(row)

	var logo := TextureRect.new()
	logo.texture = load("res://icon.svg")
	logo.custom_minimum_size = Vector2(34, 34)
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(logo)

	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", -2)
	titles.alignment = BoxContainer.ALIGNMENT_CENTER
	var title := UiTheme.label(AppConfig.GAME_TITLE.to_upper(), UiTheme.HEADING)
	title.add_theme_font_size_override("font_size", 19)
	titles.add_child(title)
	titles.add_child(UiTheme.label(AppConfig.GAME_SUBTITLE, UiTheme.MUTED))
	row.add_child(titles)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	time_controls = TimeControls.new()
	row.add_child(time_controls)
	var spacer_right := Control.new()
	spacer_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer_right)

	row.add_child(_badge("PROTOTIPO", UiTheme.TEXT_MUTED, Color.TRANSPARENT))
	row.add_child(_badge("v" + AppConfig.version(), UiTheme.TEXT, Color(UiTheme.ACCENT, 0.18)))


func _badge(text: String, color: Color, bg: Color) -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", UiTheme.box(bg, 12, Color(color, 0.35), 10, 3))
	var l := UiTheme.label(text, UiTheme.CAPTION)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", 12)
	panel.add_child(l)
	panel.name = "VersionBadge" if text.begins_with("v") else "ModeBadge"
	return panel
