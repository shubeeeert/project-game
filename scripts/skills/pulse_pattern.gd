extends Skill

# Four spells share the same damage and target rules. Timed waves belong to
# the room, so changing rooms cancels the remaining strikes and their effects.
const PATTERNS := {
	&"phoenix": ["След феникса", "Оставляет три огненных всплеска на ходу", Elements.FIRE, 8.0, 0.8, 1.45, "ff6442"],
	&"permafrost": ["Полярная ночь", "Обмораживает врагов и повторно бьёт льдом через секунду", Elements.ICE, 10.0, 1.05, 2.8, "68cfff"],
	&"cyclone": ["Вакуум", "Уничтожает пули рядом. Каждая усиливает порыв на 25%, до 200%", Elements.WIND, 7.0, 1.2, 3.3, "5cf8cc"],
	&"fault": ["Разлом", "Четыре удара по линии прицела. Оглушает обычных врагов", Elements.EARTH, 9.0, 1.45, 1.25, "ffbd64"],
}

func _init(id: StringName = &"phoenix") -> void:
	skill_id = id
	var spec: Array = PATTERNS[id]
	skill_name = spec[0]
	flavor = spec[1]
	elements = [spec[2]]
	cooldown = spec[3]
	description = "%s.\nУрон за волну — %d%% (+20%% за уровень). Перезарядка — %d с." % [
		flavor, roundi(float(spec[4]) * 100), int(cooldown)]
	icon = load("res://sprites/abyss/frames/%s.png" % id)

func damage_multiplier() -> float:
	return float(PATTERNS[skill_id][4]) + (level - 1) * 0.2

func radius_cells() -> float:
	return PATTERNS[skill_id][5]

func _execute(user: Node2D) -> void:
	if not user or not user.is_inside_tree():
		return
	var manager := user.get_node_or_null("/root/RoomManager")
	var room: Node2D = manager.current_room if manager and is_instance_valid(manager.current_room) else user.get_parent()
	if not room:
		return
	var origin := user.global_position
	var aim: Vector2 = user.get("aim_direction") if user.get("aim_direction") is Vector2 else Vector2.RIGHT
	var count: int = {&"phoenix":3, &"permafrost":2, &"fault":4}.get(skill_id, 1)
	var interval: float = {&"phoenix":0.45, &"permafrost":1.0, &"fault":0.13}.get(skill_id, 0.0)
	var sequence := room.create_tween()
	for step in count:
		if step > 0:
			sequence.tween_interval(interval)
		sequence.tween_callback(_wave.bind(user, room, origin, aim, step))

func _wave(user: Node2D, room: Node2D, origin: Vector2, aim: Vector2, step: int) -> void:
	if not is_instance_valid(user) or user.get("is_dead") == true:
		return
	var center := origin
	if skill_id == &"phoenix":
		center = user.global_position
	if skill_id == &"fault":
		center += aim * (64.0 + 92.0 * step)
	var color := Color(String(PATTERNS[skill_id][6]))
	var radius := radius_cells() * 64.0
	SkillVisuals.ring(room, center, color, radius, 0.36)
	if skill_id == &"phoenix":
		SkillVisuals.fire_explosion(room, center, radius, true)
	elif skill_id == &"fault":
		SkillVisuals.earth_quake(room, center, radius)
	else:
		SkillVisuals.burst(room, center, color, radius * 0.72)
	var net := user.get_node_or_null("/root/NetworkManager")
	if net and net.is_client():
		return
	var absorbed := 0
	if skill_id == &"cyclone":
		for shot in room.get_tree().get_nodes_in_group("enemy_bullet"):
			if shot.global_position.distance_to(center) <= radius and not shot.is_queued_for_deletion():
				shot.queue_free()
				absorbed += 1
	var targets: Array = []
	for enemy in room.get_tree().get_nodes_in_group("enemy"):
		if enemy.get("is_respawning") != true and enemy.global_position.distance_to(center) <= radius:
			targets.append(enemy)
	var value := roundi(damage_for(user) * (1.0 + 0.25 * mini(4,absorbed)))
	for target in targets:
		ElementalReactions.apply_attack(target,elements,value,targets,user)
		if not is_instance_valid(target):
			continue
		if skill_id == &"fault" and target.has_method("apply_stun"):
			target.apply_stun(0.55)
		if skill_id == &"cyclone" and target.has_method("apply_knockback"):
			target.apply_knockback(center.direction_to(target.global_position) * 370.0)
		SkillVisuals.burst(room, target.global_position, color, 28)

