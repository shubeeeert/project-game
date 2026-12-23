extends Camera2D

## На стандартной арене оставляем место для интерфейса и дверей.
## В больших комнатах камера плавно следует за локальным игроком.
const TRANSITION_TIME: float = 0.22
const BASE_VIEWPORT := Vector2(1920,920)
const BOARD_HEIGHT := 704.0
const BOARD_WIDTH := 1190.0
const ZOOM := Vector2.ONE * (BASE_VIEWPORT.y / BOARD_HEIGHT)
const FOLLOW_SPEED: float = 8.0

var _transition_start := Vector2.ZERO
var _transition_elapsed := 0.0
var _last_target := Vector2.ZERO
var _shake_pixels := Vector2.ZERO
var _transitioning: bool = false
var _smooth_position: Vector2 = Vector2.ZERO
var _shake_time_left: float = 0.0
var _shake_duration: float = 0.0
var _shake_strength: float = 0.0
var _shake_rng := RandomNumberGenerator.new()

func _ready() -> void:
	# Камеру двигаем кодом через global_position, а не через игрока.
	process_priority = 100
	ignore_rotation = true
	position_smoothing_enabled = false
	zoom = zoom_for_viewport(get_viewport_rect().size)
	_shake_rng.randomize()
	add_to_group("game_camera")
	RoomManager.room_changed.connect(_on_room_changed)
	call_deferred("_snap_to_current_room")

static func zoom_for_viewport(viewport_size: Vector2) -> Vector2:
	if viewport_size.y <= 0.0:
		return ZOOM
	var factor := minf(viewport_size.y / BOARD_HEIGHT, viewport_size.x / BOARD_WIDTH)
	return Vector2(factor, factor)

## Встряска камеры для ударов и прыжков боссов. Сила — в пикселях,
## длительность — в секундах. Повторный вызов не суммирует смещение.
func shake(strength: float, duration: float) -> void:
	var settings := get_node_or_null("/root/SoundManager")
	if settings and settings.reduce_motion:
		return
	_shake_strength = maxf(_shake_strength, strength)
	_shake_time_left = maxf(_shake_time_left, duration)
	_shake_duration = maxf(_shake_duration, duration)

func _process(delta: float) -> void:
	_update_zoom()
	_update_shake(delta)
	var target := _camera_target()
	if _transitioning:
		_transition_elapsed += delta
		var t := minf(1.0, _transition_elapsed / TRANSITION_TIME)
		_smooth_position = _transition_start.lerp(target, 1.0 - pow(1.0 - t, 3.0))
		_transitioning = t < 1.0
	else:
		# Переносим кадр на тот же шаг, что и героя. Сглаживаем только
		# скачки при телепорте и коррекции позиции по сети.
		var step := target - _last_target
		if step.length_squared() <= 48.0 * 48.0:
			_smooth_position += step
		_smooth_position = smooth_step(_smooth_position, target, delta)
		if _smooth_position.distance_squared_to(target) < 0.01:
			_smooth_position = target
	_last_target = target
	_present()

func _present() -> void:
	var scale_px := zoom * get_viewport().get_final_transform().get_scale()
	scale_px = scale_px.max(Vector2.ONE * 0.001)
	global_position = pixel_aligned(_smooth_position, scale_px)
	offset = _shake_pixels.round() / scale_px
	force_update_scroll()

static func pixel_aligned(point: Vector2, scale_px: Vector2) -> Vector2:
	return (point * scale_px).round() / scale_px

## Зум не зависит от комнаты. Он обновляется только если поменялся размер
## окна, чтобы обычная комната и дальше занимала кадр по высоте.
func _update_zoom() -> void:
	var target := zoom_for_viewport(get_viewport_rect().size)
	if not zoom.is_equal_approx(target):
		zoom = target

func _update_shake(delta: float) -> void:
	if _shake_time_left <= 0.0:
		_shake_pixels = Vector2.ZERO
		return
	_shake_time_left -= delta
	var fade := clampf(_shake_time_left / maxf(_shake_duration, 0.001), 0.0, 1.0)
	_shake_pixels = Vector2(
		_shake_rng.randf_range(-1.0, 1.0),
		_shake_rng.randf_range(-1.0, 1.0)
	) * _shake_strength * fade
	if _shake_time_left <= 0.0:
		_shake_pixels = Vector2.ZERO
		_shake_strength = 0.0
		_shake_duration = 0.0

## Мгновенно прыгнуть к центру текущей комнаты (загрузка игры).
func _snap_to_current_room() -> void:
	var room := RoomManager.current_room
	if room == null:
		return
	_transitioning = false
	_update_zoom()
	_last_target = _camera_target()
	_smooth_position = _last_target
	_present()

func _on_room_changed(_pos: Vector2i, _room_type: String) -> void:
	_update_zoom()
	_transition_start = global_position
	_transition_elapsed = 0.0
	_last_target = _camera_target()
	_transitioning = _transition_start.distance_squared_to(_last_target) >= 1.0
	if not _transitioning:
		_snap_to_current_room()

func _camera_target() -> Vector2:
	var room := RoomManager.current_room
	if not is_instance_valid(room):
		return global_position
	var center: Vector2 = RoomManager.room_container.global_position
	var size := _room_size(room)
	var viewport_size := get_viewport_rect().size
	if size.x <= viewport_size.x / zoom.x and size.y <= viewport_size.y / zoom.y:
		return center
	for actor in get_tree().get_nodes_in_group("player"):
		if actor is Node2D and actor.get("network_remote") != true:
			return solve_follow_target(actor.global_position, center, size, viewport_size, zoom.x)
	return center

## Размер комнаты в мировых пикселях. Для big/long/L он больше базового.
func _room_size(room: Node2D) -> Vector2:
	var width := RoomGrid.ROOM_WIDTH
	var height := RoomGrid.ROOM_HEIGHT
	var custom_width: Variant = room.get("room_width")
	var custom_height: Variant = room.get("room_height")
	if custom_width is float and float(custom_width) > 0.0:
		width = float(custom_width)
	if custom_height is float and float(custom_height) > 0.0:
		height = float(custom_height)
	return Vector2(width, height)

## Целевая точка камеры — сам игрок, но только пока кадр остаётся внутри
## комнаты. У стен цель упирается в границу, и игрок может сместиться к краю
## экрана. В обычной комнате кадр покрывает её целиком, поэтому цель — центр.
static func solve_follow_target(player_pos: Vector2, room_center: Vector2, room_size: Vector2, viewport_size: Vector2, zoom: float = 1.0) -> Vector2:
	var visible := viewport_size / maxf(zoom, 0.001)
	return clamp_to_room(room_center, room_size, visible, player_pos)

## Один шаг плавного преследования. Камера сокращает отставание от цели
## экспоненциально и не приклеена к игроку: при движении она чуть позади,
## а после остановки плавно догоняет его.
static func smooth_step(current: Vector2, target: Vector2, delta: float) -> Vector2:
	if delta <= 0.0:
		return current
	var weight := 1.0 - exp(-FOLLOW_SPEED * delta)
	return current.lerp(target, weight)

## Не даёт камере выйти за пределы комнаты. Если комната меньше кадра по
## оси — камера держится строго по центру этой оси.
static func clamp_to_room(room_center: Vector2, room_size: Vector2, visible_size: Vector2, desired: Vector2) -> Vector2:
	var result := room_center
	var min_x := room_center.x - room_size.x * 0.5 + visible_size.x * 0.5
	var max_x := room_center.x + room_size.x * 0.5 - visible_size.x * 0.5
	if min_x <= max_x:
		result.x = clampf(desired.x, min_x, max_x)
	var min_y := room_center.y - room_size.y * 0.5 + visible_size.y * 0.5
	var max_y := room_center.y + room_size.y * 0.5 - visible_size.y * 0.5
	if min_y <= max_y:
		result.y = clampf(desired.y, min_y, max_y)
	return result
