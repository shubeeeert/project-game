extends Skill
class_name FireballSkill

const ProjectileScript = preload("res://scripts/skills/skill_projectile.gd")
const BLAST_RADIUS_CELLS: float = 1.0
const RADIUS_GROWTH_PER_LEVEL: float = 0.2

func _init() -> void:
	skill_id = SkillLibrary.FIREBALL
	skill_name = "Огненный шар"
	flavor = "Поджигающий шар огня"
	description = "Огненный шар радиусом 1 клетка (+20% радиуса за уровень). Поджигает. Урон: 150% + 50% за уровень. Перезарядка - 8 сек."
	cooldown = 8.0
	elements = [Elements.FIRE]

func damage_multiplier() -> float:
	return 1.5 + 0.5 * float(level)

## Радиус растёт на 20% базового значения за каждый уровень после первого.
func radius_multiplier() -> float:
	return 1.0 + RADIUS_GROWTH_PER_LEVEL * float(level - 1)

func radius_cells() -> float:
	return BLAST_RADIUS_CELLS * radius_multiplier()

func _execute(user: Node2D) -> void:
	if user == null:
		return
	var direction := _aim_of(user)
	var parent := user.get_parent()
	if parent == null:
		parent = user

	var projectile := ProjectileScript.new()
	projectile.setup(user, direction, damage_for(user), elements, radius_cells() * 64.0)
	parent.add_child(projectile)
	projectile.global_position = user.global_position + direction.normalized() * 24.0
	SkillVisuals.burst(parent as Node2D, projectile.global_position, Elements.color(Elements.FIRE), 20.0, 0.22)
