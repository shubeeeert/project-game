extends Skill
class_name EarthWallSkill

const EffectScript = preload("res://scripts/skills/earth_wall_effect.gd")
const WIDTH_CELLS: float = 3.0

func _init() -> void:
	skill_id = SkillLibrary.EARTH_WALL
	skill_name = "Стена"
	flavor = "Сбей врагов с ног"
	description = "Создает прямо перед игроком стену, шириной 3 клетки, которая блокирует вражеские снаряды. Стена поворачивается за курсором. Через 1 сек стена быстро летит вперед в одном направлении, отталкивая врагов на своем пути и нанося урон.\nУрон: 150% + 50% за уровень. Перезарядка: 10 сек."
	cooldown = 10.0
	elements = [Elements.EARTH]

func damage_multiplier() -> float:
	return 1.5 + 0.5 * float(level)

func width_cells() -> float:
	return WIDTH_CELLS

func _execute(user: Node2D) -> void:
	if user == null:
		return
	var direction := _aim_of(user)
	var parent := user.get_parent()
	if parent == null or not (parent is Node2D):
		return

	var wall := EffectScript.new()
	parent.add_child(wall)
	wall.setup(user, direction, damage_for(user), elements)
	wall.global_position = user.global_position + direction * 64.0

func _aim_of(user: Node2D) -> Vector2:
	var value = user.get("aim_direction")
	if value is Vector2 and (value as Vector2).length_squared() > 0.0001:
		return (value as Vector2).normalized()
	return Vector2.RIGHT
