class_name TimeControls
extends HBoxContainer
## Fecha, hora y estado de la simulación con los controles de tiempo
## (reproducir, pausar, reiniciar el día y multiplicadores de velocidad).

signal play_pressed
signal pause_pressed
signal restart_pressed
signal speed_selected(multiplier: int)

var date_label: Label
var time_label: Label
var state_badge: Label
var play_button: IconButton
var pause_button: IconButton
var restart_button: IconButton
var speed_buttons: Dictionary = {}  # multiplicador -> Button


func _init() -> void:
	name = "TimeControls"
	add_theme_constant_override("separation", 6)
	alignment = BoxContainer.ALIGNMENT_CENTER

	var clock_box := VBoxContainer.new()
	clock_box.add_theme_constant_override("separation", -3)
	clock_box.alignment = BoxContainer.ALIGNMENT_CENTER
	time_label = UiTheme.label("--:--:--", UiTheme.HEADING)
	time_label.name = "TimeLabel"
	time_label.add_theme_font_size_override("font_size", 22)
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	time_label.custom_minimum_size.x = 112
	date_label = UiTheme.label("", UiTheme.CAPTION)
	date_label.name = "DateLabel"
	date_label.add_theme_font_size_override("font_size", 12)
	date_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock_box.add_child(time_label)
	clock_box.add_child(date_label)
	add_child(clock_box)

	state_badge = UiTheme.label("", UiTheme.CAPTION)
	state_badge.name = "StateBadge"
	state_badge.custom_minimum_size.x = 104
	state_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	state_badge.add_theme_font_size_override("font_size", 12)
	add_child(state_badge)

	play_button = IconButton.new(IconButton.Icon.PLAY, "Iniciar / reanudar la simulación (Espacio)")
	play_button.name = "PlayButton"
	play_button.pressed.connect(func() -> void: play_pressed.emit())
	add_child(play_button)
	pause_button = IconButton.new(IconButton.Icon.PAUSE, "Pausar la simulación (Espacio)")
	pause_button.name = "PauseButton"
	pause_button.pressed.connect(func() -> void: pause_pressed.emit())
	add_child(pause_button)
	restart_button = IconButton.new(IconButton.Icon.RESTART, "Reiniciar el día")
	restart_button.name = "RestartButton"
	restart_button.pressed.connect(func() -> void: restart_pressed.emit())
	add_child(restart_button)

	var sep := VSeparator.new()
	add_child(sep)
	var group := ButtonGroup.new()
	for i in SimulationClock.SPEED_MULTIPLIERS.size():
		var m: int = SimulationClock.SPEED_MULTIPLIERS[i]
		var b := Button.new()
		b.name = "Speed%dx" % m
		b.text = "%dx" % m
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "Velocidad %dx (tecla %d)" % [m, i + 1]
		b.custom_minimum_size = Vector2(40, 30)
		b.add_theme_font_size_override("font_size", 12)
		b.pressed.connect(func() -> void: speed_selected.emit(m))
		add_child(b)
		speed_buttons[m] = b


## Refleja el estado del reloj.
func show_clock(clock: SimulationClock) -> void:
	time_label.text = clock.formatted_time()
	date_label.text = clock.formatted_date()
	if clock.running:
		state_badge.text = "● EN MARCHA · %dx" % clock.speed_multiplier
		state_badge.add_theme_color_override("font_color", Color("#3fb950"))
	else:
		state_badge.text = "❚❚ EN PAUSA"
		state_badge.add_theme_color_override("font_color", UiTheme.WARNING)
	play_button.disabled = clock.running
	pause_button.disabled = not clock.running
	play_button.queue_redraw()
	pause_button.queue_redraw()
	var b: Button = speed_buttons.get(clock.speed_multiplier)
	if b and not b.button_pressed:
		b.set_pressed_no_signal(true)
