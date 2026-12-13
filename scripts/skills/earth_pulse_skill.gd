extends Skill
class_name EarthPulseSkill

const RADIUS_CELLS: float = 2.0
const RADIUS_GROWTH_PER_LEVEL: float = 0.25

func _init() -> void:
	skill_id = SkillLibrary.EARTH_PULSE
	skill_name = "Сила земли"
	flavor = "Ударная волна"
	description = "Волна камней радиусом 2 клетки (+25% радиуса за уровень). Урон: 270% + 30% за уровень.\nПерезарядка - 12 сек."
	cooldown = 12.0
	elements = [Elements.EARTH]

func damage_multiplier() -> float:
	return 2.7 + 0.3 * float(level)

## Радиус растёт на 25% базового значения за каждый уровень после первого.
func radius_multiplier() -> float:
	return 1.0 + RADIUS_GROWTH_PER_LEVEL * float(level - 1)

func radius_cells() -> float:
	return RADIUS_CELLS * radius_multiplier()

func _execute(user: Node2D) -> void:
	if user == null:
		return
	var radius := radius_cells() * 64.0
	var targets: Array = []
	var tree := user.get_tree()
	if tree != null:
		for enemy in tree.get_nodes_in_group("enemy"):
			if not is_instance_valid(enemy) or not (enemy is Node2D):
				continue
			if enemy.get("is_respawning") == true:
				continue
			var health = enemy.get("health")
			if health != null and health.has_method("is_dead") and health.is_dead():
				continue
			if (enemy as Node2D).global_position.distance_to(user.global_position) <= radius:
				targets.append(enemy)

	for enemy in targets:
		ElementalReactions.apply_attack(enemy as Node2D, elements,
			damage_for(user), targets, user)
		if is_instance_valid(enemy) and (enemy as Node2D).has_method("apply_knockback"):
			var push := ((enemy as Node2D).global_position - user.global_position)
			var push_dir := push.normalized() if push.length_squared() > 0.01 else Vector2.RIGHT
			(enemy as Node2D).apply_knockback(push_dir * 320.0)

	var parent := user.get_parent()
	if parent != null and parent is Node2D:
		SkillVisuals.earth_quake(parent as Node2D, user.global_position, radius)
