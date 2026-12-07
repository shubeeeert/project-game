extends Skill
class_name TornadoSkill

const EffectScript = preload("res://scripts/skills/tornado_effect.gd")
const RADIUS_CELLS: float = 2.0
const RANGE_CELLS: float = 10.0

func _init() -> void:
	skill_id = SkillLibrary.TORNADO
	skill_name = "Торнадо"
	flavor = "Пусть твой ветер унесет врагов"
	description = "Выпускает в сторону курсора торнадо, радиусом 2 клетки, который засасывает врагов и отталкивает их вместе с собой.\nДальность полета торнадо: 10 клеток. Урон: 50% в секунду + 25% за уровень. Перезарядка: 12 сек."
	cooldown = 12.0
	elements = [Elements.WIND]

## Урон в секунду; срок жизни торнадо и радиус заданы отдельно.
func damage_multiplier() -> float:
	return 0.5 + 0.25 * float(level)

func radius_cells() -> float:
	return RADIUS_CELLS

func _execute(user: Node2D) -> void:
	if user == null:
		return
	var direction := _aim_of(user)
	var parent := user.get_parent()
	if parent == null or not (parent is Node2D):
		return

	var effect := EffectScript.new()
	parent.add_child(effect)
	effect.setup(user, direction, damage_for(user), elements,
		RADIUS_CELLS * 64.0, RANGE_CELLS * 64.0)
	effect.global_position = user.global_position + direction * 32.0
	SkillVisuals.ring(parent as Node2D, effect.global_position,
		Elements.color(Elements.WIND), RADIUS_CELLS * 64.0, 0.4, 5.0)

func _aim_of(user: Node2D) -> Vector2:
	var value = user.get("aim_direction")
	if value is Vector2 and (value as Vector2).length_squared() > 0.0001:
		return (value as Vector2).normalized()
	return Vector2.RIGHT
