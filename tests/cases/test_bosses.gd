extends "res://tests/framework/test_case.gd"

## Боссы по этажам: сцены, общий контактный урон, контракт атак boss2,
## самонаводящаяся сфера и выбор дальней точки для растворения.

const Boss1Script = preload("res://scripts/boss1.gd")
const Boss2Script = preload("res://scripts/boss2.gd")
const Boss3Script = preload("res://scripts/boss3.gd")
const OrbScript = preload("res://scripts/boss_orb.gd")

const BOSS_SCENES: Dictionary = {
	1: "res://scenes/enemies/Boss1.tscn",
	2: "res://scenes/enemies/Boss2.tscn",
	3: "res://scenes/enemies/Boss3.tscn",
}

func run() -> void:
	_test_scenes()
	_test_floor_mapping()
	_test_attack_contract()
	_test_orb_steering()
	_test_vanish_target_is_far()
	_test_boss3_is_placeholder()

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
		assert_true(health != null and int(health.max_health) == 500,
			"boss %d must have 500 HP" % floor_index)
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

func _test_boss3_is_placeholder() -> void:
	var boss3 = Boss3Script.new()
	var boss2 = Boss2Script.new()
	assert_eq(boss3.get_script().get_base_script(), Boss1Script,
		"boss3 must reuse boss1 behaviour until its own attacks are added")
	assert_eq(boss2.get_script().get_base_script().resource_path, "res://scripts/enemy.gd",
		"boss2 must extend the standard enemy")
	boss3.free()
	boss2.free()
