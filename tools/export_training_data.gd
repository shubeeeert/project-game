extends SceneTree

## Экспорт обучающей выборки для ИИ-моделей генерации.
##
## Запуск:
##   godot --headless --path E:\ill-try --script res://tools/export_training_data.gd
##
## Пишет res://data/generation/training_floors.json. Используется только
## офлайн, во время игры и тесты данные не читаются.

const Loader = preload("res://scripts/generation/engine/generation_data_loader.gd")
const FloorGenerator = preload("res://scripts/generation/floor_generator.gd")
const GenerationConfig = preload("res://scripts/generation/core/generation_config.gd")
const Types = preload("res://scripts/generation/core/generation_types.gd")
const RoomShape = preload("res://scripts/generation/core/room_shape.gd")

const OUT_PATH := "res://data/generation/training_floors.json"
const SEEDS_PER_FLOOR: int = 80
const FLOORS: Array = [1, 2, 3, 4]
const ALLOWED_TYPES: Array = Types.ROOM_TYPES
const ENEMY_KINDS: Array = [
	"enemy", "elite", "fast", "miniboss", "boss", "normal",
	"shooting", "jumping", "chaotic", "bomber", "healer", "charger", "summoner", "spinner",
	"capacitor_enemy", "resistor_enemy", "diode_enemy", "transistor_enemy", "overclock_enemy",
	"cursor_enemy", "popup_enemy", "folder_enemy", "antivirus_enemy", "trojan_enemy"
]

func _initialize() -> void:
	var config: Dictionary = Loader.load_config()
	var balance: Dictionary = Loader.load_balance()
	# Метки формы и раскладки снимаем с детерминированного учителя, а не с
	# текущих ИИ-моделей: иначе обучение замкнётся само на себя.
	var train_config: Dictionary = config.duplicate(true)
	var algorithms: Dictionary = (train_config.get("algorithms", {}) as Dictionary).duplicate(true)
	algorithms["shape"] = "teacher_shape"
	algorithms["interior"] = "teacher_interior"
	algorithms["entities"] = "budget_placed"
	train_config["algorithms"] = algorithms
	var generator_ref = FloorGenerator.new(train_config, balance)
	var records: Array = []
	var rng_state: int = 991
	for floor_index in FLOORS:
		var tuning: Dictionary = GenerationConfig.get_floor_tuning(config, floor_index)
		var min_rooms: int = int(tuning.get("min_rooms", 15))
		var max_rooms: int = int(tuning.get("max_rooms", 60))
		var difficulty: float = float(tuning.get("difficulty", 1.0))
		var spine_limit: int = maxi(2, mini(int(tuning.get("spine_length", 8)), max_rooms - 1))
		for i in range(SEEDS_PER_FLOOR):
			if i % 10 == 0:
				print("export floor=%d seed=%d/%d records=%d" % [floor_index, i, SEEDS_PER_FLOOR, records.size()])
			# Латентный вектор z: модель структуры учится отображать z + условия
			# этажа в параметры графа (как декодер VAE/GAN).
			var z: Array = []
			for k in range(4):
				rng_state = _next(rng_state)
				z.append(float(rng_state & 0xFFFFFF) / float(0xFFFFFF))
			var target: int = clampi(
				min_rooms + int(z[0] * float(max_rooms - min_rooms + 1)),
				min_rooms,
				max_rooms
			)
			var spine_cap: int = maxi(2, mini(spine_limit, target - 1))
			var spine: int = clampi(
				2 + int(roundf(z[1] * float(spine_cap - 2))),
				2,
				spine_cap
			)
			var loops: bool = z[2] > 0.5
			var seed_value: int = 1000 + floor_index * 1000 + i
			var request: Dictionary = {
				"seed": seed_value,
				"floor_index": floor_index,
				"biome_id": FloorGenerator.biome_for_floor(floor_index),
				"min_rooms": min_rooms,
				"max_rooms": max_rooms,
				"flags": {
					"target_rooms": target,
					"spine_length": spine,
					"allow_loops": loops
				}
			}
			var floor_data: Dictionary = generator_ref.generate(request)
			if bool(floor_data.get("metadata", {}).get("fallback", false)):
				continue
			if not floor_data.get("rooms", {}).has(floor_data.get("start_room_id", "")):
				continue
			var record := _record(
				floor_data, floor_index, target, spine, loops, z,
				min_rooms, max_rooms, spine_cap, difficulty
			)
			if record.is_empty():
				quit(1)
				return
			records.append(record)
	var payload: Dictionary = {
		"version": 3,
		"width": Types.WIDTH,
		"height": Types.HEIGHT,
		"block_width": RoomShape.BLOCK_WIDTH,
		"block_height": RoomShape.BLOCK_HEIGHT,
		"count": records.size(),
		"room_types": Types.ROOM_TYPES,
		"room_type_counts": _room_type_counts(records),
		"floors": records
	}
	Loader.save_text(OUT_PATH, JSON.stringify(payload))
	print("exported floors=%d path=%s" % [records.size(), OUT_PATH])
	quit(0)

func _record(
	floor_data: Dictionary,
	floor_index: int,
	target: int,
	spine: int,
	loops: bool,
	z: Array,
	min_rooms: int,
	max_rooms: int,
	spine_cap: int,
	difficulty: float
) -> Dictionary:
	var rooms: Array = []
	var has_loop: bool = false
	for edge in floor_data.get("edges", []):
		if String(edge.get("kind", "")) == "loop":
			has_loop = true
	var ids: Array = floor_data.get("room_order", [])
	ids.sort()
	for room_id in ids:
		var room: Dictionary = floor_data["rooms"][room_id]
		var room_type := String(room.get("type", "NORMAL"))
		if not ALLOWED_TYPES.has(room_type):
			push_error("export_training_data: unsupported room type %s in %s" % [room_type, room_id])
			quit(1)
			return {}
		var sides: Array = []
		for door in room.get("doors", []):
			sides.append(String(door.get("side", "")))
		var enemy_cells: Array = []
		for entity in room.get("entities", []):
			if String(entity.get("kind", "")) in ENEMY_KINDS:
				var c: Dictionary = Types.cell_from(entity.get("cell", {}))
				enemy_cells.append([int(c.x), int(c.y)])
		var shape_desc := RoomShape.descriptor(room)
		var entrance_cells: Array = []
		for side in sides:
			for inner in RoomShape.door_inner_cells(room, side):
				var ic := Types.cell_from(inner)
				entrance_cells.append([int(ic.x), int(ic.y)])
		var block_obstacles: Array = []
		var tiles: Array = room.get("interior", {}).get("tiles", [])
		for block in shape_desc["blocks"]:
			block_obstacles.append(_block_obstacle_count(tiles, int(block.x), int(block.y)))
		rooms.append({
			"type": room_type,
			"sides": sides,
			"width": int(shape_desc["width"]),
			"height": int(shape_desc["height"]),
			"shape": String(shape_desc["shape"]),
			"orientation": int(shape_desc["orientation"]),
			"shape_class": int(room.get("shape_class", 0)),
			"shape_features": room.get("shape_features", []),
			"shape_blocks": _block_list(shape_desc["blocks"]),
			"layout_latent": room.get("layout_latent", []),
			"layout_density_class": int(room.get("layout_density_class", 2)),
			"layout_blocks": _layout_labels(room.get("layout_blocks", [])),
			"block_obstacles": block_obstacles,
			"entrance_cells": entrance_cells,
			"tiles": tiles,
			"enemies": enemy_cells
		})
	return {
		"z": z,
		"floor_index": floor_index,
		"difficulty": difficulty,
		"min_rooms": min_rooms,
		"max_rooms": max_rooms,
		"spine_cap": spine_cap,
		"target_rooms": target,
		"spine_length": spine,
		"allow_loops": loops,
		"room_count": int(floor_data.get("metadata", {}).get("room_count", rooms.size())),
		"has_loop": has_loop,
		"rooms": rooms
	}

func _block_obstacle_count(tiles: Array, bx: int, by: int) -> int:
	var x0 := bx * RoomShape.BLOCK_WIDTH + 1
	var x1 := bx * RoomShape.BLOCK_WIDTH + RoomShape.BLOCK_WIDTH - 2
	var y0 := by * RoomShape.BLOCK_HEIGHT + 1
	var y1 := by * RoomShape.BLOCK_HEIGHT + RoomShape.BLOCK_HEIGHT - 2
	var count := 0
	for y in range(y0, y1 + 1):
		if y < 0 or y >= tiles.size():
			continue
		var row: Array = tiles[y]
		for x in range(x0, x1 + 1):
			if x < 0 or x >= row.size():
				continue
			if int(row[x]) in [Types.TILE_OBSTACLE, Types.TILE_PIT, Types.TILE_SPIKE]:
				count += 1
	return count

func _block_list(blocks: Array) -> Array:
	var result: Array = []
	for block in blocks:
		result.append([int(block.x), int(block.y)])
	return result

func _layout_labels(blocks: Array) -> Array:
	var result: Array = []
	for block in blocks:
		if not (block is Dictionary):
			continue
		result.append({
			"bx": int(block.get("bx", 0)),
			"by": int(block.get("by", 0)),
			"class": int(block.get("class", 0)),
			"target": int(block.get("target", 0))
		})
	return result

func _room_type_counts(records: Array) -> Dictionary:
	var counts: Dictionary = {}
	for room_type in ALLOWED_TYPES:
		counts[String(room_type)] = 0
	for record in records:
		for room in record.get("rooms", []):
			var room_type := String(room.get("type", ""))
			counts[room_type] = int(counts.get(room_type, 0)) + 1
	return counts

func _next(state: int) -> int:
	var x: int = state
	x ^= (x << 13) & 0x7FFFFFFFFFFFFFFF
	x ^= x >> 7
	x ^= (x << 17) & 0x7FFFFFFFFFFFFFFF
	return x & 0x7FFFFFFFFFFFFFFF
