extends Skill
class_name FireBindSkill

const INVISIBILITY_TIME: float = 1.0
const ROOT_DURATION: float = 1.5

func _init() -> void:
	skill_id = SkillLibrary.FIRE_BIND
	skill_name = "Огненные путы"
	flavor = "Свяжи врагов своим огнём"
	description = "Игрок на 1 секунду исчезает, становясь неуязвимым, и накладывает на всех врагов в радиусе базовой атаки обездвиживание.\nУрон: 80% + 25% за уровень. Перезарядка: 8 сек."
	cooldown = 8.0
	elements = [Elements.FIRE]

func damage_multiplier() -> float:
	return 0.8 + 0.25 * float(level)

func _execute(user: Node2D) -> void:
	if user == null:
		return

	var radius := 64.0
	var stats = user.get("stats")
	if stats is Object:
		var attack_range = stats.get("attack_range")
		if attack_range is int or attack_range is float:
			radius = maxf(0.0, float(attack_range)) * 64.0

	if user.has_method("start_invisibility"):
		user.start_invisibility(INVISIBILITY_TIME)
	elif user.has_method("grant_invincibility"):
		user.grant_invincibility(INVISIBILITY_TIME)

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

	var damage := damage_for(user)
	for enemy in targets:
		ElementalReactions.apply_attack(enemy as Node2D, elements, damage, targets, user)
		if is_instance_valid(enemy) and (enemy as Node2D).has_method("apply_root"):
			(enemy as Node2D).apply_root(ROOT_DURATION)

	var parent := user.get_parent()
	if parent != null and parent is Node2D:
		SkillVisuals.fire_bind_sigil(parent as Node2D, user.global_position, radius, 0.72)
		SkillVisuals.camera_shake(parent, 4.5, 0.16)
		for enemy in targets:
			if is_instance_valid(enemy):
				SkillVisuals.fire_bind_sigil(parent as Node2D, (enemy as Node2D).global_position, 32.0, ROOT_DURATION * 0.65)
