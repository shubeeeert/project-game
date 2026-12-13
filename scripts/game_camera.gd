extends Camera2D

## Камера комнаты. Зум всегда один и тот же и близкий: высота кадра равна
## обычной комнате, поэтому big/L/long не отдаляются. Обычная комната
## помещается в кадр целиком, и камера стоит в её центре. В больших комнатах
## камера стремится держать игрока в центре и плавно догоняет его, а не
## прикреплена к нему жёстко.

const TRANSITION_TIME: float = 0.22
## Базовое окно проекта. Кадр камеры по высоте должен совпадать с обычной
## комнатой (576 px), поэтому зум — 920 / 576. Для других пропорций окна
## zoom_for_viewport сохраняет ту же высоту кадра.
const BASE_VIEWPORT: Vector2 = Vector2(1920.0, 920.0)
const ZOOM: Vector2 = Vector2(
	BASE_VIEWPORT.y / RoomGrid.ROOM_HEIGHT,
	BASE_VIEWPORT.y / RoomGrid.ROOM_HEIGHT
)
## Скорость плавного преследования (1/с). За 1/8 секунды камера проходит около
## 63% оставшегося расстояния до игрока, поэтому в движении немного отстаёт.
const FOLLOW_SPEED: float = 8.0

var _tween: Tween
var _transitioning: bool = false
var _smooth_position: Vector2 = Vector2.ZERO
var _shake_time_left: float = 0.0
var _shake_duration: float = 0.0
var _shake_strength: float = 0.0
var _shake_rng := RandomNumberGenerator.new()

func _ready() -> void:
	# Камеру двигаем кодом через global_position, а не через игрока.
	ignore_rotation = true
	position_smoothing_enabled = false
	zoom = zoom_for_viewport(get_viewport_rect().size)
	_shake_rng.randomize()
	add_to_group("game_camera")
	RoomManager.room_changed.connect(_on_room_changed)
	call_deferred("_snap_to_current_room")

## Один и тот же зум для всех комнат. Он подбирается только по высоте окна:
## кадр по вертикали всегда равен обычной комнате, поэтому её верхняя и
## нижняя стены стоят ровно на краях экрана. Комната не влияет на зум.
static func zoom_for_viewport(viewport_size: Vector2) -> Vector2:
	if viewport_size.y <= 0.0:
		return ZOOM
	var factor := viewport_size.y / RoomGrid.ROOM_HEIGHT
	return Vector2(factor, factor)

## Встряска камеры для ударов и прыжков боссов. Сила — в пикселях,
## длительность — в секундах. Повторный вызов не суммирует смещение.
func shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_time_left = maxf(_shake_time_left, duration)
	_shake_duration = maxf(_shake_duration, duration)

func _process(delta: float) -> void:
	_update_zoom()
	_update_shake(delta)
	if _transitioning:
		_smooth_position = global_position
		global_position = global_position.round()
		return
	var target := _camera_target()
	if target.distance_to(_smooth_position) > 0.01:
		_smooth_position = smooth_step(_smooth_position, target, delta)
	global_position = _smooth_position.round()

## Зум не зависит от комнаты. Он обновляется только если поменялся размер
## окна, чтобы обычная комната и дальше занимала кадр по высоте.
func _update_zoom() -> void:
	var target := zoom_for_viewport(get_viewport_rect().size)
	if not zoom.is_equal_approx(target):
		zoom = target

func _update_shake(delta: float) -> void:
	if _shake_time_left <= 0.0:
		if offset != Vector2.ZERO:
			offset = Vector2.ZERO
		return
	_shake_time_left -= delta
	var fade := clampf(_shake_time_left / maxf(_shake_duration, 0.001), 0.0, 1.0)
	offset = Vector2(
		_shake_rng.randf_range(-1.0, 1.0),
		_shake_rng.randf_range(-1.0, 1.0)
	) * _shake_strength * fade
	if _shake_time_left <= 0.0:
		offset = Vector2.ZERO
		_shake_strength = 0.0
		_shake_duration = 0.0

## Мгновенно прыгнуть к центру текущей комнаты (загрузка игры).
func _snap_to_current_room() -> void:
	var room := RoomManager.current_room
	if room == null:
		return
	_transitioning = false
	_update_zoom()
	_smooth_position = RoomManager.room_container.global_position
	global_position = _smooth_position.round()

func _on_room_changed(_pos: Vector2i, _room_type: String) -> void:
	var room := RoomManager.current_room
	if room == null:
		return
	var target: Vector2 = RoomManager.room_container.global_position

	if _tween and _tween.is_valid():
		_tween.kill()
	_transitioning = false

	# Первая комната после загрузки игры — без анимации.
	if not is_instance_valid(room) or global_position.distance_to(target) < 1.0:
		_smooth_position = target
		global_position = target.round()
		_update_zoom()
		return

	_transitioning = true
	_update_zoom()
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_CUBIC)
	_tween.set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "global_position", target, TRANSITION_TIME)
	_tween.finished.connect(_on_transition_finished)

func _on_transition_finished() -> void:
	_transitioning = false
	_smooth_position = global_position
	global_position = _smooth_position.round()

## Куда камера должна смотреть в текущей комнате. В обычной комнате это
## всегда центр; в большой — сам игрок, насколько его позиция помещается
## внутри комнаты. Движение к цели выполняет smooth_step.
func _camera_target() -> Vector2:
	var room := RoomManager.current_room
	if room == null:
		return global_position
	var center: Vector2 = RoomManager.room_container.global_position
	var room_size := _room_size(room)
	var viewport_size := get_viewport_rect().size
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return center
	return solve_follow_target(player.global_position, center, room_size, viewport_size, zoom.x)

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
