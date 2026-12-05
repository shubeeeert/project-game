extends Camera2D

## Камера, привязанная к центру текущей комнаты.
## При переходе между комнатами плавно (но быстро) переезжает в новую комнату,
## как в The Binding of Isaac.

const TRANSITION_TIME: float = 0.22

var _tween: Tween
var _shake_time_left: float = 0.0
var _shake_duration: float = 0.0
var _shake_strength: float = 0.0
var _shake_rng := RandomNumberGenerator.new()

func _ready() -> void:
	# Камеру двигаем кодом через global_position, а не через игрока.
	ignore_rotation = true
	position_smoothing_enabled = false
	_shake_rng.randomize()
	add_to_group("game_camera")
	RoomManager.room_changed.connect(_on_room_changed)
	call_deferred("_snap_to_current_room")

## Встряска камеры для ударов и прыжков боссов. Сила — в пикселях,
## длительность — в секундах. Повторный вызов не суммирует смещение.
func shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_time_left = maxf(_shake_time_left, duration)
	_shake_duration = maxf(_shake_duration, duration)

func _process(delta: float) -> void:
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
	global_position = RoomManager.room_container.global_position
	zoom = _zoom_for_room(room)

func _on_room_changed(_pos: Vector2i, _room_type: String) -> void:
	var room := RoomManager.current_room
	if room == null:
		return
	var target: Vector2 = RoomManager.room_container.global_position
	var target_zoom := _zoom_for_room(room)

	if _tween and _tween.is_valid():
		_tween.kill()

	# Первая комната после загрузки игры — без анимации.
	if not is_instance_valid(room) or global_position.distance_to(target) < 1.0:
		global_position = target
		zoom = target_zoom
		return

	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_CUBIC)
	_tween.set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "global_position", target, TRANSITION_TIME)
	_tween.parallel().tween_property(self, "zoom", target_zoom, TRANSITION_TIME)

## Большие комнаты (big/long/L) не помещаются в кадр целиком — отдаляем камеру.
func _zoom_for_room(room: Node2D) -> Vector2:
	var width := RoomGrid.ROOM_WIDTH
	var height := RoomGrid.ROOM_HEIGHT
	var custom_width: Variant = room.get("room_width")
	var custom_height: Variant = room.get("room_height")
	if custom_width is float and float(custom_width) > 0.0:
		width = float(custom_width)
	if custom_height is float and float(custom_height) > 0.0:
		height = float(custom_height)
	var viewport := get_viewport_rect().size
	if viewport.x <= 0.0 or viewport.y <= 0.0:
		return Vector2.ONE
	var margin := 48.0
	var factor := minf(
		viewport.x / maxf(width + margin, 1.0),
		viewport.y / maxf(height + margin, 1.0)
	)
	factor = clampf(factor, 0.45, 1.0)
	return Vector2(factor, factor)
