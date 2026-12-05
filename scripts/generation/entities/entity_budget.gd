extends RefCounted

## Бюджет сложности комнаты. Хранит общий лимит и потраченную сумму.
## Допускает перерасход не более 5%, если не включён hard mode.

const GenerationConfig = preload("res://scripts/generation/core/generation_config.gd")
const Types = preload("res://scripts/generation/core/generation_types.gd")
const RoomShape = preload("res://scripts/generation/core/room_shape.gd")

## При росте игровой сложности потолок врагов поднимается до 20; бюджет
## обычной комнаты тоже растёт, иначе стоимость врагов не дала бы набрать
## разрешённое количество.
const ENEMY_COUNT_HARD_DIFFICULTY: float = 10.0
const ENEMY_BUDGET_MAX_MULTIPLIER: float = 2.5

var total: float = 0.0
var spent: float = 0.0
var hard_mode: bool = false
var difficulty: float = 1.0
var room_type: String = "NORMAL"

static func for_room(room: Dictionary, config: Dictionary, tuning: Dictionary, depth: int) -> RefCounted:
	var budget = load("res://scripts/generation/entities/entity_budget.gd").new()
	var room_type := String(room.get("type", "NORMAL"))
	var floor_index := int(room.get("floor_index", 1))
	if room_type == "START":
		budget.total = 0.0
	elif room_type == "BOSS":
		budget.total = maxf(
			GenerationConfig.room_budget(config, floor_index, room_type, depth),
			float(config.get("budget", {}).get("base", 30.0)) * float(tuning.get("difficulty", 1.0))
		)
	else:
		budget.total = GenerationConfig.room_budget(config, floor_index, room_type, depth)
	# Большая комната вмещает пропорционально больше врагов и ловушек.
	budget.total *= RoomShape.area_ratio(room)
	# Количество врагов считается по отдельной игровой сложности; бюджет
	# обычной комнаты должен успевать за ним, иначе потолок 20 недостижим.
	if room_type == "NORMAL":
		budget.total *= enemy_budget_multiplier(tuning)
	budget.room_type = room_type
	budget.difficulty = float(tuning.get("difficulty", 1.0))
	budget.hard_mode = bool(config.get("budget", {}).get("hard_mode", false))
	if room_type in ["SHOP", "TREASURE", "START"]:
		budget.total = minf(budget.total, 18.0 * RoomShape.area_ratio(room))
	return budget

## Сложность количества врагов: игровой забег передаёт её отдельным ключом,
## офлайн-генерация берёт обычную difficulty этажа.
static func enemy_count_difficulty(tuning: Dictionary) -> float:
	return maxf(0.0, float(tuning.get("enemy_count_difficulty", tuning.get("difficulty", 1.0))))

static func enemy_budget_multiplier(tuning: Dictionary) -> float:
	var difficulty := enemy_count_difficulty(tuning)
	var bias := clampf((difficulty - 1.0) / (ENEMY_COUNT_HARD_DIFFICULTY - 1.0), 0.0, 1.0)
	return lerpf(1.0, ENEMY_BUDGET_MAX_MULTIPLIER, bias)

func cap() -> float:
	return total * (1.0 if hard_mode else 1.05)

func remaining() -> float:
	return maxf(0.0, cap() - spent)

func can_spend(cost: float) -> bool:
	return spent + cost <= cap() + 0.0001

func try_spend(cost: float) -> bool:
	if not can_spend(cost):
		return false
	spent += cost
	return true

func refund(cost: float) -> void:
	spent = maxf(0.0, spent - cost)

func overspent() -> bool:
	return spent > cap() + 0.0001

func to_dict() -> Dictionary:
	return {
		"total": total,
		"spent": spent,
		"cap": cap(),
		"hard_mode": hard_mode,
		"room_type": room_type
	}

static func exceeds(room: Dictionary) -> bool:
	var budget := float(room.get("difficulty_budget", 0))
	var spent := float(room.get("difficulty_spent", 0))
	return spent > budget * 1.05 + 0.0001
