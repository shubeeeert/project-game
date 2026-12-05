extends "res://tests/framework/test_case.gd"

## Интерьеры комнат: размеры по форме (13x7 на блок), стены по границе формы,
## двери и проёмы, достижимость наград, свободная арена босса, зоны и точки
## спавна. Big/long/L-комнаты проверяются той же логикой на своей сетке.

const Fixtures = preload("res://tests/framework/fixtures.gd")
const Types = preload("res://scripts/generation/core/generation_types.gd")
const RoomShape = preload("res://scripts/generation/core/room_shape.gd")
const Solver = preload("res://scripts/generation/interior/walkability_solver.gd")

const SEEDS: Array = [0, 1, 2, 3, 7, 42, 99]
const FLOORS: Array = [1, 2, 3]

func run() -> void:
	var samples := Fixtures.sample_floors(SEEDS, FLOORS)
	for sample in samples:
		var floor_data: Dictionary = sample["floor"]
		var label := "seed=%d floor=%d" % [int(sample["seed"]), int(sample["floor_index"])]
		for room_id in floor_data.get("rooms", {}):
			_validate_room(floor_data["rooms"][room_id], label)

func _validate_room(room: Dictionary, label: String) -> void:
	var room_id := String(room.get("id", ""))
	var room_type := String(room.get("type", "NORMAL"))
	assert_true(Types.ROOM_TYPES.has(room_type), "%s/%s: unsupported room type %s" % [label, room_id, room_type])
	var tiles: Array = room.get("interior", {}).get("tiles", [])
	var expected_width := RoomShape.width(room)
	var expected_height := RoomShape.height(room)
	assert_eq(tiles.size(), expected_height, "%s/%s: interior must have %d rows" % [label, room_id, expected_height])
	if tiles.is_empty():
		return
	for y in range(tiles.size()):
		assert_eq((tiles[y] as Array).size(), expected_width, "%s/%s: row %d width" % [label, room_id, y])

	_validate_border(room, tiles, label, room_id)
	_validate_doors(room, tiles, label, room_id)
	_validate_reachability(room, tiles, label, room_id)
	_validate_zones(room, label, room_id)
	_validate_rewards(room, tiles, label, room_id)
	_validate_boss_arena(room, tiles, label, room_id)

func _validate_border(room: Dictionary, tiles: Array, label: String, room_id: String) -> void:
	var door_indices: Dictionary = {}
	for door in room.get("doors", []):
		var door_cell := RoomShape.door_cell_from_data(door, room)
		door_indices[int(door_cell.get("y", 0)) * RoomShape.width(room) + int(door_cell.get("x", 0))] = true
	var width: int = (tiles[0] as Array).size()
	var height := tiles.size()
	var shape := String(RoomShape.descriptor(room)["shape"])
	for y in range(height):
		for x in range(width):
			# Вне формы (пустые блоки big/L) всегда стена.
			if RoomShape.is_wall(room, Types.cell(x, y)):
				if door_indices.has(y * width + x):
					continue
				assert_eq(int(tiles[y][x]), Types.TILE_WALL, "%s/%s: empty shape cell %d:%d must be a wall" % [label, room_id, x, y])
				continue
			# У обычной комнаты шаблон сохраняет стену по периметру блока.
			if shape != RoomShape.SHAPE_NORMAL:
				continue
			if not Types.is_border(Types.cell(x, y)):
				continue
			if door_indices.has(y * width + x):
				continue
			assert_eq(int(tiles[y][x]), Types.TILE_WALL, "%s/%s: border cell %d:%d must be a wall" % [label, room_id, x, y])

func _validate_doors(room: Dictionary, tiles: Array, label: String, room_id: String) -> void:
	for door in room.get("doors", []):
		var side := String(door.get("side", ""))
		var door_cell := RoomShape.door_cell_from_data(door, room)
		var tile := int(tiles[int(door_cell.get("y", 0))][int(door_cell.get("x", 0))])
		var locked := String(door.get("state", "OPEN")) == "LOCKED"
		if locked:
			assert_eq(tile, Types.TILE_LOCKED_DOOR, "%s/%s: locked door on %s must use LOCKED_DOOR tile" % [label, room_id, side])
		else:
			assert_eq(tile, Types.TILE_DOOR, "%s/%s: open door on %s must use DOOR tile" % [label, room_id, side])
		for inner in RoomShape.door_inner_cells(room, side):
			var inner_tile := int(tiles[int(inner.get("y", 0))][int(inner.get("x", 0))])
			assert_false(inner_tile in [Types.TILE_WALL, Types.TILE_OBSTACLE], "%s/%s: doorway on %s must be passable" % [label, room_id, side])

## Любая проходимая клетка должна быть достижима от входа. Это ловит
## кластеры препятствий, которые связывают двери между собой, но отрезают
## угол комнаты или карман с наградой.
func _validate_reachability(room: Dictionary, tiles: Array, label: String, room_id: String) -> void:
	var starts: Array = []
	for door in room.get("doors", []):
		var inner: Array = RoomShape.door_inner_cells(room, String(door.get("side", "")))
		if not inner.is_empty():
			starts.append(inner[0])
	if starts.is_empty():
		return
	var mask := Solver.reachable_mask(tiles, [starts[0]])
	var width: int = (tiles[0] as Array).size()
	for y in range(tiles.size()):
		for x in range(tiles[y].size()):
			var tile := int(tiles[y][x])
			if tile == Types.TILE_WALL or tile == Types.TILE_OBSTACLE:
				continue
			assert_eq(int(mask[y * width + x]), 1,
				"%s/%s: passable cell %d:%d must be reachable from the entrance" % [label, room_id, x, y])

func _validate_zones(room: Dictionary, label: String, room_id: String) -> void:
	var room_type := String(room.get("type", "NORMAL"))
	var zones: Dictionary = room.get("zones", {})
	for key in ["entrance", "combat", "reward", "hazard"]:
		assert_has_key(zones, key, "%s/%s: zone %s must exist" % [label, room_id, key])
	if not (room.get("doors", []) as Array).is_empty():
		assert_not_empty(zones.get("entrance", []), "%s/%s: room with doors must have an entrance zone" % [label, room_id])
	var spawn_types := ["NORMAL", "BOSS", "SHOP"]
	if room_type in spawn_types:
		assert_not_empty(room.get("spawn_points", []), "%s/%s: room type %s must expose spawn points" % [label, room_id, room_type])

func _validate_rewards(room: Dictionary, tiles: Array, label: String, room_id: String) -> void:
	var starts: Array = []
	for door in room.get("doors", []):
		var inner: Array = RoomShape.door_inner_cells(room, String(door.get("side", "")))
		if not inner.is_empty():
			starts.append(inner[0])
	if starts.is_empty():
		return
	var mask := Solver.reachable_mask(tiles, starts)
	var width: int = (tiles[0] as Array).size()
	for y in range(tiles.size()):
		for x in range(tiles[y].size()):
			if int(tiles[y][x]) != Types.TILE_ITEM_PEDESTAL:
				continue
			assert_eq(int(mask[y * width + x]), 1, "%s/%s: pedestal %d:%d must be reachable" % [label, room_id, x, y])

func _validate_boss_arena(room: Dictionary, tiles: Array, label: String, room_id: String) -> void:
	if String(room.get("type", "")) != "BOSS":
		return
	for y in range(1, mini(6, tiles.size())):
		for x in range(4, mini(9, tiles[y].size())):
			assert_false(int(tiles[y][x]) in [Types.TILE_OBSTACLE, Types.TILE_SPIKE, Types.TILE_PIT], "%s/%s: boss arena cell %d:%d must be clear" % [label, room_id, x, y])
