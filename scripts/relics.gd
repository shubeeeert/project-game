extends RefCounted

# Item procs deal effect damage, never a second weapon hit.
static func on_hit(user, enemy, finisher: bool) -> void:
	var room = enemy.get_parent()
	if not room is Node2D:
		return
	var stacks: int = user.item_count("loop_drive")
	if finisher and stacks > 0:
		for slot in user.get_node("SkillManager").skill_slots:
			if slot:
				slot.update_cooldown(0.55 * stacks)
		SkillVisuals.ring(room,user.global_position,Color("48f3e7"),67.0)
	stacks = user.item_count("hive")
	if stacks == 0:
		return
	user.hive_hits = (user.hive_hits + 1) % 4
	if user.hive_hits != 0:
		return
	var targets: Array = user.get_tree().get_nodes_in_group("enemy")
	targets.sort_custom(func(a,b): return user.global_position.distance_squared_to(a.global_position) < user.global_position.distance_squared_to(b.global_position))
	var left := 3
	for target in targets:
		if target.get("is_respawning") == true or target.global_position.distance_to(user.global_position) > 370.0:
			continue
		var bee := Sprite2D.new()
		bee.texture = preload("res://sprites/abyss/frames/hive.png")
		bee.scale = Vector2.ONE * 0.56
		bee.z_index = 14
		room.add_child(bee)
		bee.global_position = user.global_position
		var tw := bee.create_tween()
		tw.tween_property(bee, "global_position", target.global_position, 0.15)
		tw.tween_callback(_sting.bind(bee, target, roundi(user.stats.damage * 0.7 * stacks)))
		left -= 1
		if left == 0:
			break

static func _sting(bee: Node2D, target, value: int) -> void:
	if is_instance_valid(target) and target.get("is_respawning") != true:
		ElementalReactions.apply_attack(target, [Elements.WIND],value)
		SkillVisuals.burst(bee.get_parent(),bee.global_position,Color("ffbb3c"),24)
	bee.queue_free()

static func nova(user, item: String, value: float) -> void:
	var copies: int = user.item_count(item)
	if copies == 0:
		return
	var is_ice := item == "mirror"
	var radius := 120.0 if is_ice else 172.0
	var color := Color("b085ff") if is_ice else Color("ff4976")
	SkillVisuals.ring(user.get_parent(), user.global_position, color, radius)
	var network = user.get_node_or_null("/root/NetworkManager")
	if network and network.is_client():
		return
	for target in user.get_tree().get_nodes_in_group("enemy"):
		if target.get("is_respawning") != true and target.global_position.distance_to(user.global_position) <= radius:
			ElementalReactions.apply_attack(target, [Elements.ICE] if is_ice else [], roundi(value * copies), [], user)
			SkillVisuals.burst(user.get_parent(), target.global_position, color, 22)

