extends "res://tests/framework/test_case.gd"

## Миникарта: форма и размер комнаты рисуются по её блокам, а связи выходят
## из реальных дверных клеток на занятых участках границы.

const MinimapScript = preload("res://scripts/minimap.gd")
const RoomShape = preload("res://scripts/generation/core/room_shape.gd")

const DIRECTIONS: Array = ["up", "down", "left", "right"]
const SIDE_FOR_DIRECTION: Dictionary = {
	"up": "north",
	"down": "south",
	"left": "west",
	"right": "east",
}

func run() -> void:
	_test_extents()
	_test_icon_sizes()
	_test_door_anchors()
	_test_l_shaped_door_sides()
	_test_connection_endpoints()
	_test_background_transparency()
	_test_expanded_layout()
	_test_tab_binding()

func _test_extents() -> void:
	var expected := {
		0: Vector2i(1, 1),
		1: Vector2i(2, 2),
		2: Vector2i(2, 1),
		3: Vector2i(1, 2),
		4: Vector2i(2, 2),
		5: Vector2i(2, 2),
		6: Vector2i(2, 2),
		7: Vector2i(2, 2),
	}
	for class_index in range(RoomShape.SHAPE_CLASS_COUNT):
		var room := _room_for_class(class_index)
		assert_eq(MinimapScript.room_extent(room), expected[class_index],
			"minimap extent must follow shape class %d" % class_index)
		assert_eq(MinimapScript.room_extent(room),
			Vector2i(RoomShape.block_cols(room), RoomShape.block_rows(room)),
			"minimap extent must match the shape block grid for class %d" % class_index)

func _test_icon_sizes() -> void:
	var center := Vector2(100.0, 100.0)
	var unit := 10.0
	var normal := _room(RoomShape.SHAPE_NORMAL, 0)
	var big := _room(RoomShape.SHAPE_BIG, 0)
	var long_h := _room(RoomShape.SHAPE_LONG, 0)
	var long_v := _room(RoomShape.SHAPE_LONG, 1)
	var normal_rect := MinimapScript.icon_rect(normal, center, unit)
	var big_rect := MinimapScript.icon_rect(big, center, unit)
	var long_h_rect := MinimapScript.icon_rect(long_h, center, unit)
	var long_v_rect := MinimapScript.icon_rect(long_v, center, unit)
	assert_eq(normal_rect, Rect2(95.0, 95.0, 10.0, 10.0),
		"normal room must occupy one minimap block")
	assert_eq(big_rect, Rect2(90.0, 90.0, 20.0, 20.0),
		"big room must occupy a 2x2 block square")
	assert_eq(long_h_rect, Rect2(90.0, 95.0, 20.0, 10.0),
		"long horizontal room must be twice as wide as a normal room")
	assert_eq(long_v_rect, Rect2(95.0, 90.0, 10.0, 20.0),
		"long vertical room must be twice as tall as a normal room")
	assert_gt(big_rect.get_area(), normal_rect.get_area() * 3.9,
		"big room icon must be visibly larger than a normal one")

func _test_door_anchors() -> void:
	for class_index in range(RoomShape.SHAPE_CLASS_COUNT):
		var room := _room_for_class(class_index)
		var rect := MinimapScript.icon_rect(room, Vector2(100.0, 100.0), 8.0)
		for direction in DIRECTIONS:
			if not bool(room.get("doors", {}).get(direction, false)):
				continue
			var anchor: Vector2 = MinimapScript.door_anchor(room, direction, rect)
			var expected := _expected_anchor(room, direction, rect)
			_assert_vec_approx(anchor, expected, 0.001,
				"class %d %s door must use its real cell" % [class_index, direction])
			assert_true(_point_in_rect(anchor, rect),
				"class %d %s door anchor must stay on the icon" % [class_index, direction])
			match direction:
				"up":
					assert_true(is_equal_approx(anchor.y, rect.position.y),
						"class %d up door must attach to the top edge" % class_index)
				"down":
					assert_true(is_equal_approx(anchor.y, rect.end.y),
						"class %d down door must attach to the bottom edge" % class_index)
				"left":
					assert_true(is_equal_approx(anchor.x, rect.position.x),
						"class %d left door must attach to the left edge" % class_index)
				"right":
					assert_true(is_equal_approx(anchor.x, rect.end.x),
						"class %d right door must attach to the right edge" % class_index)

func _test_l_shaped_door_sides() -> void:
	var center := Vector2(100.0, 100.0)
	var unit := 8.0
	# L, orientation 0: блоки (0,0), (1,0), (0,1). Южная сторона занята только
	# левым блоком, восточная — только верхним.
	var l0 := _room(RoomShape.SHAPE_L, 0)
	var rect0 := MinimapScript.icon_rect(l0, center, unit)
	var south := MinimapScript.door_anchor(l0, "down", rect0)
	var east := MinimapScript.door_anchor(l0, "right", rect0)
	assert_lt(south.x, rect0.position.x + rect0.size.x * 0.5,
		"L-room south door must stay on the occupied left half")
	assert_lt(east.y, rect0.position.y + rect0.size.y * 0.5,
		"L-room east door must stay on the occupied top half")
	assert_false(is_equal_approx(south.x, center.x),
		"L-room door must not be placed in the missing corner")

	# L, orientation 1: блоки (0,0), (1,0), (1,1). Западная сторона занята
	# только верхним блоком, южная — только правым.
	var l1 := _room(RoomShape.SHAPE_L, 1)
	var rect1 := MinimapScript.icon_rect(l1, center, unit)
	var west := MinimapScript.door_anchor(l1, "left", rect1)
	var south1 := MinimapScript.door_anchor(l1, "down", rect1)
	assert_lt(west.y, rect1.position.y + rect1.size.y * 0.5,
		"L-room west door must stay on the occupied top half")
	assert_gt(south1.x, rect1.position.x + rect1.size.x * 0.5,
		"L-room south door must stay on the occupied right half")

func _test_connection_endpoints() -> void:
	var left_room := _room(RoomShape.SHAPE_NORMAL, 0)
	var right_room := _room(RoomShape.SHAPE_NORMAL, 0)
	var left_rect := MinimapScript.icon_rect(left_room, Vector2(100.0, 100.0), 10.0)
	var right_rect := MinimapScript.icon_rect(right_room, Vector2(122.0, 100.0), 10.0)
	var from_point := MinimapScript.door_anchor(left_room, "right", left_rect)
	var to_point := MinimapScript.door_anchor(right_room, "left", right_rect)
	assert_lt(from_point.x, to_point.x,
		"connection must leave the right door and enter the left door")
	assert_true(is_equal_approx(from_point.y, to_point.y),
		"doors on the same row must connect with a horizontal line")

## Фон — прозрачный чёрный с затемнением ровно на 25%, а сами комнаты
## остаются полностью непрозрачными, чтобы не сливаться с миром.
func _test_background_transparency() -> void:
	assert_true(is_equal_approx(MinimapScript.COLOR_BACKGROUND.a, 0.25),
		"minimap background must darken the game by exactly 25%")
	assert_true(is_zero_approx(MinimapScript.COLOR_BACKGROUND.r)
		and is_zero_approx(MinimapScript.COLOR_BACKGROUND.g)
		and is_zero_approx(MinimapScript.COLOR_BACKGROUND.b),
		"minimap background must be neutral transparent black")
	for color in [
		MinimapScript.COLOR_CURRENT,
		MinimapScript.COLOR_VISITED,
		MinimapScript.COLOR_HIDDEN,
		MinimapScript.COLOR_BOSS,
		MinimapScript.COLOR_START,
		MinimapScript.COLOR_TREASURE,
		MinimapScript.COLOR_SHOP,
	]:
		assert_true(is_equal_approx(color.a, 1.0),
			"minimap room colors must stay fully opaque")

## TAB даёт ровно 2x на обычном экране; правый верхний угол не двигается,
## и вся увеличенная карта с подписью сложности остаётся в пределах экрана.
func _test_expanded_layout() -> void:
	var standard := Vector2(1920.0, 920.0)
	assert_true(is_equal_approx(MinimapScript.scale_for_viewport(standard, true), 2.0),
		"TAB must expand the minimap exactly twice on a normal screen")
	assert_true(is_equal_approx(MinimapScript.content_height_for(1.0),
		MinimapScript.MAP_SIZE.y + MinimapScript.DIFFICULTY_GAP + MinimapScript.DIFFICULTY_HEIGHT),
		"collapsed minimap content must include the normal-size difficulty label")
	assert_true(is_equal_approx(MinimapScript.content_height_for(2.0),
		MinimapScript.MAP_SIZE.y * 2.0 + MinimapScript.DIFFICULTY_GAP + MinimapScript.DIFFICULTY_HEIGHT),
		"expanded minimap must not scale the difficulty label height")
	var normal_pos := MinimapScript.layout_position(standard, false)
	var expanded_pos := MinimapScript.layout_position(standard, true)
	assert_true(is_equal_approx(normal_pos.x, expanded_pos.x)
		and is_equal_approx(normal_pos.y, expanded_pos.y),
		"expanding must keep the minimap in the same top-right corner")

	var viewports := [
		standard,
		Vector2(1280.0, 720.0),
		Vector2(800.0, 600.0),
		Vector2(360.0, 400.0),
	]
	for viewport_size in viewports:
		for expanded in [false, true]:
			var factor := MinimapScript.scale_for_viewport(viewport_size, expanded)
			var pos := MinimapScript.layout_position(viewport_size, expanded)
			var label := "expanded" if expanded else "collapsed"
			assert_ge(factor, 1.0,
				"%s minimap scale must never shrink below normal" % label)
			assert_le(factor, MinimapScript.EXPANDED_SCALE + 0.001,
				"%s minimap scale must not exceed 2x" % label)
			var right := pos.x + MinimapScript.MAP_SIZE.x
			var left := right - MinimapScript.MAP_SIZE.x * factor
			var bottom := pos.y + MinimapScript.content_height_for(factor)
			assert_ge(left, MinimapScript.RIGHT_MARGIN - 0.01,
				"%s minimap must not cross the left screen edge" % label)
			assert_le(right, viewport_size.x - MinimapScript.RIGHT_MARGIN + 0.01,
				"%s minimap must not cross the right screen edge" % label)
			assert_ge(pos.y, MinimapScript.TOP_MARGIN - 0.01,
				"%s minimap must not cross the top screen edge" % label)
			assert_le(bottom, viewport_size.y - MinimapScript.TOP_MARGIN + 0.01,
				"%s minimap must not cross the bottom screen edge" % label)

func _test_tab_binding() -> void:
	assert_true(InputMap.has_action("toggle_minimap"),
		"toggle_minimap input action must exist")
	var has_tab := false
	for event in InputMap.action_get_events("toggle_minimap"):
		if event is InputEventKey and int(event.physical_keycode) == KEY_TAB:
			has_tab = true
	assert_true(has_tab, "toggle_minimap action must be bound to TAB")

func _room_for_class(class_index: int) -> Dictionary:
	var shape := RoomShape.from_class(class_index)
	return _room(String(shape["shape"]), int(shape["orientation"]))

func _room(shape: String, orientation: int) -> Dictionary:
	var room := {
		"shape": shape,
		"orientation": orientation,
		"shape_blocks": RoomShape.blocks_for(shape, orientation),
		"doors": {},
		"door_cells": {},
	}
	for direction in DIRECTIONS:
		var side := String(SIDE_FOR_DIRECTION[direction])
		if RoomShape.border_cells_on_side(room, side).is_empty():
			continue
		room["doors"][direction] = true
		var cell := RoomShape.door_cell(room, side)
		room["door_cells"][direction] = {
			"grid_x": int(cell.get("x", 0)) + 1,
			"grid_y": int(cell.get("y", 0)) + 1
		}
	return room

func _expected_anchor(room: Dictionary, side: String, rect: Rect2) -> Vector2:
	var extent := MinimapScript.room_extent(room)
	var domain_w := extent.x * RoomShape.BLOCK_WIDTH
	var domain_h := extent.y * RoomShape.BLOCK_HEIGHT
	var raw: Dictionary = room["door_cells"][side]
	var cell := Vector2(
		float(int(raw.get("grid_x", 1)) - 1),
		float(int(raw.get("grid_y", 1)) - 1)
	)
	var point := rect.position + Vector2(
		(cell.x + 0.5) / float(domain_w) * rect.size.x,
		(cell.y + 0.5) / float(domain_h) * rect.size.y
	)
	match side:
		"up":
			point.y = rect.position.y
		"down":
			point.y = rect.end.y
		"left":
			point.x = rect.position.x
		"right":
			point.x = rect.end.x
	return point

func _point_in_rect(point: Vector2, rect: Rect2) -> bool:
	return point.x >= rect.position.x - 0.001 and point.x <= rect.end.x + 0.001 \
		and point.y >= rect.position.y - 0.001 and point.y <= rect.end.y + 0.001

func _assert_vec_approx(actual: Vector2, expected: Vector2, epsilon: float, message: String) -> void:
	assert_true(actual.distance_to(expected) <= epsilon,
		"%s (expected %s, got %s)" % [message, str(expected), str(actual)])
