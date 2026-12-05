extends "res://tests/framework/test_case.gd"

## Камера: зум не зависит от размера комнаты и близкий. По высоте кадр равен
## обычной комнате, поэтому её верхняя и нижняя стены стоят на краях экрана.
## Обычная комната стоит на месте, большая следует за игроком у краёв.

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
	_test_dead_zone()
	_test_large_rooms_keep_player_visible()
	_test_room_clamp()

func _test_fixed_zoom() -> void:
	var zoom := _zoom()
	assert_true(is_equal_approx(zoom.x, zoom.y),
		"camera zoom must stay uniform")
	var visible := VIEWPORT / zoom
	assert_true(is_equal_approx(visible.y, NORMAL_SIZE.y),
		"camera frame must be exactly as tall as a normal room")
	assert_gt(visible.x, NORMAL_SIZE.x,
		"a normal room must fit in the camera horizontally")
	assert_true(is_equal_approx(GameCamera.ZOOM.y, VIEWPORT.y / NORMAL_SIZE.y),
		"base zoom must make a normal room fill the frame vertically")
	assert_eq(GameCamera.zoom_for_viewport(VIEWPORT), zoom,
		"every room must use the same viewport zoom")

func _test_normal_room_is_static() -> void:
	var zoom := _zoom()
	var corners: Array = [
		Vector2(-NORMAL_SIZE.x * 0.5, -NORMAL_SIZE.y * 0.5),
		Vector2(NORMAL_SIZE.x * 0.5, -NORMAL_SIZE.y * 0.5),
		Vector2(-NORMAL_SIZE.x * 0.5, NORMAL_SIZE.y * 0.5),
		Vector2(NORMAL_SIZE.x * 0.5, NORMAL_SIZE.y * 0.5),
	]
	for offset in corners:
		var player: Vector2 = CENTER + offset
		var target := GameCamera.solve_follow_target(
			player, CENTER, NORMAL_SIZE, VIEWPORT, GameCamera.FOLLOW_EDGE_RATIO, zoom.x)
		assert_eq(target, CENTER,
			"normal room must stay static even when the player is at %s" % str(offset))
		_assert_player_visible(player, target, zoom)

func _test_dead_zone() -> void:
	var zoom := _zoom()
	var visible := VIEWPORT / zoom
	var safe := visible * 0.5 * (1.0 - GameCamera.FOLLOW_EDGE_RATIO)
	var inside := GameCamera.solve_follow_target(
		CENTER + safe - Vector2(1.0, 1.0), CENTER, BIG_SIZE, VIEWPORT,
		GameCamera.FOLLOW_EDGE_RATIO, zoom.x)
	assert_eq(inside, CENTER,
		"camera must stay centered while the player is inside the dead zone")
	var outside := GameCamera.solve_follow_target(
		CENTER + Vector2(safe.x + 1.0, 0.0), CENTER, BIG_SIZE, VIEWPORT,
		GameCamera.FOLLOW_EDGE_RATIO, zoom.x)
	assert_gt(outside.x, CENTER.x,
		"camera must start following as soon as the player leaves the dead zone")
	assert_true(is_equal_approx(safe.y, visible.y * 0.5 * 0.8),
		"camera must reserve 20% of the half-frame before the edge")

func _test_large_rooms_keep_player_visible() -> void:
	var zoom := _zoom()
	var visible := VIEWPORT / zoom
	# big/L/long-v выше кадра: камера должна следовать по вертикали.
	for size in [BIG_SIZE, LONG_V_SIZE]:
		var max_offset_y := maxf(0.0, (size.y - visible.y) * 0.5)
		for offset in [Vector2(0, -480), Vector2(0, 480), Vector2(-400, 480)]:
			var player: Vector2 = CENTER + offset
			var target := GameCamera.solve_follow_target(
				player, CENTER, size, VIEWPORT, GameCamera.FOLLOW_EDGE_RATIO, zoom.x)
			_assert_player_visible(player, target, zoom)
			assert_le(absf(target.y - CENTER.y), max_offset_y + 0.001,
				"large room camera must stay inside the room vertically")
	# long-h полностью помещается в кадр по высоте, но проверяем и его.
	for offset in [Vector2(-800, 0), Vector2(800, 0)]:
		var player: Vector2 = CENTER + offset
		var target := GameCamera.solve_follow_target(
			player, CENTER, LONG_H_SIZE, VIEWPORT, GameCamera.FOLLOW_EDGE_RATIO, zoom.x)
		_assert_player_visible(player, target, zoom)
		assert_eq(target.y, CENTER.y,
			"long horizontal room must keep the vertical camera centered")
		assert_gt(absf(target.x - CENTER.x), 0.0,
			"long horizontal room must follow the player horizontally")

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

func _zoom() -> Vector2:
	return GameCamera.zoom_for_viewport(VIEWPORT)

func _assert_player_visible(player: Vector2, camera: Vector2, zoom: Vector2) -> void:
	var visible := VIEWPORT / zoom
	var screen := player - camera + visible * 0.5
	assert_ge(screen.x, 0.0, "player must stay inside the viewport horizontally")
	assert_le(screen.x, visible.x, "player must stay inside the viewport horizontally")
	assert_ge(screen.y, 0.0, "player must stay inside the viewport vertically")
	assert_le(screen.y, visible.y, "player must stay inside the viewport vertically")
