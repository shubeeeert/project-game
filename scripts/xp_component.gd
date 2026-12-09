extends Node
class_name XPComponent

signal xp_gained(current_xp: float, xp_to_next: int)
signal level_up(new_level: int)

# ⭐ НАСТРОЙКИ
@export var xp_per_enemy: int = 1  # Базовый опыт за одного врага
@export var base_xp_to_level: int = 5  # Базовое количество для 1→2 уровня

## За каждые 0.1 сложности получаемый опыт растёт на 10%:
## множитель = 1 + difficulty (0.1 → 1.1, 1.0 → 2.0).
const XP_BONUS_PER_DIFFICULTY: float = 1.0
const XP_PRECISION: float = 0.001

# ⭐ СОСТОЯНИЕ
var current_level: int = 1
## Опыт хранится дробным: при сложности 0.1 награда 1.1 не теряется
## при округлении, поэтому бонус работает на каждом шаге сложности.
var current_xp: float = 0.0

func _ready() -> void:
	print("=== XP COMPONENT READY ===")
	print("Starting level: ", current_level)
	print("XP to next level: ", get_xp_to_next_level())

# ⭐ ФОРМУЛА РОСТА ОПЫТА
# Линейная: 5, 10, 15, 20, 25... (как в Diablo, Path of Exile)
func get_xp_to_next_level() -> int:
	return base_xp_to_level * current_level

# Альтернативные формулы (можно переключить):
# Квадратичная (как в WoW): return base_xp_to_level * current_level * current_level
# Степенная (как в D&D): return int(base_xp_to_level * pow(current_level, 1.5))

## Множитель опыта от сложности. Отрицательная сложность не даёт штрафа.
static func xp_multiplier_for(difficulty: float) -> float:
	return 1.0 + XP_BONUS_PER_DIFFICULTY * maxf(0.0, difficulty)

## Итоговая награда опыта с учётом сложности (может быть дробной).
static func scaled_xp_for(base_amount: float, difficulty: float) -> float:
	return maxf(0.0, base_amount) * xp_multiplier_for(difficulty)

## Текущая сложность забега. Если XPComponent проверяют вне дерева игры,
## менеджер может отсутствовать — тогда используется базовый множитель.
func _current_difficulty() -> float:
	var manager := get_node_or_null("/root/GameManager")
	if manager == null:
		return 0.0
	return float(manager.get_difficulty())

## Начисляет базовый опыт с бонусом от текущей сложности.
## Возвращает фактически добавленное количество (для логов и тестов).
func add_xp(amount: int) -> float:
	if amount <= 0:
		return 0.0

	var granted := scaled_xp_for(float(amount), _current_difficulty())
	if granted <= 0.0:
		return 0.0

	current_xp = snappedf(current_xp + granted, XP_PRECISION)
	print("⭐ XP gained: +", granted, " | Total: ", current_xp, "/", get_xp_to_next_level())

	# Проверяем, достаточно ли опыта для повышения уровня
	while current_xp >= float(get_xp_to_next_level()):
		_level_up()

	xp_gained.emit(current_xp, get_xp_to_next_level())
	return granted

func _level_up() -> void:
	current_xp -= float(get_xp_to_next_level())
	current_level += 1

	print("🎉 LEVEL UP! New level: ", current_level)
	print("   XP to next level: ", get_xp_to_next_level())

	level_up.emit(current_level)

	# ⭐ Здесь в будущем можно вызвать событие повышения уровня
	# Например: открыть навыки, восстановить здоровье, усилить характеристики

func get_level() -> int:
	return current_level

func get_current_xp() -> float:
	return current_xp

func get_xp_progress() -> float:
	# Прогресс от 0.0 до 1.0 для полоски
	return current_xp / float(get_xp_to_next_level())

## Клиентское зеркало общего опыта. Меню уровня открывает хост отдельным
## событием, поэтому сигнал level_up здесь намеренно не испускается.
func set_network_state(level: int, xp: float) -> void:
	current_level = maxi(1, level)
	current_xp = maxf(0.0, xp)
	xp_gained.emit(current_xp, get_xp_to_next_level())
