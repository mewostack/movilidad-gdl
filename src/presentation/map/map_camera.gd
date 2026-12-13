class_name MapCamera
extends Camera2D
## Cámara del mapa: zoom hacia un punto, desplazamiento, límites y
## animaciones. El zoom se expresa en píxeles por unidad del mundo (≈ metro).

signal view_changed

const MIN_ZOOM := 0.008
const MAX_ZOOM := 2.0

## Rectángulo del mundo que el centro de la cámara no puede abandonar.
var pan_bounds := Rect2()
var _tween: Tween


func _ready() -> void:
	anchor_mode = Camera2D.ANCHOR_MODE_DRAG_CENTER
	position_smoothing_enabled = false


func zoom_level() -> float:
	return zoom.x


func set_zoom_level(value: float) -> void:
	var z := clampf(value, MIN_ZOOM, MAX_ZOOM)
	zoom = Vector2(z, z)
	_clamp_position()
	view_changed.emit()


func set_center(world: Vector2) -> void:
	position = world
	_clamp_position()
	view_changed.emit()


## Convierte un punto de la pantalla (px del viewport) a coordenadas del mundo.
func screen_to_world(screen_point: Vector2) -> Vector2:
	return position + (screen_point - get_viewport_rect().size * 0.5) / zoom.x


func world_to_screen(world: Vector2) -> Vector2:
	return (world - position) * zoom.x + get_viewport_rect().size * 0.5


## Aplica un factor de zoom manteniendo fijo el punto bajo `screen_point`.
func zoom_at_screen_point(factor: float, screen_point: Vector2) -> void:
	stop_animation()
	var before := screen_to_world(screen_point)
	zoom = Vector2.ONE * clampf(zoom.x * factor, MIN_ZOOM, MAX_ZOOM)
	position += before - screen_to_world(screen_point)
	_clamp_position()
	view_changed.emit()


func pan_by_screen_delta(delta_px: Vector2) -> void:
	stop_animation()
	position -= delta_px / zoom.x
	_clamp_position()
	view_changed.emit()


func animate_to(target_center: Vector2, target_zoom: float, duration: float = 0.45) -> void:
	stop_animation()
	target_zoom = clampf(target_zoom, MIN_ZOOM, MAX_ZOOM)
	if duration <= 0.0:
		zoom = Vector2.ONE * target_zoom
		set_center(target_center)
		return
	var start_center := position
	var start_zoom := zoom.x
	_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_method(func(t: float) -> void:
		# Interpolación logarítmica del zoom: velocidad visual uniforme.
		zoom = Vector2.ONE * exp(lerpf(log(start_zoom), log(target_zoom), t))
		position = start_center.lerp(target_center, t)
		_clamp_position()
		view_changed.emit(), 0.0, 1.0, duration)


func stop_animation() -> void:
	if _tween and _tween.is_valid():
		_tween.kill()


func _clamp_position() -> void:
	if pan_bounds.has_area():
		position = position.clamp(pan_bounds.position, pan_bounds.end)
