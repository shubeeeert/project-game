extends "res://tests/framework/test_case.gd"

## Боссы по этажам: сцены, общий контактный урон, контракты атак boss2 и
## boss3, самонаводящаяся сфера, лазеры, падающие микросхемы и прыжки.

const Boss2Script = preload("res://scripts/boss2.gd")
const Boss3Script = preload("res://scripts/boss3.gd")
const OrbScript = preload("res://scripts/boss_orb.gd")
const LaserScript = preload("res://scripts/boss_laser.gd")
const DebrisScript = preload("res://scripts/boss_debris.gd")

const BOSS_SCENES: Dictionary = {
	1: "res://scenes/enemies/Boss1.tscn",
	2: "res://scenes/enemies/Boss2.tscn",
	3: "res://scenes/enemies/Boss3.tscn",
}

func run() -> void:
	_test_scenes()
	_test_floor_mapping()
	_test_attack_contract()
	_test_boss3_attack_contract()
	_test_orb_steering()
	_test_vanish_target_is_far()
	_test_boss3_roar_spawns_debris()
	_test_boss3_laser_volley()
	_test_boss3_jump_sequence()
	_test_boss3_laser_bounce()
	_test_boss3_debris_fall()

func _test_scenes() -> void:
	for floor_index in BOSS_SCENES:
		var path := String(BOSS_SCENES[floor_index])
		var scene: PackedScene = load(path)
		assert_true(scene != null, "boss scene for floor %d must load" % floor_index)
		if scene == null:
			continue
		var boss = scene.instantiate()
		assert_eq(int(boss.contact_damage), 25, "boss %d contact damage must be 25" % floor_index)
		var health = boss.get_node_or_null("HealthComponent")
		assert_true(health != null and int(health.max_health) == 700,
			"boss %d must have 700 HP" % floor_index)
		var sprite := boss.get_node_or_null("Sprite2D") as Sprite2D
		assert_true(sprite != null and sprite.texture != null,
			"boss %d must have a sprite" % floor_index)
		if sprite != null and sprite.texture != null:
			assert_true(String(sprite.texture.resource_path).ends_with("boss%d.png" % floor_index),
				"boss %d must use its own sprite" % floor_index)
		assert_true(boss.get_node_or_null("HurtboxComponent") != null,
			"boss %d must have a hurtbox" % floor_index)
		assert_true(boss.get_node_or_null("ContactHitbox") != null,
			"boss %d must have a contact hitbox" % floor_index)
		assert_true(boss.get_node_or_null("BodyShape") != null,
			"boss %d must have a body shape" % floor_index)
		boss.free()

func _test_floor_mapping() -> void:
	var room_scene: PackedScene = load("res://scenes/rooms/room_boss.tscn")
	var room = room_scene.instantiate()
	for floor_index in [1, 2, 3]:
		var scene: PackedScene = room.boss_scene_for_floor(floor_index)
		assert_true(scene != null, "room must resolve a boss scene for floor %d" % floor_index)
		if scene != null:
			assert_eq(scene.resource_path, String(BOSS_SCENES[floor_index]),
				"floor %d must use its own boss scene" % floor_index)
	assert_eq(room.boss_scene_for_floor(4).resource_path, String(BOSS_SCENES[3]),
		"floors above 3 must reuse boss3 as a placeholder")
	assert_false(room.enemy_scenes.has("boss"),
		"boss must be selected by floor, not through the regular enemy registry")
	room.free()

func _test_attack_contract() -> void:
	assert_true(is_equal_approx(
		Boss2Script.VANISH_OUT_TIME + Boss2Script.VANISH_HIDDEN_TIME + Boss2Script.VANISH_IN_TIME,
		Boss2Script.VANISH_DURATION),
		"vanish-out + hidden + vanish-in must take exactly 2 seconds")
	assert_eq(int(Boss2Script.ORB_COUNT), 3, "boss2 must fire three orbs")
	assert_eq(int(Boss2Script.ORB_DAMAGE), 20, "boss2 orb base damage must be 20")
	assert_true(is_equal_approx(float(Boss2Script.SPIN_WINDUP_TIME), 2.0),
		"boss2 spinner windup must take 2 seconds")
	assert_true(is_equal_approx(float(Boss2Script.SPIN_FLIGHT_DURATION), 6.0),
		"boss2 spinner flight must last 6 seconds")
	assert_true(is_equal_approx(float(Boss2Script.SPIN_SPEED), 320.0),
		"boss2 spinner speed must be 5 cells (320 px/s)")
	assert_eq(int(Boss2Script.SUMMON_MIN), 1, "boss2 must summon at least one enemy")
	assert_eq(int(Boss2Script.SUMMON_MAX), 2, "boss2 must summon at most two enemies")

func _test_boss3_attack_contract() -> void:
	assert_true(is_equal_approx(float(Boss3Script.ROAR_DURATION), 5.0),
		"boss3 roar must last 5 seconds")
	assert_eq(int(Boss3Script.ROAR_DEBRIS_DAMAGE), 20, "boss3 debris base damage must be 20")
	assert_eq(int(Boss3Script.LASER_SHOTS), 3, "boss3 must fire three lasers")
	assert_eq(int(Boss3Script.LASER_DAMAGE), 30, "boss3 laser base damage must be 30")
	assert_eq(int(Boss3Script.LASER_RANGE_CELLS), 15, "boss3 lasers must travel 15 cells")
	assert_eq(int(Boss3Script.JUMP_COUNT_MIN), 5, "boss3 must jump at least five times")
	assert_eq(int(Boss3Script.JUMP_COUNT_MAX), 7, "boss3 must jump at most seven times")
	assert_eq(int(Boss3Script.JUMP_LASERS), 4, "boss3 must release four lasers per landing")
	assert_eq(int(Boss3Script.JUMP_LASER_DAMAGE), 30, "boss3 jump lasers must deal 30 base damage")
	var probe = Boss3Script.new()
	var shared = probe.get_script().get_base_script()
	assert_eq(shared.resource_path,"res://scripts/boss_base.gd","boss3 must not inherit another boss's attacks")
	assert_eq(shared.get_base_script().resource_path,"res://scripts/enemy.gd","all bosses retain enemy combat")
	assert_true(probe.has_method("_fire_jump_lasers") and not shared.has_method("_fire_jump_lasers"),"boss3 owns its landing pattern")
	probe.free()

func _test_orb_steering() -> void:
	var root := (Engine.get_main_loop() as SceneTree).root
	var player := Node2D.new()
	player.add_to_group("player")
	root.add_child(player)
	player.global_position = Vector2(0.0, 200.0)

	var orb = OrbScript.new()
	root.add_child(orb)
	orb.global_position = Vector2.ZERO
	orb.homing_target = player
	orb.setup(Vector2.RIGHT, 260.0, 20, Color.WHITE, 10.0)
	assert_eq(int(orb.damage), 20, "orb must carry its contact damage")
	assert_eq(int(orb.collision_layer), 32, "orb must live on the bullet layer")
	assert_true((int(orb.collision_mask) & 128) != 0, "orb must collide with room walls")
	assert_true((int(orb.collision_mask) & 16) != 0, "orb must collide with obstacles")
	var before := absf(orb.velocity.angle_to(Vector2.DOWN))
	var speed_before: float = orb.velocity.length()
	orb._physics_process(0.1)
	var after := absf(orb.velocity.angle_to(Vector2.DOWN))
	assert_lt(after, before, "orb must steer toward the player")
	assert_lt(orb.velocity.length(), speed_before, "orb must slow slightly while turning")
	orb.free()
	player.free()

func _test_vanish_target_is_far() -> void:
	var root := (Engine.get_main_loop() as SceneTree).root
	var room_scene: PackedScene = load("res://scenes/rooms/room_boss.tscn")
	var room = room_scene.instantiate()
	root.add_child(room)
	var player := Node2D.new()
	player.add_to_group("player")
	room.add_child(player)
	player.global_position = Vector2.ZERO
	var boss = load(BOSS_SCENES[2]).instantiate()
	room.add_child(boss)
	boss.global_position = Vector2.ZERO
	var target: Vector2 = boss._pick_vanish_target()
	assert_gt(target.distance_to(player.global_position), 256.0,
		"vanish target must be far from the player")
	assert_le(absf(target.x), RoomGrid.ROOM_WIDTH * 0.5, "vanish target must stay inside the room")
	assert_le(absf(target.y), RoomGrid.ROOM_HEIGHT * 0.5, "vanish target must stay inside the room")
	room.free()

func _test_boss3_roar_spawns_debris() -> void:
	var arena := _make_boss3_arena()
	var room: Node2D = arena[0]
	var boss = arena[2]
	boss._start_roar()
	for i in range(260):
		_tick_boss3(boss, 0.02)
		if int(boss._state) == 0:
			break
	assert_eq(int(boss._state), 0, "boss3 roar must finish and return to cooldown")
	assert_gt(float(boss.debris_spawned), 0.0, "boss3 roar must drop debris")
	assert_gt(float(_count_script(room, DebrisScript)), 0.0,
		"boss3 roar must add debris nodes to the room")
	room.free()

func _test_boss3_laser_volley() -> void:
	var arena := _make_boss3_arena()
	var room: Node2D = arena[0]
	var boss = arena[2]
	boss._start_lasers()
	for i in range(220):
		_tick_boss3(boss, 0.02)
		if int(boss._state) == 0:
			break
	assert_eq(int(boss._state), 0, "boss3 laser attack must return to cooldown")
	assert_eq(int(boss.lasers_fired), 3, "boss3 must fire exactly three lasers")
	assert_eq(_count_script(room, LaserScript), 3,
		"boss3 must add three laser nodes to the room")
	room.free()

func _test_boss3_jump_sequence() -> void:
	var arena := _make_boss3_arena()
	var room: Node2D = arena[0]
	var boss = arena[2]
	boss._start_jump_sequence()
	for i in range(1000):
		_tick_boss3(boss, 0.02)
		if int(boss._state) == 0:
			break
	assert_eq(int(boss._state), 0, "boss3 jump sequence must return to cooldown")
	assert_ge(float(boss.jumps_done), 5.0, "boss3 must jump at least five times")
	assert_le(float(boss.jumps_done), 7.0, "boss3 must jump at most seven times")
	assert_eq(int(boss.lasers_fired), int(boss.jumps_done) * 4,
		"boss3 must release four lasers after every landing")
	assert_eq(_count_script(room, LaserScript), int(boss.jumps_done) * 4,
		"every jump landing must add four laser nodes")
	room.free()

func _test_boss3_laser_bounce() -> void:
	var root := (Engine.get_main_loop() as SceneTree).root
	var room := Node2D.new()
	room.global_position = Vector2(10000.0, 10000.0)
	root.add_child(room)
	var laser = LaserScript.new()
	room.add_child(laser)
	laser.position = Vector2.ZERO
	laser.setup(Vector2.RIGHT, 30, Color.WHITE, 15.0)
	assert_eq(int(laser.damage), 30, "boss3 laser must carry its contact damage")
	assert_eq(int(laser.collision_layer), 32, "boss3 laser must live on the bullet layer")
	assert_true((int(laser.collision_mask) & 2) != 0, "boss3 laser must hit the player hurtbox")
	assert_true(is_equal_approx(float(laser._distance_left), 15.0 * 64.0),
		"boss3 laser must start with a 15-cell range")
	assert_true(is_equal_approx(laser.velocity.length(), 820.0),
		"boss3 laser must fly at its configured speed")
	laser._apply_bounce(Vector2.LEFT)
	assert_lt(laser.velocity.x, 0.0, "boss3 laser must reflect off a wall")
	assert_gt(float(laser._bounces), 0.0, "boss3 laser must count its bounces")
	room.free()

func _test_boss3_debris_fall() -> void:
	var root := (Engine.get_main_loop() as SceneTree).root
	var room := Node2D.new()
	root.add_child(room)
	var debris = DebrisScript.new()
	debris.setup(100.0, 20, 0.2)
	room.add_child(debris)
	assert_eq(int(debris.damage), 20, "boss3 debris must deal 20 base damage")
	assert_eq(int(debris.collision_layer), 32, "boss3 debris must live on the bullet layer")
	assert_true((int(debris.collision_mask) & 2) != 0, "boss3 debris must hit the player hurtbox")
	assert_true((int(debris.collision_mask) & 16) != 0, "boss3 debris must stop at obstacles")
	assert_true((int(debris.collision_mask) & 128) != 0, "boss3 debris must stop at room walls")
	var start_y: float = debris.position.y
	debris._physics_process(0.1)
	assert_true(is_equal_approx(debris.position.y, start_y),
		"boss3 debris must wait during the warning")
	debris._physics_process(0.15)
	assert_true(debris._falling, "boss3 debris must start falling after the warning")
	var fall_y: float = debris.position.y
	debris._physics_process(0.1)
	assert_gt(debris.position.y, fall_y, "boss3 debris must fall downward")
	room.free()

func _make_boss3_arena() -> Array:
	var root := (Engine.get_main_loop() as SceneTree).root
	var room := Node2D.new()
	root.add_child(room)
	var player := Node2D.new()
	player.add_to_group("player")
	room.add_child(player)
	player.global_position = Vector2(320.0, 0.0)
	var boss = load(BOSS_SCENES[3]).instantiate()
	room.add_child(boss)
	boss.global_position = Vector2.ZERO
	# В тестовом SceneTree узлы не успевают получить _ready() до запуска
	# проверок, поэтому инициализируем визуальные поля вручную.
	boss.sprite = boss.get_node("%Sprite2D")
	boss._base_scale = boss.sprite.scale
	boss._base_sprite_pos = boss.sprite.position
	boss._base_sprite_rotation = boss.sprite.rotation
	boss._base_collision_mask = 152
	return [room, player, boss]

## Прогоняет состояние boss3 без _physics_process: в тестовом SceneTree
## ещё нет физического пространства, а логика атак от него не зависит.
func _tick_boss3(boss, delta: float) -> void:
	match int(boss._state):
		0:
			boss._process_cooldown(delta)
		1:
			boss._process_roar(delta)
		2:
			boss._process_lasers(delta)
		3:
			boss._process_jump_prep(delta)
		4:
			boss._process_jump_air(delta)
		5:
			boss._process_jump_pause(delta)

func _count_script(parent: Node, script: Script) -> int:
	var count := 0
	for child in parent.get_children():
		if child.get_script() == script:
			count += 1
	return count
