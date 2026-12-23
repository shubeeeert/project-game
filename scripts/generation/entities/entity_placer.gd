extends RefCounted

## Размещение сущностей по бюджету сложности.
## Порядок: обязательный контент спецкомнаты -> враги -> ловушки.
## Враги не попадают в безопасную зону входа и на непроходимые тайлы.

const Types = preload("res://scripts/generation/core/generation_types.gd")
const RoomShape = preload("res://scripts/generation/core/room_shape.gd")
const Factory = preload("res://scripts/generation/entities/entity_factory.gd")
const CellPicker = preload("res://scripts/generation/entities/cell_picker.gd")
const EntityBudget = preload("res://scripts/generation/entities/entity_budget.gd")
const SafeZone = preload("res://scripts/generation/entities/safe_zone_builder.gd")
const SpecialRooms = preload("res://scripts/generation/entities/special_room_placer.gd")

const MAX_TRAPS: int = 4

## Потолок врагов зависит от сложности забега: на старте обычная комната
## держит 6 врагов, большая/L/длинная — не больше 10, а к сложности 10
## любой этаж ограничен 20 врагами. Внутри потолка шанс большого количества
## растёт вместе со сложностью.
const ENEMY_HARD_CAP: int = 20
const ENEMY_START_CAP_NORMAL: int = 6
const ENEMY_START_CAP_LARGE: int = 10
const ENEMY_START_MIN_NORMAL: int = 6
const ENEMY_START_MIN_LARGE: int = 4
const ENEMY_HARD_MIN: int = 8
const ENEMY_HARD_DIFFICULTY: float = 10.0

static func populate(room: Dictionary, floor_index: int, config: Dictionary, tuning: Dictionary, rng: RefCounted, pools: RefCounted, depth: int, picker_builder: Callable = Callable()) -> Dictionary:
	room["floor_index"] = floor_index
	room["entities"] = room.get("entities", [])
	room["items"] = room.get("items", [])
	room["traps"] = room.get("traps", [])
	var budget: RefCounted = EntityBudget.for_room(room, config, tuning, depth)
	var safe := SafeZone.build(room, int(config.get("safe_zone_radius", 3)))
	var occupied: Dictionary = {}
	for collection in [room["entities"], room["items"], room["traps"]]:
		for entry in collection:
			Factory.reserve(room, occupied, entry.get("cell", Types.cell(0, 0)))
	var reachable := Factory.reachable_keys(room)

	SpecialRooms.populate(room, floor_index, pools, budget, rng, safe, occupied, reachable)

	# Один список свободных клеток на комнату вместо полного сканирования
	# сетки на каждого врага и каждую ловушку.
	var room_type := String(room.get("type", "NORMAL"))
	var picker: RefCounted
	if room_type == "NORMAL" and picker_builder.is_valid():
		picker = picker_builder.call(room, safe, reachable,
			[Types.TILE_FLOOR, Types.TILE_SPAWN_POINT], rng.fork("ai_cell_picker"),
			float(tuning.get("difficulty", 1.0)))
		room["ai_entities"] = {"model": "enemy", "available": picker.evaluations > 0, "evaluations": picker.evaluations}
	elif room_type == "NORMAL":
		picker = CellPicker.build(
			room,
			safe,
			reachable,
			[Types.TILE_FLOOR, Types.TILE_SPAWN_POINT],
			rng.fork("cell_picker")
		)

	if room_type == "NORMAL":
		_fill_enemies(room, floor_index, tuning, rng, pools, budget, safe, occupied, reachable, picker)
		_fill_traps(room, floor_index, tuning, rng, pools, budget, safe, occupied, reachable, picker)

	if room_type == "START":
		budget.spent = 0.0
		room["entities"] = []
		room["traps"] = []

	room["difficulty_budget"] = int(ceil(budget.total))
	room["difficulty_spent"] = int(ceil(budget.spent))
	room["entity_budget"] = budget.to_dict()
	return room

## Сложность, по которой считается количество врагов. Игровой забег передаёт
## её отдельно от difficulty бюджета, чтобы рост сложности увеличивал именно
## число врагов, не ломая остальные таблицы генерации.
static func enemy_difficulty(tuning: Dictionary) -> float:
	return maxf(0.0, float(tuning.get("enemy_count_difficulty", tuning.get("difficulty", 1.0))))

static func _difficulty_bias(difficulty: float) -> float:
	return clampf((difficulty - 1.0) / (ENEMY_HARD_DIFFICULTY - 1.0), 0.0, 1.0)

## Верхняя граница врагов в комнате. Увеличенные комнаты на старте получают
## не больше 10, обычные — 6; к сложности 10 потолок поднимается до 20.
static func enemy_cap(room: Dictionary, difficulty: float) -> int:
	var large := RoomShape.block_count(room) > 1
	var start_cap := ENEMY_START_CAP_LARGE if large else ENEMY_START_CAP_NORMAL
	var cap := roundi(lerpf(float(start_cap), float(ENEMY_HARD_CAP), _difficulty_bias(difficulty)))
	return clampi(cap, start_cap, ENEMY_HARD_CAP)

## Целевое число врагов для броска roll (0..1). С ростом сложности растёт и
## потолок, и нижняя граница, а распределение всё чаще выбирает большие
## значения: на старте roll возводится в куб, к сложности 10 — уже нет.
static func enemy_target(room: Dictionary, difficulty: float, roll: float) -> int:
	var cap := enemy_cap(room, difficulty)
	var large := RoomShape.block_count(room) > 1
	var start_min := ENEMY_START_MIN_LARGE if large else ENEMY_START_MIN_NORMAL
	var bias := _difficulty_bias(difficulty)
	var minimum := roundi(lerpf(float(start_min), float(ENEMY_HARD_MIN), bias))
	minimum = clampi(minimum, 1, cap)
	var exponent := lerpf(3.0, 1.0, bias)
	var shaped := pow(clampf(roll, 0.0, 1.0), exponent)
	var target := minimum + roundi(float(cap - minimum) * shaped)
	return clampi(target, minimum, cap)

static func _fill_enemies(room: Dictionary, floor_index: int, tuning: Dictionary, rng: RefCounted, pools: RefCounted, budget: RefCounted, safe: Dictionary, occupied: Dictionary, reachable: Variant, picker: RefCounted = null) -> void:
	var eligible: Array = []
	var elite_chance := clampf(float(tuning.get("elite_chance", 0.1)), 0.0, 1.0)
	var elite_entries: Array = []
	var difficulty := enemy_difficulty(tuning)
	var max_count := enemy_target(room, difficulty, rng.next_float())
	for entry in pools.eligible_enemies(floor_index):
		var kind := String(entry.get("kind", "normal"))
		if kind in ["boss", "miniboss"]:
			continue
		if kind == "elite":
			elite_entries.append(entry)
			continue
		eligible.append(entry)
	if eligible.is_empty():
		return
	var placed := 0
	var guard := 0
	while placed < max_count and guard < ENEMY_HARD_CAP * 8:
		guard += 1
		var pool: Array = eligible
		if not elite_entries.is_empty() and rng.chance(elite_chance):
			pool = elite_entries
		var chosen: Variant = rng.weighted_choice(pools.weights_for(pool))
		if chosen == null:
			break
		var entry: Dictionary = chosen
		var cost := float(entry.get("threat_cost", 1))
		if not budget.can_spend(cost):
			break
		var cell_value := _pick_cell(room, safe, occupied, rng, reachable, picker)
		if cell_value.is_empty():
			break
		var ordinal: int = int(room["entities"].size())
		var entity := Factory.make_enemy(floor_index, room, entry, cell_value, ordinal)
		if not budget.try_spend(cost):
			break
		room["entities"].append(entity)
		Factory.reserve(room, occupied, cell_value)
		placed += 1

static func _fill_traps(room: Dictionary, floor_index: int, tuning: Dictionary, rng: RefCounted, pools: RefCounted, budget: RefCounted, safe: Dictionary, occupied: Dictionary, reachable: Variant, picker: RefCounted = null) -> void:
	var eligible: Array = pools.eligible_traps(floor_index)
	if eligible.is_empty():
		return
	var density := clampf(float(tuning.get("trap_density", 0.1)), 0.0, 0.5)
	var ratio := RoomShape.area_ratio(room)
	var max_count := clampi(1 + int(round(density * 10.0 * ratio)), 1, MAX_TRAPS * 4)
	var placed := 0
	var guard := 0
	while placed < max_count and guard < MAX_TRAPS * 8:
		guard += 1
		var chosen: Variant = rng.weighted_choice(pools.weights_for(eligible))
		if chosen == null:
			break
		var entry: Dictionary = chosen
		var cost := float(entry.get("hazard_cost", 1))
		if not budget.can_spend(cost):
			break
		var cell_value := _pick_cell(room, safe, occupied, rng, reachable, picker)
		if cell_value.is_empty():
			break
		var trap := Factory.make_trap(floor_index, room, entry, cell_value, room["traps"].size())
		if not budget.try_spend(cost):
			break
		room["traps"].append(trap)
		Factory.reserve(room, occupied, cell_value)
		placed += 1

static func _pick_cell(room: Dictionary, safe: Dictionary, occupied: Dictionary, rng: RefCounted, reachable: Variant, picker: RefCounted) -> Dictionary:
	if picker != null:
		return picker.pick(rng, occupied)
	return Factory.pick_cell(room, safe, occupied, rng, [Types.TILE_FLOOR, Types.TILE_SPAWN_POINT], reachable)
