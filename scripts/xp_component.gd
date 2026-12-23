extends Node
class_name XPComponent

signal xp_gained(current_xp: float, xp_to_next: int)
signal level_up(new_level: int)

@export var base_xp_to_level := 5
const XP_PRECISION := 0.001
const ENEMY_XP := {
	"FastEnemy": 1.2, "ShootingEnemy": 1.4, "JumpingEnemy": 1.5,
	"BomberEnemy": 1.5, "HealerEnemy": 2.0, "SummonerEnemy": 2.5,
	"EliteEnemy": 3.0, "Boss1": 12.0, "Boss2": 18.0, "Boss3": 25.0
}
var current_level := 1
var current_xp := 0.0

func get_xp_to_next_level() -> int:
	return maxi(1, roundi(base_xp_to_level * pow(current_level, 1.25)))

static func enemy_base(path: String, summoned: bool, flawless: bool) -> float:
	if summoned:
		return 0.0
	var key := path.get_file().get_basename()
	var base := float(ENEMY_XP.get(key, 1.0))
	return base * 1.25 if flawless and key in ["Boss1", "Boss2", "Boss3"] else base

static func clear_base(big: bool, flawless: bool) -> float:
	return 2.0 + (3.0 if big else 0.0) + (2.0 if flawless else 0.0)

static func award(tree: SceneTree, amount: float, fixed := false) -> void:
	if amount <= 0.0:
		return
	var network := tree.root.get_node_or_null("NetworkManager")
	if network != null and network.is_coop():
		network.grant_shared_xp(amount, fixed)
		return
	var player := tree.get_first_node_in_group("player")
	if player != null:
		var xp := player.get_node_or_null("XPComponent")
		if xp != null:
			xp.add_xp(amount, fixed)

static func xp_multiplier_for(difficulty: float) -> float:
	return 1.0 + 0.65 * sqrt(maxf(0.0, difficulty))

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

func add_xp(amount: float, fixed := false) -> float:
	var granted := amount if fixed else scaled_xp_for(amount, _current_difficulty())
	if granted <= 0.0:
		return 0.0

	current_xp = snappedf(current_xp + granted, XP_PRECISION)

	# Проверяем, достаточно ли опыта для повышения уровня
	while current_xp >= float(get_xp_to_next_level()):
		_level_up()

	xp_gained.emit(current_xp, get_xp_to_next_level())
	return granted

func _level_up() -> void:
	current_xp -= float(get_xp_to_next_level())
	current_level += 1
	level_up.emit(current_level)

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
	if current_level == level and is_equal_approx(xp,current_xp):
		return
	current_level = maxi(1, level)
	current_xp = maxf(0.0, xp)
	xp_gained.emit(current_xp, get_xp_to_next_level())
