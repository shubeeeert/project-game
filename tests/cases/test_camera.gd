extends "res://tests/framework/test_case.gd"

## Камера: зум не зависит от размера комнаты. Обычная комната стоит на месте,
## большая следует за игроком у краёв так, чтобы он оставался в кадре.

const GameCamera = preload("res://scripts/game_camera.gd")

const VIEWPORT: Vector2 = Vector2(1920.0, 920.0)
const CENTER: Vector2 = Vector2(1000.0, 1000.0)
const NORMAL_SIZE: Vector2 = Vector2(960.0, 576.0)
const BIG_SIZE: Vector2 = Vector2(1792.0, 1024.0)
const LONG_H_SIZE: Vector2 = Vector2(1792.0, 576.0)
const LONG_V_SIZE: Vector2 = Vector2(960.0, 1024.0)

func run() -> void:
	_test_fixed_zoom()
	_test_normal_room_is_static()
	_test_large_rooms_keep_player_visible()
	_test_room_clamp()

func _test_fixed_zoom() -> void:
	assert_eq(GameCamera.ZOOM, Vector2.ONE,
		"camera must keep one close zoom for every room size")
	assert_eq(GameCamera.solve_follow_target(
		CENTER, CENTER, NORMAL_SIZE, VIEWPORT), CENTER,
		"normal room must not move the camera")

func _test_normal_room_is_static() -> void:
	var corners: Array = [
		Vector2(-NORMAL_SIZE.x * 0.5, -NORMAL_SIZE.y * 0.5),
		Vector2(NORMAL_SIZE.x * 0.5, -NORMAL_SIZE.y * 0.5),
		Vector2(-NORMAL_SIZE.x * 0.5, NORMAL_SIZE.y * 0.5),
		Vector2(NORMAL_SIZE.x * 0.5, NORMAL_SIZE.y * 0.5),
	]
	for offset in corners:
		var player: Vector2 = CENTER + offset
		var target := GameCamera.solve_follow_target(player, CENTER, NORMAL_SIZE, VIEWPORT)
		assert_eq(target, CENTER,
			"normal room must stay static even when the player is at %s" % str(offset))
		_assert_player_visible(player, target)

func _test_large_rooms_keep_player_visible() -> void:
	# big/L/long-v выше кадра: камера должна следовать по вертикали.
	for size in [BIG_SIZE, LONG_V_SIZE]:
		for offset in [Vector2(0, -480), Vector2(0, 480), Vector2(-400, 480)]:
			var player: Vector2 = CENTER + offset
			var target := GameCamera.solve_follow_target(player, CENTER, size, VIEWPORT)
			_assert_player_visible(player, target)
			assert_ge(target.y, CENTER.y - 64.0,
				"large room camera must not leave the room vertically")
			assert_le(target.y, CENTER.y + 64.0,
				"large room camera must stay inside the room vertically")
	# long-h полностью помещается в кадр по высоте, но проверяем и его.
	for offset in [Vector2(-800, 0), Vector2(800, 0)]:
		var player: Vector2 = CENTER + offset
		var target := GameCamera.solve_follow_target(player, CENTER, LONG_H_SIZE, VIEWPORT)
		_assert_player_visible(player, target)
		assert_eq(target.y, CENTER.y,
			"long horizontal room must keep the vertical camera centered")

func _test_room_clamp() -> void:
	var room_size := Vector2(2000.0, 1200.0)
	var visible := Vector2(800.0, 600.0)
	var clamped := GameCamera.clamp_to_room(
		CENTER, room_size, visible, CENTER + Vector2(5000.0, 5000.0))
	assert_eq(clamped, CENTER + Vector2(600.0, 300.0),
		"camera clamp must keep the view inside the room")
	var inside := GameCamera.clamp_to_room(
		CENTER, room_size, visible, CENTER + Vector2(120.0, -80.0))
	assert_eq(inside, CENTER + Vector2(120.0, -80.0),
		"camera clamp must keep an already valid target")

func _assert_player_visible(player: Vector2, camera: Vector2) -> void:
	var screen := player - camera + VIEWPORT * 0.5
	assert_ge(screen.x, 0.0, "player must stay inside the viewport horizontally")
	assert_le(screen.x, VIEWPORT.x, "player must stay inside the viewport horizontally")
	assert_ge(screen.y, 0.0, "player must stay inside the viewport vertically")
	assert_le(screen.y, VIEWPORT.y, "player must stay inside the viewport vertically")
