class_name StatisticsDialog
extends Control
## Panel de estadísticas de pasajeros del día: demanda y pasajeros
## transportados por hora, ocupación media de los trenes, espera media,
## estaciones con más demanda y acumulación, y viajes completados frente a
## pendientes. Se actualiza mientras está abierto; no detiene la simulación.

const TOP_STATIONS := 8

var demand_chart: HourlyChart
var occupancy_chart: HourlyChart
var wait_chart: HourlyChart
var demand_list: BarList
var accumulation_list: BarList
var trips_bar: StackedBar
var summary_label: Label
var scenario_label: Label


func _init() -> void:
	name = "StatisticsDialog"
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(980, 0)
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)

	var header := HBoxContainer.new()
	var title := UiTheme.label("Estadísticas de pasajeros", UiTheme.HEADING)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close := Button.new()
	close.name = "CloseButton"
	close.text = "Cerrar"
	close.pressed.connect(hide)
	header.add_child(close)
	box.add_child(header)
	summary_label = UiTheme.label("", UiTheme.MUTED)
	summary_label.name = "SummaryLabel"
	box.add_child(summary_label)

	demand_chart = HourlyChart.new(HourlyChart.Kind.BARS)
	demand_chart.name = "DemandChart"
	demand_chart.custom_minimum_size.y = 190
	box.add_child(_section("DEMANDA Y PASAJEROS TRANSPORTADOS POR HORA", demand_chart))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	box.add_child(row)
	occupancy_chart = HourlyChart.new(HourlyChart.Kind.LINE)
	occupancy_chart.name = "OccupancyChart"
	occupancy_chart.unit_format = "%s %%"
	row.add_child(_section("OCUPACIÓN MEDIA DE LOS TRENES AL SALIR (% DE LA CAPACIDAD NOMINAL)", occupancy_chart, true))
	wait_chart = HourlyChart.new(HourlyChart.Kind.LINE)
	wait_chart.name = "WaitChart"
	wait_chart.unit_format = "%s min"
	wait_chart.decimals = 1
	row.add_child(_section("ESPERA MEDIA EN EL ANDÉN POR HORA (MIN)", wait_chart, true))

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 18)
	box.add_child(row2)
	demand_list = BarList.new(PassengerInfo.SERIES_COLORS[0], 190.0)
	demand_list.name = "DemandList"
	row2.add_child(_section("ESTACIONES CON MAYOR DEMANDA (VIAJES GENERADOS)", demand_list, true))
	accumulation_list = BarList.new(PassengerInfo.SERIES_COLORS[1], 190.0)
	accumulation_list.name = "AccumulationList"
	row2.add_child(_section("ESTACIONES CON MAYOR ACUMULACIÓN (MÁXIMO ESPERANDO)", accumulation_list, true))

	trips_bar = StackedBar.new()
	trips_bar.name = "TripsBar"
	box.add_child(_section("VIAJES DEL DÍA: COMPLETADOS Y PENDIENTES", trips_bar))

	scenario_label = UiTheme.label("", UiTheme.CAPTION)
	scenario_label.name = "ScenarioLabel"
	scenario_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(scenario_label)


func open(ps: PassengerSimulation) -> void:
	show()
	refresh(ps)


func refresh(ps: PassengerSimulation) -> void:
	if not visible or ps == null:
		return
	var h := PassengerInfo.hourly(ps)
	var c := PassengerInfo.SERIES_COLORS
	demand_chart.set_series([
		{"name": "Demanda (viajes generados)", "values": h["demand"], "color": c[0]},
		{"name": "Pasajeros transportados", "values": h["transported"], "color": c[1]},
	] as Array[Dictionary])
	occupancy_chart.set_series([{"name": "Ocupación media", "values": h["occupancy"], "color": c[0]}] as Array[Dictionary])
	wait_chart.set_series([{"name": "Espera media", "values": h["wait"], "color": c[0]}] as Array[Dictionary])
	demand_list.set_rows(PassengerInfo.top_stations(ps, ps.stats.stop_generated, TOP_STATIONS))
	accumulation_list.set_rows(PassengerInfo.top_stations(ps, ps.stats.stop_peak_waiting, TOP_STATIONS))
	var st := ps.stats
	var pending := ps.waiting_total() + ps.in_access_total()
	trips_bar.set_parts([
		{"label": "Completados", "value": st.completed, "color": c[0]},
		{"label": "A bordo", "value": ps.onboard_total(), "color": c[1]},
		{"label": "Esperando o en camino al andén", "value": pending, "color": c[2]},
		{"label": "No atendidos", "value": st.unserved, "color": c[3]},
	] as Array[Dictionary])
	var ov := PassengerInfo.overview(ps)
	summary_label.text = "%s · %s generados · %s transportados · %s completados · espera media %s · ocupación media %s" % [
		st.day_profile_name, ov.fields.generated, ov.fields.transported, ov.fields.completed,
		ov.fields.average_wait, PassengerInfo.format_percent(st.average_occupancy())]
	scenario_label.text = "Escenario de demanda «%s» (%s): estimaciones de juego configurables, no estadísticas oficiales de afluencia. Demanda prevista para el día: %s viajes." % [
		ps.scenario.name, ps.scenario.status, PassengerInfo.format_count(int(round(st.expected_day_demand)))]


func _section(title: String, content: Control, expand: bool = false) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	if expand:
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UiTheme.label(title, UiTheme.SECTION))
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(content)
	return v
