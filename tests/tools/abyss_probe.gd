extends SceneTree

const Relics := preload("res://scripts/relics.gd")

class Target extends Node2D:
	var is_respawning := false
	var damage := 0
	var stun_time := 0.0
	func take_effect_damage(value: int) -> void:
		damage += value
	func apply_stun(seconds: float) -> void:
		stun_time = seconds

var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	var rm = root.get_node("RoomManager")
	rm.next_seed = 777
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var player = current_scene.get_node("Player")
	var skills = player.get_node("SkillManager")
	var target := Target.new()
	rm.current_room.add_child(target)
	target.add_to_group("enemy")
	target.global_position = player.global_position + Vector2(50,0)
	var shot := Node2D.new()
	rm.current_room.add_child(shot)
	shot.add_to_group("enemy_bullet")
	shot.global_position = player.global_position
	for id in [&"cyclone", &"phoenix", &"permafrost", &"fault"]:
		var skill := SkillLibrary.create(id)
		skills.set_skill(0,skill)
		target.damage = 0
		player.aim_direction = Vector2.RIGHT
		skills.use_skill(0)
		skills.use_skill(0)
		check(not skill.is_ready, "cooldown " + String(id))
		await create_timer(1.20).timeout
		var expected := skill.damage_for(player)
		match id:
			&"cyclone":
				check(not is_instance_valid(shot), "cyclone must remove nearby enemy shots")
				expected = roundi(expected * 1.25)
			&"phoenix":
				expected *= 3
			&"permafrost":
				expected *= 2
			&"fault":
				check(target.stun_time > 0.5, "fault must stun")
		check(target.damage == expected, "%s hits: %d != %d" % [id, target.damage, expected])
	for item in ["loop_drive","hive","heart_pin","mirror"]:
		player.add_item(item)
	var start_cd: float = skills.get_skill(0).current_cooldown
	target.damage = 0
	for i in 4:
		Relics.on_hit(player,target,i == 2)
	check(is_equal_approx(start_cd - skills.get_skill(0).current_cooldown, 0.55), "finisher refunds time")
	await create_timer(0.30).timeout
	check(target.damage > 0,"hive hits after four strikes")
	target.damage = 0
	player.health.take_damage(7,true)
	check(target.damage == 7,"heart pin reflects damage")
	target.damage = 0
	check(player.try_dodge(Vector2.LEFT), "evade")
	check(not player.try_dodge(Vector2.RIGHT), "evade must be on cooldown")
	check(target.damage > 0, "mirror ice wave")
	await create_timer(0.28).timeout
	check(not player.is_dashing, "evade must finish")
	player.health.invincible = true
	var graph = root.get_node("MapGenerator")
	var rested := false
	for f in [1,2,3]:
		if f > 1:
			rm.load_floor(f)
		if not rested:
			for pos in graph.rooms:
				if not graph.rooms[pos].get("rest",false):
					continue
				player.health.current_health = 50
				rm.load_room(pos,"")
				check(player.health.current_health == 60 and rm.current_room.active_enemies == 0,"rest heals once")
				rm.load_room(pos,"")
				check(player.health.current_health == 60,"revisit must not heal")
				rested = true
				break
		rm.load_room(graph.boss_room_position, "left")
		await process_frame
		var boss = get_first_node_in_group("enemy")
		check(boss and not boss.second_phase(), "boss must start in phase one")
		boss.health.take_damage(ceili(boss.health.max_health * 0.5), true)
		check(boss._phase_started and boss.second_phase(), "boss phase transition")
		match f:
			1:
				boss._fire_spit()
				check(get_nodes_in_group("enemy_bullet").size() == 3, "three-way spit")
			2:
				boss._start_orbs()
				check(boss._orbs_left == 5, "five orbs")
			3:
				boss._fire_jump_lasers()
				check(boss.lasers_fired == 4 and not boss._cross_next, "orthogonal wave")
				boss._fire_jump_lasers()
				check(boss.lasers_fired == 8 and boss._cross_next, "diagonal wave")
		rm.current_room.open_doors()
		check(root.get_node("SoundManager").current_track == "floor%d" % f, "return to stage music")
	check(rested,"seed 777 must have a rest node")
	print("ABYSS checks=",checks," errors=",failures)
	await create_timer(0.3).timeout
	current_scene.get_node("UI/DeathScreen")._show_results()
	current_scene.get_node("UI/DeathScreen")._retry()
	await scene_changed
	check(graph.generation_seed == 777 and graph.floor_index == 1 and not paused, "retry same seed")
	print("RETRY final checks=",checks," errors=",failures)
	quit(0 if failures == 0 else 1)
