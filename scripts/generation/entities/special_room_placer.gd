extends RefCounted

## Специальные комнаты: босс, магазин и сокровищница.
## Модуль наполняет комнату обязательным контентом до общей расстановки врагов.

const Types = preload("res://scripts/generation/core/generation_types.gd")
const Ids = preload("res://scripts/generation/core/stable_ids.gd")
const Factory = preload("res://scripts/generation/entities/entity_factory.gd")

static func populate(room: Dictionary, floor_index: int, pools: RefCounted, budget: RefCounted, rng: RefCounted, safe: Dictionary, occupied: Dictionary, reachable: Variant) -> void:
	match String(room.get("type", "NORMAL")):
		"BOSS":
			_place_boss(room, floor_index, pools, budget, rng, safe, occupied, reachable)
		"TREASURE":
			_place_treasure_items(room, floor_index, rng, occupied, reachable)
		"SHOP":
			_place_shop(room, floor_index, pools, rng, occupied, reachable)
		_:
			pass

static func _place_boss(room, floor_index: int, pools: RefCounted, budget: RefCounted, rng: RefCounted, safe: Dictionary, occupied: Dictionary, reachable: Variant) -> void:
	var entry: Dictionary = pools.enemy_by_kind("boss", floor_index)
	if entry.is_empty():
		return
	var cell_value := _boss_spawn_cell(room, rng, safe, occupied, reachable)
	if cell_value.is_empty():
		return
	var entity := Factory.make_enemy(floor_index, room, entry, cell_value, room.get("entities", []).size(), "boss")
	entity["footprint_w"] = 2
	entity["footprint_h"] = 2
	_force_spend(budget, float(entity.get("cost", 0)))
	room["entities"].append(entity)
	Factory.reserve_footprint(room, occupied, cell_value, 2, 2)

## В сокровищнице лежат 2-3 случайных предмета прямо на пьедесталах.
## Сундуков здесь больше нет: предмет подбирается касанием.
static func _place_treasure_items(room, floor_index: int, rng: RefCounted, occupied: Dictionary, reachable: Variant) -> void:
	var count := 2
	if rng != null and rng.has_method("next_int"):
		count = rng.next_int(2, 3)
	var pool: Array = Items.ITEM_IDS.duplicate()
	if pool.is_empty():
		return
	if rng != null and rng.has_method("shuffle"):
		rng.shuffle(pool)
	else:
		pool.sort()
	var room_id := String(room.get("id", ""))
	for i in range(mini(count, pool.size())):
		var reward_item_id := String(pool[i])
		var cell_value := _item_cell(room, rng, occupied, reachable)
		if cell_value.is_empty():
			break
		var stable_id := Ids.item_id(floor_index, room_id, "treasure_" + reward_item_id, i)
		room["items"].append({
			"id": stable_id,
			"item_id": stable_id,
			"type": reward_item_id,
			"kind": "pickup",
			"cell": Types.cell_from(cell_value),
			"cost": 0,
			"value": 1,
			"price": 0,
			"rarity": "rare",
			"tags": ["treasure", "item", "loot"],
			"reward_item_id": reward_item_id
		})
		Factory.reserve(room, occupied, cell_value)

static func _place_shop(room, floor_index: int, pools: RefCounted, rng: RefCounted, occupied: Dictionary, reachable: Variant) -> void:
	var count := 2
	var roll := float(rng.next_float()) if rng != null and rng.has_method("next_float") else 0.5
	if roll < 0.15:
		count = 3
	elif roll < 0.55:
		count = 1
	var pool: Array = Items.ITEM_IDS.duplicate()
	if rng != null and rng.has_method("shuffle"):
		rng.shuffle(pool)
	else:
		pool.sort()
	for i in range(mini(count, pool.size())):
		var reward_item_id := String(pool[i])
		var cell_value := _item_cell(room, rng, occupied, reachable)
		if cell_value.is_empty():
			break
		var item := {
			"id": Ids.item_id(floor_index, String(room.get("id", "")), "shop_" + reward_item_id, i),
			"type": reward_item_id,
			"kind": "shop_good",
			"cell": Types.cell_from(cell_value),
			"cost": 0,
			"value": 1,
			"price": 100,
			"rarity": "common",
			"tags": ["shop", "item"],
			"reward_item_id": reward_item_id
		}
		room["items"].append(item)
		Factory.reserve(room, occupied, cell_value)

	# Ключ — обязательный товар магазина с базовой ценой 50 монет.
	var key_cell := _item_cell(room, rng, occupied, reachable)
	if not key_cell.is_empty():
		room["items"].append({
			"id": Ids.item_id(floor_index, String(room.get("id", "")), "shop_key", 0),
			"type": "shop_key",
			"kind": "shop_key",
			"cell": key_cell,
			"cost": 0,
			"value": 1,
			"price": 50,
			"rarity": "common",
			"tags": ["shop", "key"]
		})
		Factory.reserve(room, occupied, key_cell)

	var room_w := Types.room_width(room)
	var npc_cell := Types.cell(room_w / 2, 2)
	if room.get("zones", {}).get("entrance", []).has(npc_cell):
		npc_cell = Types.cell(room_w / 2, 4)
	if occupied.has(Types.cell_index_in(room, npc_cell)) or Factory.tile_at(room, npc_cell) == Types.TILE_WALL:
		# NPC — обязательный контент магазина, поэтому при занятой
		# центральной клетке ищем любую свободную проходимую клетку.
		npc_cell = Factory.pick_cell(room, {}, occupied, rng, [Types.TILE_FLOOR, Types.TILE_SPAWN_POINT], reachable, 1)
	if not npc_cell.is_empty() and not occupied.has(Types.cell_index_in(room, npc_cell)):
		room["entities"].append({
			"id": "npc_shop_f%d_%s" % [floor_index, String(room.get("id", ""))],
			"type": "shopkeeper",
			"kind": "npc",
			"cell": npc_cell,
			"cost": 0,
			"elite": false,
			"tags": ["npc", "shop"]
		})
		Factory.reserve(room, occupied, npc_cell)

static func _boss_spawn_cell(room: Dictionary, rng: RefCounted, _safe: Dictionary, occupied: Dictionary, reachable: Variant) -> Dictionary:
	# Валидатор запрещает боссу стоять на клетках входа, поэтому блокируем
	# именно зону entrance, а не весь safe: в safe входит и сам спавн босса,
	# из-за чего 2x2 не находился нигде.
	var blocked := {}
	for cell_value in room.get("zones", {}).get("entrance", []):
		blocked[Types.cell_index_in(room, cell_value)] = true
	var allowed := [Types.TILE_FLOOR, Types.TILE_SPAWN_POINT]
	for point in room.get("spawn_points", []):
		if String(point.get("kind", "")) != "boss":
			continue
		var anchor := Types.cell_from(point.get("cell", Types.cell(0, 0)))
		if Factory.footprint_fits(room, anchor, 2, 2, blocked, occupied, allowed, reachable):
			return anchor
		# Пробуем сдвинуть якорь так, чтобы 2x2 поместился вокруг спавн-точки.
		for dy in [-1, 0]:
			for dx in [-1, 0]:
				var shifted := Types.cell(int(anchor.x) + dx, int(anchor.y) + dy)
				if Factory.footprint_fits(room, shifted, 2, 2, blocked, occupied, allowed, reachable):
					return shifted
	return Factory.pick_footprint(room, blocked, occupied, rng, allowed, 2, 2, reachable)

static func _spawn_cell(room: Dictionary, kind: String, rng: RefCounted, safe: Dictionary, occupied: Dictionary, reachable: Variant, allow_safe: bool = false) -> Dictionary:
	for point in room.get("spawn_points", []):
		if String(point.get("kind", "")) != kind:
			continue
		var cell_value := Types.cell_from(point.get("cell", Types.cell(0, 0)))
		var key := Types.cell_index_in(room, cell_value)
		if not occupied.has(key) and (allow_safe or not safe.has(key)):
			return cell_value
	# Спавн-точка занята — ищем любую подходящую клетку.
	var blocked := {} if allow_safe else safe
	return Factory.pick_cell(room, blocked, occupied, rng, [Types.TILE_FLOOR, Types.TILE_SPAWN_POINT], reachable)

static func _item_cell(room: Dictionary, rng: RefCounted, occupied: Dictionary, reachable: Variant) -> Dictionary:
	var pedestals: Array = room.get("zones", {}).get("reward", []).duplicate()
	rng.shuffle(pedestals)
	for cell_value in pedestals:
		var key := Types.cell_index_in(room, cell_value)
		if not occupied.has(key):
			return Types.cell_from(cell_value)
	var fallback := Factory.pick_cell(room, {}, occupied, rng, [Types.TILE_FLOOR, Types.TILE_ITEM_PEDESTAL, Types.TILE_SPAWN_POINT], reachable)
	return fallback

static func _force_spend(budget: RefCounted, cost: float) -> void:
	if budget.try_spend(cost):
		return
	budget.total = budget.spent + cost
	budget.try_spend(cost)
