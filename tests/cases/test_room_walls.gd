extends "res://tests/framework/test_case.gd"

## Обычные комнаты: сторона без активной двери должна закрываться сплошной
## стеной. Дверной проём, полотно и триггеры допустимы только там, где есть
## реальное соединение с соседней комнатой.

const ROOM_SCENE := "res://scenes/rooms/room_normal.tscn"
const SIDES: Array = ["up", "down", "left", "right"]

func run() -> void:
	_test_closed_sides_are_continuous()
	_test_door_side_keeps_doorway()


func _test_closed_sides_are_continuous() -> void:
	var room := _make_room({"up": false, "down": false, "left": false, "right": false})
	for side in SIDES:
		var container := room.get_node_or_null("WallAndDoor_" + side)
		assert_true(container != null, "normal room must build the %s wall" % side)
		if container == null:
			continue
		assert_true(container.get_node_or_null("Door_" + side) == null,
			"side %s without a door must not contain a doorway" % side)
		var segments := _wall_segments(container)
		assert_eq(segments.size(), 1, "side %s without a door must have one continuous wall" % side)
		if segments.size() == 1:
			var expected := _expected_wall_size(side)
			assert_eq(segments[0]["size"], expected,
				"side %s wall must span the whole room side" % side)
		assert_false(bool(room.doors[side]["exists"]),
			"side %s must be marked as having no door" % side)
	room.free()


func _test_door_side_keeps_doorway() -> void:
	var room := _make_room({"up": false, "down": false, "left": false, "right": true})
	for side in ["up", "down", "left"]:
		var container := room.get_node_or_null("WallAndDoor_" + side)
		assert_true(container != null, "closed side %s must still build a wall" % side)
		if container == null:
			continue
		assert_true(container.get_node_or_null("Door_" + side) == null,
			"closed side %s must not contain a doorway next to an active door" % side)
		assert_eq(_wall_segments(container).size(), 1,
			"closed side %s must stay continuous when another side has a door" % side)

	var door_side := room.get_node_or_null("WallAndDoor_right")
	assert_true(door_side != null, "side with an active door must build its wall")
	if door_side != null:
		assert_true(door_side.get_node_or_null("Door_right") != null,
			"active right door must have a doorway node")
		assert_eq(_wall_segments(door_side).size(), 2,
			"active right door must split the wall around the doorway")
	assert_true(bool(room.doors["right"]["exists"]), "active right door must be marked as existing")
	room.free()


func _make_room(door_config: Dictionary) -> Node:
	var scene: PackedScene = load(ROOM_SCENE)
	var room = scene.instantiate()
	room.room_data = {
		"doors": door_config.duplicate(),
		"grid_width": RoomGrid.WIDTH,
		"grid_height": RoomGrid.HEIGHT,
		"shape": "normal",
	}
	room._setup_grid()
	room._setup_walls_and_doors(door_config)
	return room


## Сегменты стены — прямые дети контейнера с телом столкновения. Дверное
## полотно сюда не попадает: у него нет StaticBody2D-стены.
func _wall_segments(container: Node) -> Array:
	var result: Array = []
	for child in container.get_children():
		if String(child.name).begins_with("Door_"):
			continue
		for sub in child.get_children():
			if not (sub is StaticBody2D):
				continue
			for shape_node in sub.get_children():
				if shape_node is CollisionShape2D and shape_node.shape is RectangleShape2D:
					result.append({
						"center": (child as Node2D).position,
						"size": (shape_node.shape as RectangleShape2D).size,
					})
	return result


func _expected_wall_size(side: String) -> Vector2:
	if side == "up" or side == "down":
		return Vector2(RoomGrid.ROOM_WIDTH, 16.0)
	return Vector2(16.0, RoomGrid.ROOM_HEIGHT)
