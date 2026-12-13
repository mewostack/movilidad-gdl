class_name ErrorOverlay
extends PanelContainer
## Aviso de errores de carga de datos. Bloqueante si el mapa no puede
## funcionar; si no, se muestra como aviso que puede cerrarse.

var _title: Label
var _list: Label
var _close: Button


func _init() -> void:
	name = "ErrorOverlay"
	visible = false
	custom_minimum_size = Vector2(560, 0)
	add_theme_stylebox_override("panel", UiTheme.box(Color(0.1, 0.06, 0.07, 0.97), 10, UiTheme.ERROR, 20, 16))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	_title = UiTheme.label("", UiTheme.HEADING)
	box.add_child(_title)
	_list = UiTheme.label("", UiTheme.MUTED)
	_list.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.custom_minimum_size.x = 520
	box.add_child(_list)
	_close = Button.new()
	_close.text = "Cerrar aviso"
	_close.size_flags_horizontal = Control.SIZE_SHRINK_END
	_close.pressed.connect(hide)
	box.add_child(_close)


func show_errors(errors: PackedStringArray, blocking: bool) -> void:
	_title.text = "No se pudieron cargar los datos del juego" if blocking else "Algunos datos no se cargaron"
	var shown := errors.slice(0, 12)
	var text := "• " + "\n• ".join(shown)
	if errors.size() > shown.size():
		text += "\n… y %d errores más (ver la consola)." % (errors.size() - shown.size())
	_list.text = text
	_close.visible = not blocking
	visible = true
