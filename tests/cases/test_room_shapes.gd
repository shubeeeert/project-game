extends "res://tests/framework/test_case.gd"

## Формы комнат: 8 классов (normal, big, long-h/v, 4 L), повороты, сетка
## блоков, двери на занятых участках границы, целостность интерьера и
## масштабирование бюджета сущностей по площади.

const Types = preload("res://scripts/generation/core/generation_types.gd")
const RoomShape = preload("res://scripts/generation/core/room_shape.gd")
const RoomTemplate = preload("res://scripts/generation/interior/room_template.gd")
const TeacherInterior = preload("res://scripts/generation/interior/teacher_interior_generator.gd")
const Solver = preload("res://scripts/generation/interior/walkability_solver.gd")
const EntityBudget = preload("res://scripts/generation/entities/entity_budget.gd")
const Loader = preload("res://scripts/generation/engine/generation_data_loader.gd")
const RNG = preload("res://scripts/generation/core/deterministic_rng.gd")

const SIDES: Array = ["north", "south", "west", "east"]

func run() -> void:
	_test_class_mapping()
	_test_geometry()
	_test_teacher_interiors()
	_test_area_scaling()

func _test_class_mapping() -> void:
	for class_index in range(RoomShape.SHAPE_CLASS_COUNT):
		var shape := RoomShape.from_class(class_index)
		assert_eq(RoomShape.class_of(String(shape["shape"]), int(shape["orientation"])), class_index,
			"shape class %d must roundtrip through shape/orientation" % class_index)
	assert_eq(RoomShape.blocks_for(RoomShape.SHAPE_BIG, 0).size(), 4, "big room must use four blocks")
	assert_eq(RoomShape.blocks_for(RoomShape.SHAPE_LONG, 0).size(), 2, "long room must use two blocks")
	assert_eq(RoomShape.blocks_for(RoomShape.SHAPE_LONG, 1).size(), 2, "vertical long room must use two blocks")
	for orientation in range(4):
		assert_eq(RoomShape.blocks_for(RoomShape.SHAPE_L, orientation).size(), 3,
			"L room orientation %d must use three blocks" % orientation)

func _test_geometry() -> void:
	var expected_sizes := {
		0: Vector2i(13, 7),
		1: Vector2i(26, 14),
		2: Vector2i(26, 7),
		3: Vector2i(13, 14),
	}
	for class_index in range(RoomShape.SHAPE_CLASS_COUNT):
		var room := _make_room(class_index, [0.9, 0.0, 0.0, 0.0], 0)
		var width := RoomShape.width(room)
		var height := RoomShape.height(room)
		if expected_sizes.has(class_index):
			assert_eq(Vector2i(width, height), expected_sizes[class_index], "class %d dimensions" % class_index)
		else:
			assert_eq(Vector2i(width, height), Vector2i(26, 14), "L class %d must span two blocks" % class_index)
		var desc := RoomShape.descriptor(room)
		assert_gt(float(desc["playable"]), 0.0, "class %d must have playable cells" % class_index)
		var game_size := RoomShape.game_size(room)
		assert_eq(game_size, Vector2i(width + 2, height + 2), "class %d game grid must add a one-cell frame" % class_index)
		var game_floor := 0
		for y in range(game_size.y):
			for x in range(game_size.x):
				if RoomShape.game_cell_is_floor(room, {"x": x, "y": y}):
					game_floor += 1
					assert_false(RoomShape.is_wall(room, {"x": x - 1, "y": y - 1}),
						"class %d: game floor cell %d:%d must map inside the shape" % [class_index, x, y])
		assert_eq(game_floor, int(desc["playable"]), "class %d game grid must expose exactly the playable cells" % class_index)
		# Двери ставятся только на занятых участках стороны.
		for side in SIDES:
			var candidates := RoomShape.border_cells_on_side(room, side)
			if candidates.is_empty():
				continue
			var door := RoomShape.door_cell(room, side)
			assert_true(RoomShape.is_inside(room, door), "class %d side %s door must be inside the shape" % [class_index, side])
			var inside := false
			for candidate in candidates:
				if int(candidate.get("x", -1)) == int(door.get("x", -2)) and int(candidate.get("y", -1)) == int(door.get("y", -2)):
					inside = true
					break
			assert_true(inside, "class %d side %s door must lie on the occupied border" % [class_index, side])
			assert_not_empty(RoomShape.door_inner_cells(room, side), "class %d side %s must expose inner doorway cells" % [class_index, side])

func _test_teacher_interiors() -> void:
	var template := _make_template()
	var teacher: RefCounted = TeacherInterior.new()
	var obstacle_counts: Array = []
	for class_index in range(RoomShape.SHAPE_CLASS_COUNT):
		var room := _make_room(class_index, [0.9, 0.0, 0.0, 0.0], 0)
		_attach_doors(room)
		var rng := RNG.new(1000 + class_index, "shape_test")
		teacher.generate({"room": room, "template": template, "rng": rng})
		var tiles: Array = room.get("interior", {}).get("tiles", [])
		var width := RoomShape.width(room)
		var height := RoomShape.height(room)
		assert_eq(tiles.size(), height, "class %d interior height" % class_index)
		if tiles.is_empty():
			continue
		var door_keys: Dictionary = {}
		for door in room.get("doors", []):
			var door_cell := RoomShape.door_cell_from_data(door, room)
			door_keys["%d:%d" % [int(door_cell.x), int(door_cell.y)]] = true
		for y in range(height):
			assert_eq((tiles[y] as Array).size(), width, "class %d row %d width" % [class_index, y])
			for x in range(width):
				if door_keys.has("%d:%d" % [x, y]):
					continue
				if RoomShape.is_wall(room, Types.cell(x, y)):
					assert_eq(int(tiles[y][x]), Types.TILE_WALL,
						"class %d: shape border/empty cell %d:%d must be a wall" % [class_index, x, y])
		var starts: Array = []
		for door in room.get("doors", []):
			var side := String(door.get("side", ""))
			var door_cell := RoomShape.door_cell_from_data(door, room)
			assert_eq(int(tiles[int(door_cell.y)][int(door_cell.x)]), Types.TILE_DOOR,
				"class %d side %s must keep an open door tile" % [class_index, side])
			var inner := RoomShape.door_inner_cells(room, side)
			assert_not_empty(inner, "class %d side %s must have doorway cells" % [class_index, side])
			for cell in inner:
				var tile := int(tiles[int(cell.y)][int(cell.x)])
				assert_false(tile in [Types.TILE_WALL, Types.TILE_OBSTACLE],
					"class %d side %s doorway cell must stay passable" % [class_index, side])
			if not inner.is_empty():
				starts.append(inner[0])
		if not starts.is_empty():
			var mask := Solver.reachable_mask(tiles, [starts[0]])
			for start in starts:
				var index: int = int(start.y) * width + int(start.x)
				assert_eq(int(mask[index]), 1, "class %d: every doorway must be reachable from the first one" % class_index)
		var obstacles := 0
		for y in range(height):
			for x in range(width):
				var tile := int(tiles[y][x])
				if tile in [Types.TILE_OBSTACLE, Types.TILE_PIT, Types.TILE_SPIKE]:
					obstacles += 1
				# Пустой класс плотности не должен оставлять стен внутри фигуры:
				# так проверяются открытые швы, включая стык четырёх блоков.
				if class_index == 0 and not RoomShape.is_wall(room, Types.cell(x, y)) \
						and not door_keys.has("%d:%d" % [x, y]):
					assert_eq(tile, Types.TILE_FLOOR,
						"class %d: playable cell %d:%d must be floor in an empty layout" % [class_index, x, y])
		if class_index == 0:
			assert_eq(obstacles, 0, "empty density class must produce zero obstacles")
		obstacle_counts.append(obstacles)

	# Плотный блок: модель/учитель должны уметь заполнить комнату, а не только
	# выдать пустую раскладку.
	var dense := _make_room(1, [0.0, 1.0, 1.0, 1.0], 4)
	_attach_doors(dense)
	teacher.generate({"room": dense, "template": template, "rng": RNG.new(77, "shape_dense")})
	var dense_tiles: Array = dense.get("interior", {}).get("tiles", [])
	var dense_obstacles := 0
	for y in range(dense_tiles.size()):
		for x in range((dense_tiles[y] as Array).size()):
			if int(dense_tiles[y][x]) in [Types.TILE_OBSTACLE, Types.TILE_PIT, Types.TILE_SPIKE]:
				dense_obstacles += 1
	assert_gt(float(dense_obstacles), 0.0, "dense block layout must contain obstacles")
	# Плотные кластеры не должны отрезать от входа участки пола.
	var dense_starts: Array = []
	for door in dense.get("doors", []):
		var inner := RoomShape.door_inner_cells(dense, String(door.get("side", "")))
		if not inner.is_empty():
			dense_starts.append(inner[0])
	assert_not_empty(dense_starts, "dense room must expose an entrance")
	if not dense_starts.is_empty():
		var dense_mask := Solver.reachable_mask(dense_tiles, [dense_starts[0]])
		for y in range(dense_tiles.size()):
			for x in range((dense_tiles[y] as Array).size()):
				var tile := int(dense_tiles[y][x])
				if tile == Types.TILE_WALL or tile == Types.TILE_OBSTACLE:
					continue
				assert_eq(int(dense_mask[y * (dense_tiles[y] as Array).size() + x]), 1,
					"dense layout: passable cell %d:%d must stay reachable" % [x, y])

func _test_area_scaling() -> void:
	var config: Dictionary = Loader.load_config()
	var tuning := {"difficulty": 1.0}
	var normal := _make_room(0, [0.5, 0.5, 0.5, 0.5], 2)
	var big := _make_room(1, [0.5, 0.5, 0.5, 0.5], 2)
	var long_h := _make_room(2, [0.5, 0.5, 0.5, 0.5], 2)
	assert_gt(RoomShape.area_ratio(big), RoomShape.area_ratio(normal), "big room must be larger than normal")
	assert_gt(RoomShape.area_ratio(long_h), RoomShape.area_ratio(normal), "long room must be larger than normal")
	var normal_budget := EntityBudget.for_room(normal, config, tuning, 2)
	var big_budget := EntityBudget.for_room(big, config, tuning, 2)
	assert_gt(big_budget.total, normal_budget.total * 2.0,
		"big room must receive proportionally more entity budget")
	# Бюджет спецкомнат масштабируется тем же коэффициентом и остаётся ограниченным.
	var treasure := _make_room(1, [0.5, 0.5, 0.5, 0.5], 2)
	treasure["type"] = "TREASURE"
	var treasure_budget := EntityBudget.for_room(treasure, config, tuning, 2)
	assert_le(treasure_budget.total, 18.0 * RoomShape.area_ratio(treasure) + 0.001,
		"special room budget cap must scale with area")

func _make_room(class_index: int, latent: Array, density_class: int) -> Dictionary:
	var shape := RoomShape.from_class(class_index)
	var room := {
		"id": "shape_test_%d" % class_index,
		"type": "NORMAL",
		"shape": String(shape["shape"]),
		"orientation": int(shape["orientation"]),
		"shape_blocks": RoomShape.blocks_for(String(shape["shape"]), int(shape["orientation"])),
		"layout_latent": latent.duplicate(),
		"layout_density_class": density_class,
		"doors": []
	}
	return room

func _attach_doors(room: Dictionary) -> void:
	var doors: Array = []
	for side in SIDES:
		if RoomShape.border_cells_on_side(room, side).is_empty():
			continue
		doors.append({
			"side": side,
			"state": "OPEN",
			"cell": RoomShape.door_cell(room, side)
		})
	room["doors"] = doors

func _make_template() -> RefCounted:
	var grid: Array = []
	for y in range(Types.HEIGHT):
		var row: Array = []
		for x in range(Types.WIDTH):
			var border := x == 0 or y == 0 or x == Types.WIDTH - 1 or y == Types.HEIGHT - 1
			row.append(Types.TILE_WALL if border else Types.TILE_FLOOR)
		grid.append(row)
	return RoomTemplate.from_dict({
		"id": "shape_test_template",
		"room_type": "NORMAL",
		"width": Types.WIDTH,
		"height": Types.HEIGHT,
		"tiles": grid,
		"tags": ["shape_test"]
	})
