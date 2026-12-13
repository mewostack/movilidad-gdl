class_name MapControls
extends VBoxContainer
## Botones de navegación del mapa: acercar, alejar y centrar.

signal zoom_in_pressed
signal zoom_out_pressed
signal center_pressed

const BUTTON_SIZE := Vector2(40, 40)


func _init() -> void:
	name = "MapControls"
	add_theme_constant_override("separation", 6)
	add_child(_make_button("ZoomInButton", "+", "Acercar (rueda del ratón, tecla +)", zoom_in_pressed))
	add_child(_make_button("ZoomOutButton", "−", "Alejar (rueda del ratón, tecla −)", zoom_out_pressed))
	add_child(_make_button("CenterButton", "◎", "Centrar el mapa en la zona metropolitana (tecla C)", center_pressed))


func _make_button(node_name: String, glyph: String, tooltip: String, sig: Signal) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = glyph
	b.tooltip_text = tooltip
	b.custom_minimum_size = BUTTON_SIZE
	b.add_theme_font_size_override("font_size", 20)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func() -> void: sig.emit())
	return b
