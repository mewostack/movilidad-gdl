class_name LegendPanel
extends PanelContainer
## Leyenda de colores y elementos cartográficos (plegable).
## Las entradas de trazado se generan a partir de los niveles presentes en
## los datos cargados.

var _body: VBoxContainer
var _toggle: Button


func _init() -> void:
	name = "LegendPanel"
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	margin.add_child(root)

	var header := HBoxContainer.new()
	var title := UiTheme.label("LEYENDA", UiTheme.SECTION)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_toggle = Button.new()
	_toggle.name = "ToggleButton"
	_toggle.theme_type_variation = "FlatRowButton"
	_toggle.text = "Ocultar"
	_toggle.add_theme_font_size_override("font_size", 11)
	_toggle.pressed.connect(_on_toggle)
	header.add_child(_toggle)
	root.add_child(header)

	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 3)
	root.add_child(_body)


func setup(network: TransportNetwork) -> void:
	for line in network.get_lines():
		for level in line.route_levels():
			_add_row(LegendSwatch.new(LegendSwatch.Kind.ROUTE, line.color, level),
				"%s · %s" % [line.name, TransportVocabulary.route_level_label(level).to_lower()])
		_add_row(LegendSwatch.new(LegendSwatch.Kind.STATION, line.color), "Estación")
		_add_row(LegendSwatch.new(LegendSwatch.Kind.TERMINAL, line.color), "Estación terminal")
		_add_row(LegendSwatch.new(LegendSwatch.Kind.TRAIN, Color.WHITE, "forward"), "Tren hacia %s" % line.last_station().name)
		_add_row(LegendSwatch.new(LegendSwatch.Kind.TRAIN, Color.WHITE, "backward"), "Tren hacia %s" % line.first_station().name)
	_add_row(LegendSwatch.new(LegendSwatch.Kind.CONTEXT_RAIL), "Otras vías férreas")
	_add_row(LegendSwatch.new(LegendSwatch.Kind.ROAD, Color.WHITE, "motorway"), "Autopista / vía rápida")
	_add_row(LegendSwatch.new(LegendSwatch.Kind.ROAD, Color.WHITE, "primary"), "Avenida principal")
	_add_row(LegendSwatch.new(LegendSwatch.Kind.ROAD, Color.WHITE, "secondary"), "Avenida secundaria")
	_add_row(LegendSwatch.new(LegendSwatch.Kind.MUNICIPALITY), "Municipio y límite")


func _add_row(swatch: Control, text: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(swatch)
	var l := UiTheme.label(text, UiTheme.MUTED)
	l.add_theme_font_size_override("font_size", 12)
	row.add_child(l)
	_body.add_child(row)


func _on_toggle() -> void:
	_body.visible = not _body.visible
	_toggle.text = "Ocultar" if _body.visible else "Mostrar"
