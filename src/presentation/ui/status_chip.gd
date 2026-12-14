class_name StatusChip
extends HBoxContainer
## Indicador de nivel de servicio: punto de color y etiqueta de texto (el
## color nunca va solo).

var label: Label
var _dot: Control
var _color := Color.WHITE


func _init() -> void:
	add_theme_constant_override("separation", 6)
	_dot = Control.new()
	_dot.custom_minimum_size = Vector2(10, 10)
	_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dot.draw.connect(func() -> void: _dot.draw_circle(_dot.size * 0.5, 5.0, _color))
	add_child(_dot)
	label = UiTheme.label("—")
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(label)


func set_status(text: String, color: Color) -> void:
	if label.text != text:
		label.text = text
	if color != _color:
		_color = color
		_dot.queue_redraw()
