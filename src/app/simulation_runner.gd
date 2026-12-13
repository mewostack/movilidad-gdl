class_name SimulationRunner
extends Node
## Puente entre el bucle de Godot y la simulación: entrega el tiempo real de
## cada fotograma a RailSimulation (que avanza por pasos fijos) y notifica a
## la presentación. Es el único punto que conoce el `_process` del motor;
## sustituir el núcleo por una GDExtension en Rust sólo afectaría aquí.

signal frame_advanced(alpha: float)
signal simulation_reset
signal state_changed

var simulation: RailSimulation


func setup(simulation_instance: RailSimulation) -> void:
	simulation = simulation_instance
	simulation_reset.emit()
	state_changed.emit()


func _process(delta: float) -> void:
	if simulation == null:
		return
	simulation.advance(delta)
	frame_advanced.emit(simulation.clock.interpolation_alpha())


func play() -> void:
	if simulation:
		simulation.clock.start()
		state_changed.emit()


func pause() -> void:
	if simulation:
		simulation.clock.pause()
		state_changed.emit()


func toggle() -> void:
	if simulation:
		simulation.clock.toggle()
		state_changed.emit()


func set_speed(multiplier: int) -> void:
	if simulation and simulation.clock.set_speed_multiplier(multiplier):
		state_changed.emit()


func reset_day() -> void:
	if simulation:
		simulation.reset_day()
		simulation_reset.emit()
		state_changed.emit()


func apply_config(config: OperationsConfig) -> void:
	if simulation:
		simulation.apply_config(config)
		simulation_reset.emit()
		state_changed.emit()


func is_running() -> bool:
	return simulation != null and simulation.clock.running
