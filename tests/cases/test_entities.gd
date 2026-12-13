extends "res://tests/framework/test_case.gd"

## Сущности: границы комнаты, проходимость клеток, безопасная зона входа,
## уникальность id, бюджет сложности, босс и обязательные награды.

const Fixtures = preload("res://tests/framework/fixtures.gd")
const Types = preload("res://scripts/generation/core/generation_types.gd")
const RoomShape = preload("res://scripts/generation/core/room_shape.gd")
const EntityPlacer = preload("res://scripts/generation/entities/entity_placer.gd")
const EntityBudget = preload("res://scripts/generation/entities/entity_budget.gd")

const SEEDS: Array = [0, 1, 2, 3, 7, 42, 99]
const FLOORS: Array = [1, 2, 3]

func run() -> void:
	_test_enemy_difficulty_scaling()
	var samples := Fixtures.sample_floors(SEEDS, FLOORS)
	for sample in samples:
		var floor_data: Dictionary = sample["floor"]
		var label := "seed=%d floor=%d" % [int(sample["seed"]), int(sample["floor_index"])]
		# id уникальны в пределах одного этажа; разные seed могут совпасть
		# по id, потому что id строится из seed-независимых параметров комнаты.
		var seen_ids: Dictionary = {}
		for room_id in floor_data.get("rooms", {}):
			_validate_room(floor_data["rooms"][room_id], label, seen_ids)

## Потолки врагов: обычная комната на старте — 6, big/L/long — 10; к
## сложности 10 потолок 20 у любой формы. Рост сложности повышает и минимум,
## и вероятность крупного отряда, но не превышает потолок.
func _test_enemy_difficulty_scaling() -> void:
	var normal := _shape_room(RoomShape.SHAPE_NORMAL)
	var large_rooms: Array = [
		_shape_room(RoomShape.SHAPE_BIG),
		_shape_room(RoomShape.SHAPE_LONG, 0),
		_shape_room(RoomShape.SHAPE_LONG, 1),
		_shape_room(RoomShape.SHAPE_L, 0),
	]
	assert_eq(EntityPlacer.enemy_cap(normal, 0.0), 6,
		"starting normal room must cap enemies at 6")
	assert_eq(EntityPlacer.enemy_cap(normal, 10.0), 20,
		"normal room must reach the hard cap 20 at difficulty 10")
	for room in large_rooms:
		assert_eq(EntityPlacer.enemy_cap(room, 0.0), 10,
			"starting big/L/long room must cap enemies at 10")
		assert_eq(EntityPlacer.enemy_cap(room, 10.0), 20,
			"big/L/long room must use the same hard cap 20 at difficulty 10")

	var previous := 0
	for difficulty in [0.0, 1.0, 3.0, 5.0, 10.0]:
		var cap := EntityPlacer.enemy_cap(normal, difficulty)
		assert_ge(float(cap), float(previous), "normal enemy cap must not shrink with difficulty")
		previous = cap
		for roll in [0.0, 0.1, 0.5, 0.9, 1.0]:
			var target := EntityPlacer.enemy_target(normal, difficulty, roll)
			assert_ge(float(target), 1.0, "normal enemy target must be positive")
			assert_le(float(target), float(cap), "normal enemy target must fit the difficulty cap")
	for room in large_rooms:
		previous = 0
		for difficulty in [0.0, 1.0, 3.0, 5.0, 10.0]:
			var cap := EntityPlacer.enemy_cap(room, difficulty)
			assert_ge(float(cap), float(previous), "shaped enemy cap must not shrink with difficulty")
			previous = cap
			for roll in [0.0, 0.1, 0.5, 0.9, 1.0]:
				var target := EntityPlacer.enemy_target(room, difficulty, roll)
				assert_ge(float(target), 1.0, "shaped enemy target must be positive")
				assert_le(float(target), float(cap), "shaped enemy target must fit the difficulty cap")

	for roll in [0.0, 0.25, 0.5, 0.75, 1.0]:
		assert_eq(EntityPlacer.enemy_target(normal, 0.0, roll), 6,
			"starting normal room must always place 6 enemies")
	assert_eq(EntityPlacer.enemy_target(large_rooms[0], 0.0, 1.0), 10,
		"starting big room may reach but not exceed 10 enemies")
	assert_lt(float(EntityPlacer.enemy_target(large_rooms[0], 0.0, 0.0)), 10.0,
		"starting big room must not always take the maximum")
	assert_eq(EntityPlacer.enemy_target(normal, 10.0, 0.0), 8,
		"difficulty 10 normal room must have a high minimum")
	assert_eq(EntityPlacer.enemy_target(normal, 10.0, 1.0), 20,
		"difficulty 10 must allow the full 20-enemy room")

	# Средний размер отряда и шанс крупного отряда растут со сложностью.
	var soft_total := 0
	var hard_total := 0
	for index in range(101):
		var roll := float(index) / 100.0
		soft_total += EntityPlacer.enemy_target(large_rooms[0], 0.0, roll)
		hard_total += EntityPlacer.enemy_target(large_rooms[0], 10.0, roll)
	assert_gt(float(hard_total), float(soft_total) * 1.5,
		"difficulty 10 must raise the average shaped-room enemy count")
	assert_gt(float(EntityPlacer.enemy_target(large_rooms[0], 10.0, 0.75)),
		float(EntityPlacer.enemy_target(large_rooms[0], 0.0, 0.75)),
		"a high roll must give more enemies at difficulty 10 than at the start")

	assert_true(is_equal_approx(
		EntityBudget.enemy_budget_multiplier({"enemy_count_difficulty": 0.0}), 1.0),
		"starting difficulty must not inflate the enemy budget")
	assert_true(is_equal_approx(
		EntityBudget.enemy_budget_multiplier({"enemy_count_difficulty": 10.0}), 2.5),
		"difficulty 10 must raise the enemy budget enough for 20 enemies")

	_test_generated_enemy_counts()

## Реальная генерация: на старте обычные комнаты не больше 6, увеличенные —
## не больше 10; при сложности 10 потолок 20, а средний отряд заметно больше.
func _test_generated_enemy_counts() -> void:
	var generator := Fixtures.generator()
	var soft_total := 0
	var hard_total := 0
	var soft_max := 0
	var hard_max := 0
	var rooms := 0
	for seed_value in SEEDS:
		var variants := [
			{"difficulty": 0.0, "hard": false, "floor": _generate_with_difficulty(generator, int(seed_value), 3, 0.0)},
			{"difficulty": 10.0, "hard": true, "floor": _generate_with_difficulty(generator, int(seed_value), 3, 10.0)},
		]
		for variant in variants:
			var floor_data: Dictionary = variant["floor"]
			for room_id in floor_data.get("rooms", {}):
				var room: Dictionary = floor_data["rooms"][room_id]
				if String(room.get("type", "NORMAL")) != "NORMAL":
					continue
				var count: int = (room.get("entities", []) as Array).size()
				var difficulty := float(variant["difficulty"])
				var cap := EntityPlacer.enemy_cap(room, difficulty)
				assert_le(float(count), float(cap),
					"seed=%d room=%s: %d enemies must fit cap %d" % [
						int(seed_value), String(room_id), count, cap
					])
				if RoomShape.block_count(room) <= 1:
					assert_le(float(count), 6.0 if not bool(variant["hard"]) else 20.0,
						"seed=%d room=%s: normal room start count" % [int(seed_value), String(room_id)])
				else:
					assert_le(float(count), 10.0 if not bool(variant["hard"]) else 20.0,
						"seed=%d room=%s: shaped room start count" % [int(seed_value), String(room_id)])
				rooms += 1
				if bool(variant["hard"]):
					hard_total += count
					hard_max = maxi(hard_max, count)
				else:
					soft_total += count
					soft_max = maxi(soft_max, count)
	assert_gt(float(rooms), 0.0, "difficulty sampling must cover normal rooms")
	assert_gt(float(hard_total), float(soft_total) * 1.25,
		"difficulty 10 must place more enemies across a generated floor")
	assert_gt(float(hard_max), float(soft_max),
		"difficulty 10 must reach larger squads than the starting difficulty")

func _generate_with_difficulty(generator_ref: RefCounted, seed_value: int, floor_index: int, difficulty: float) -> Dictionary:
	return generator_ref.generate({
		"seed": seed_value,
		"floor_index": floor_index,
		"biome_id": "basement",
		"enemy_count_difficulty": difficulty
	})

func _shape_room(shape: String, orientation: int = 0) -> Dictionary:
	return {
		"type": "NORMAL",
		"shape": shape,
		"orientation": orientation,
		"shape_blocks": RoomShape.blocks_for(shape, orientation)
	}

func _validate_room(room: Dictionary, label: String, seen_ids: Dictionary) -> void:
	var room_id := String(room.get("id", ""))
	var tiles: Array = room.get("interior", {}).get("tiles", [])
	var room_type := String(room.get("type", "NORMAL"))
	assert_true(Types.ROOM_TYPES.has(room_type), "%s/%s: unsupported room type %s" % [label, room_id, room_type])
	var width := RoomShape.width(room)
	var entrance_indices: Dictionary = {}
	for cell_value in room.get("zones", {}).get("entrance", []):
		var c := Types.cell_from(cell_value)
		entrance_indices[int(c.y) * width + int(c.x)] = true

	var collections := [
		{"name": "entity", "items": room.get("entities", [])},
		{"name": "item", "items": room.get("items", [])},
		{"name": "trap", "items": room.get("traps", [])}
	]
	var boss_count := 0
	for collection in collections:
		for entry in collection["items"]:
			var kind_name := String(collection["name"])
			_validate_entry(entry, kind_name, room, tiles, entrance_indices, label, room_id, seen_ids)
			if kind_name == "entity" and String(entry.get("kind", "")) == "boss":
				boss_count += 1

	if room_type == "BOSS":
		assert_eq(boss_count, 1, "%s/%s: boss room must contain exactly one boss" % [label, room_id])
	if room_type == "START":
		assert_eq((room.get("entities", []) as Array).size(), 0, "%s/%s: start room must be empty" % [label, room_id])
	if room_type == "TREASURE":
		var loot: Array = room.get("items", [])
		assert_ge(float(loot.size()), 2.0, "%s/%s: treasure room must contain 2-3 items" % [label, room_id])
		assert_le(float(loot.size()), 3.0, "%s/%s: treasure room must contain 2-3 items" % [label, room_id])
		for entry in loot:
			assert_eq(String(entry.get("kind", "")), "pickup", "%s/%s: treasure loot must be a direct pickup" % [label, room_id])
			assert_not_empty(String(entry.get("reward_item_id", "")), "%s/%s: treasure loot must reference an item" % [label, room_id])
	if room_type == "SHOP":
		var priced := 0
		for item in room.get("items", []):
			if int(item.get("price", 0)) > 0:
				priced += 1
		assert_ge(float(priced), 1.0, "%s/%s: shop must contain at least one priced good" % [label, room_id])

	var budget := float(room.get("difficulty_budget", 0))
	var spent := float(room.get("difficulty_spent", 0))
	assert_le(spent, budget * 1.05 + 0.0001, "%s/%s: spent budget %.2f must fit %.2f" % [label, room_id, spent, budget])

func _validate_entry(entry: Dictionary, kind_name: String, room: Dictionary, tiles: Array, entrance_indices: Dictionary, label: String, room_id: String, seen_ids: Dictionary) -> void:
	var entry_id := String(entry.get("id", ""))
	assert_ne(entry_id, "", "%s/%s: %s must have an id" % [label, room_id, kind_name])
	if entry_id != "":
		assert_false(seen_ids.has(entry_id), "%s/%s: duplicate id %s" % [label, room_id, entry_id])
		seen_ids[entry_id] = true
	var cell_value: Variant = entry.get("cell", null)
	assert_true(cell_value is Dictionary, "%s/%s: %s %s must have a cell" % [label, room_id, kind_name, entry_id])
	if not (cell_value is Dictionary):
		return
	var x := int((cell_value as Dictionary).get("x", -1))
	var y := int((cell_value as Dictionary).get("y", -1))
	var kind := String(entry.get("kind", ""))
	var fw := int(entry.get("footprint_w", 2 if kind == "boss" else 1))
	var fh := int(entry.get("footprint_h", 2 if kind == "boss" else 1))
	fw = maxi(fw, 1)
	fh = maxi(fh, 1)
	var width := RoomShape.width(room)
	var height := RoomShape.height(room)
	assert_true(x >= 0 and y >= 0 and x + fw <= width and y + fh <= height, "%s/%s: %s %s is outside the room at %d:%d (%dx%d)" % [label, room_id, kind_name, entry_id, x, y, fw, fh])
	if x < 0 or y < 0 or x + fw > width or y + fh > height or tiles.is_empty():
		return
	for dy in range(fh):
		for dx in range(fw):
			var cx := x + dx
			var cy := y + dy
			var tile := int(tiles[cy][cx])
			assert_false(tile in [Types.TILE_WALL, Types.TILE_OBSTACLE], "%s/%s: %s %s stands on blocked tile %d at %d:%d" % [label, room_id, kind_name, entry_id, tile, cx, cy])
			if kind_name == "entity" and kind in [
				"enemy", "elite", "miniboss", "boss", "normal", "fast",
				"shooting", "jumping", "chaotic", "bomber", "healer", "charger", "summoner", "spinner",
				"capacitor_enemy", "resistor_enemy", "diode_enemy", "transistor_enemy", "overclock_enemy",
				"cursor_enemy", "popup_enemy", "folder_enemy", "antivirus_enemy", "trojan_enemy"
			]:
				assert_false(entrance_indices.has(cy * width + cx), "%s/%s: enemy %s must not stand in the entrance zone" % [label, room_id, entry_id])
