extends "res://tests/framework/test_case.gd"

## Проверка контента Этажа 2 («Материнская плата») и Этажа 3 («Рабочий стол»):
##   - все 10 новых врагов загружаются, имеют 6-кадровую анимацию и связанные компоненты;
##   - все 4 эксклюзивных препятствия загружаются с корректной физикой;
##   - строгая эксклюзивность препятствий и врагов по этажам;
##   - тематические биомы и распределение форм комнат ИИ-моделями.

const Fixtures = preload("res://tests/framework/fixtures.gd")
const RoomPayloadAdapter = preload("res://scripts/generation/engine/room_payload_adapter.gd")

const FLOOR2_ENEMIES: Array = [
	"capacitor_enemy", "resistor_enemy", "diode_enemy", "transistor_enemy", "overclock_enemy"
]
const FLOOR3_ENEMIES: Array = [
	"cursor_enemy", "popup_enemy", "folder_enemy", "antivirus_enemy", "trojan_enemy"
]
const FLOOR2_OBSTACLES: Array = ["capacitor", "bus_conduit"]
const FLOOR3_OBSTACLES: Array = ["firewall", "glitch_tile"]

const ENEMY_SCENES: Dictionary = {
	"capacitor_enemy": "res://scenes/enemies/CapacitorEnemy.tscn",
	"resistor_enemy": "res://scenes/enemies/ResistorEnemy.tscn",
	"diode_enemy": "res://scenes/enemies/DiodeEnemy.tscn",
	"transistor_enemy": "res://scenes/enemies/TransistorEnemy.tscn",
	"overclock_enemy": "res://scenes/enemies/OverclockEnemy.tscn",
	"cursor_enemy": "res://scenes/enemies/CursorEnemy.tscn",
	"popup_enemy": "res://scenes/enemies/PopupEnemy.tscn",
	"folder_enemy": "res://scenes/enemies/FolderEnemy.tscn",
	"antivirus_enemy": "res://scenes/enemies/AntivirusEnemy.tscn",
	"trojan_enemy": "res://scenes/enemies/TrojanEnemy.tscn",
}

const OBSTACLE_SCENES: Dictionary = {
	"capacitor": {"path": "res://scenes/obstacles/capacitor.tscn", "solid": true},
	"bus_conduit": {"path": "res://scenes/obstacles/bus_conduit.tscn", "solid": false},
	"firewall": {"path": "res://scenes/obstacles/firewall.tscn", "solid": true},
	"glitch_tile": {"path": "res://scenes/obstacles/glitch_tile.tscn", "solid": false},
}


func run() -> void:
	_test_enemy_scenes_and_behaviors()
	_test_obstacle_scenes()
	_test_floor_exclusivity_and_themes()


func _test_enemy_scenes_and_behaviors() -> void:
	for kind in ENEMY_SCENES:
		var ps: PackedScene = load(String(ENEMY_SCENES[kind]))
		assert_true(ps != null, "enemy scene must load: %s" % kind)
		if ps == null:
			continue
		var enemy := ps.instantiate()
		assert_true(enemy != null, "enemy must instantiate: %s" % kind)
		var sp := enemy.get_node_or_null("Sprite2D") as Sprite2D
		assert_true(sp != null and sp.texture != null, "%s must have Sprite2D texture" % kind)
		assert_eq(sp.hframes if sp != null else 0, 6, "%s must use 6-frame sprite sheet" % kind)
		var ap := enemy.get_node_or_null("SpriteAnim") as AnimationPlayer
		assert_true(ap != null and ap.has_animation(&"move"), "%s must have move AnimationPlayer" % kind)
		var hc := enemy.get_node_or_null("HealthComponent")
		var hb := enemy.get_node_or_null("HurtboxComponent")
		var bar := enemy.get_node_or_null("HealthBar")
		assert_true(hc != null, "%s must have HealthComponent" % kind)
		assert_true(hb != null and hb.get("health_component") == hc, "%s Hurtbox must link to HealthComponent" % kind)
		assert_true(bar != null and bar.get("health_component") == hc, "%s HealthBar must link to HealthComponent" % kind)
		enemy.free()

	# Проверка уникального ускорения OverclockEnemy при низком HP
	var oc_scene: PackedScene = load(String(ENEMY_SCENES["overclock_enemy"]))
	var oc := oc_scene.instantiate()
	oc.health = oc.get_node("HealthComponent")
	oc.health.max_health = 120
	oc.health.current_health = 120
	var full_speed: float = oc.current_move_speed()
	oc.health.current_health = 12
	var low_speed: float = oc.current_move_speed()
	assert_gt(low_speed, full_speed * 1.6, "OverclockEnemy must accelerate sharply at low HP")
	oc.free()


func _test_obstacle_scenes() -> void:
	for otype in OBSTACLE_SCENES:
		var spec: Dictionary = OBSTACLE_SCENES[otype]
		var ps: PackedScene = load(String(spec["path"]))
		assert_true(ps != null, "obstacle scene must load: %s" % otype)
		if ps == null:
			continue
		var obs := ps.instantiate()
		assert_eq(String(obs.get("obstacle_type")), otype, "obstacle_type must match %s" % otype)
		assert_eq(bool(obs.get("solid")), bool(spec["solid"]), "%s solid flag must match" % otype)
		var sp := obs.get_node_or_null("Sprite2D") as Sprite2D
		assert_true(sp != null and sp.texture != null, "%s must have Sprite2D texture" % otype)
		assert_eq(sp.hframes if sp != null else 0, 4, "%s must use 4-frame sprite sheet" % otype)
		if not bool(spec["solid"]):
			assert_true(obs.get_node_or_null("DamageArea") != null, "passable hazard %s must have DamageArea" % otype)
		obs.free()


func _test_floor_exclusivity_and_themes() -> void:
	var generator := Fixtures.generator()
	var seen_f2_enemies: Dictionary = {}
	var seen_f3_enemies: Dictionary = {}
	var seen_f2_obs: Dictionary = {}
	var seen_f3_obs: Dictionary = {}
	var f2_long := 0
	var f3_big := 0
	var f1_big := 0

	for seed_val in [1, 7, 42, 99, 256]:
		for floor_index in [1, 2, 3]:
			var floor_data := Fixtures.generate(generator, int(seed_val), int(floor_index))
			var expected_biome := "basement" if floor_index == 1 else ("motherboard" if floor_index == 2 else "desktop")
			assert_eq(String(floor_data.get("biome_id", "")), expected_biome,
				"floor %d must resolve biome_id=%s" % [floor_index, expected_biome])
			var payload := RoomPayloadAdapter.to_map_payload(floor_data)
			var rooms: Dictionary = payload.get("rooms", {})
			for pos in rooms:
				var r: Dictionary = rooms[pos]
				assert_eq(String(r.get("biome_id", "")), expected_biome,
					"room payload on floor %d must expose biome_id=%s" % [floor_index, expected_biome])
				var sh := String(r.get("shape", "normal"))
				if floor_index == 1 and sh == "big":
					f1_big += 1
				elif floor_index == 2 and sh == "long":
					f2_long += 1
				elif floor_index == 3 and sh == "big":
					f3_big += 1

				for obs in r.get("obstacles", []):
					var otype := String(obs.get("type", ""))
					if floor_index == 1:
						assert_false(FLOOR2_OBSTACLES.has(otype), "Floor 1 must never spawn Floor 2 obstacle %s" % otype)
						assert_false(FLOOR3_OBSTACLES.has(otype), "Floor 1 must never spawn Floor 3 obstacle %s" % otype)
					elif floor_index == 2:
						assert_false(FLOOR3_OBSTACLES.has(otype), "Floor 2 must never spawn Floor 3 obstacle %s" % otype)
						if FLOOR2_OBSTACLES.has(otype):
							seen_f2_obs[otype] = int(seen_f2_obs.get(otype, 0)) + 1
					elif floor_index == 3:
						assert_false(FLOOR2_OBSTACLES.has(otype), "Floor 3 must never spawn Floor 2 obstacle %s" % otype)
						if FLOOR3_OBSTACLES.has(otype):
							seen_f3_obs[otype] = int(seen_f3_obs.get(otype, 0)) + 1

				for e in r.get("enemies", []):
					var etype := String(e.get("type", ""))
					if floor_index == 1:
						assert_false(FLOOR2_ENEMIES.has(etype), "Floor 1 must never spawn Floor 2 enemy %s" % etype)
						assert_false(FLOOR3_ENEMIES.has(etype), "Floor 1 must never spawn Floor 3 enemy %s" % etype)
					elif floor_index == 2:
						assert_false(FLOOR3_ENEMIES.has(etype), "Floor 2 must never spawn Floor 3 enemy %s" % etype)
						if FLOOR2_ENEMIES.has(etype):
							seen_f2_enemies[etype] = int(seen_f2_enemies.get(etype, 0)) + 1
					elif floor_index == 3:
						assert_false(FLOOR2_ENEMIES.has(etype), "Floor 3 must never spawn Floor 2 enemy %s" % etype)
						if FLOOR3_ENEMIES.has(etype):
							seen_f3_enemies[etype] = int(seen_f3_enemies.get(etype, 0)) + 1

	for otype in FLOOR2_OBSTACLES:
		assert_gt(float(seen_f2_obs.get(otype, 0)), 0.0, "Floor 2 must spawn exclusive obstacle %s" % otype)
	for otype in FLOOR3_OBSTACLES:
		assert_gt(float(seen_f3_obs.get(otype, 0)), 0.0, "Floor 3 must spawn exclusive obstacle %s" % otype)
	for etype in FLOOR2_ENEMIES:
		assert_gt(float(seen_f2_enemies.get(etype, 0)), 0.0, "Floor 2 must spawn new enemy %s" % etype)
	for etype in FLOOR3_ENEMIES:
		assert_gt(float(seen_f3_enemies.get(etype, 0)), 0.0, "Floor 3 must spawn new enemy %s" % etype)

	assert_gt(float(f2_long), 5.0, "Floor 2 AI shape model must generate PCB long corridors")
	assert_gt(float(f3_big), float(f1_big), "Floor 3 AI shape model must favor big Desktop windows more than Floor 1")
