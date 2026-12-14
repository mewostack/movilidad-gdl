class_name PassengerKpiView
extends VBoxContainer
## Indicadores principales de pasajeros del día (panel general) y acceso al
## panel de estadísticas.

signal statistics_requested

const KPIS := [
	["generated", "Generados"], ["transported", "Transportados"],
	["completed", "Viajes completados"], ["completed_ratio", "% completados"],
	["waiting", "Esperando"], ["in_transit", "En tránsito"],
	["average_wait", "Espera media"], ["day_demand", "Demanda del día"],
]

var values: Dictionary = {}  # clave -> Label (expuesto para pruebas)


func _init() -> void:
	name = "PassengerKpis"
	add_theme_constant_override("separation", 6)
	var header := HBoxContainer.new()
	var title := UiTheme.label("PASAJEROS HOY", UiTheme.SECTION)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(title)
	var stats := Button.new()
	stats.name = "StatisticsButton"
	stats.text = "Estadísticas"
	stats.add_theme_font_size_override("font_size", 12)
	stats.focus_mode = Control.FOCUS_NONE
	stats.pressed.connect(func() -> void: statistics_requested.emit())
	header.add_child(stats)
	add_child(header)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	add_child(grid)
	for entry in KPIS:
		var tile := PanelContainer.new()
		tile.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.SURFACE, 6, Color.TRANSPARENT, 10, 6))
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		var value := UiTheme.label("—", UiTheme.HEADING)
		value.name = "Kpi_" + entry[0]
		value.clip_text = true
		value.mouse_filter = Control.MOUSE_FILTER_PASS
		v.add_child(value)
		var caption := UiTheme.label(entry[1], UiTheme.CAPTION)
		v.add_child(caption)
		tile.add_child(v)
		grid.add_child(tile)
		values[entry[0]] = value


## `info` = PassengerInfo.overview().
func show_info(info: Dictionary) -> void:
	var f: Dictionary = info["fields"]
	for key: String in values:
		var text: String = f[key]
		if key == "day_demand":
			text = PassengerInfo.format_count(int(round(info["day_demand"])))
			values[key].tooltip_text = "Viajes previstos para hoy (%s)" % str(info["profile"]).to_lower()
		if values[key].text != text:
			values[key].text = text
