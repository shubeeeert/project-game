extends "res://tests/framework/test_case.gd"

## Бесконечный режим: этажи 4+ используют настройки `endless` (60 комнат),
## получают врагов и босса из контентных пулов 1-3 этажей, а сокровищницы
## остаются полноценными: 3-4 комнаты по 2-3 предмета.

const Fixtures = preload("res://tests/framework/fixtures.gd")
const GenerationConfig = preload("res://scripts/generation/core/generation_config.gd")
const Types = preload("res://scripts/generation/core/generation_types.gd")

const SEEDS: Array = [0, 7, 42]

func run() -> void:
	var config := Fixtures.config()
	for floor_index in [4, 5]:
		var tuning := GenerationConfig.get_floor_tuning(config, floor_index)
		assert_eq(int(tuning.get("min_rooms", 0)), 60, "endless tuning must request 60 rooms")
		assert_eq(int(tuning.get("max_rooms", 0)), 60, "endless tuning must request 60 rooms")
	var generator := Fixtures.generator(config)
	for seed_value in SEEDS:
		_validate_endless_floor(generator, int(seed_value), 4)
	# Этаж 5 тоже бесконечный и не должен упираться в контентные пулы.
	_validate_endless_floor(generator, 0, 5)

func _validate_endless_floor(generator: RefCounted, seed_value: int, floor_index: int) -> void:
	var floor_data: Dictionary = Fixtures.generate(generator, seed_value, floor_index)
	var label := "seed=%d floor=%d" % [seed_value, floor_index]
	var metadata: Dictionary = floor_data.get("metadata", {})
	assert_false(bool(metadata.get("fallback", false)), "%s must not use fallback" % label)
	assert_eq(String(metadata.get("validator_status", "")), "PASS", "%s must pass validation" % label)
	var rooms: Dictionary = floor_data.get("rooms", {})
	assert_eq(rooms.size(), 60, "%s must contain exactly 60 rooms" % label)

	var treasures := 0
	var enemies := 0
	var boss_count := 0
	for room_id in rooms:
		var room: Dictionary = rooms[room_id]
		var room_type := String(room.get("type", "NORMAL"))
		if room_type == "TREASURE":
			treasures += 1
			var loot: Array = room.get("items", [])
			assert_ge(float(loot.size()), 2.0, "%s/%s: treasure must contain 2-3 items" % [label, room_id])
			assert_le(float(loot.size()), 3.0, "%s/%s: treasure must contain 2-3 items" % [label, room_id])
			for entry in loot:
				assert_eq(String(entry.get("kind", "")), "pickup", "%s/%s: treasure loot must be a direct pickup" % [label, room_id])
		for entity in room.get("entities", []):
			var kind := String(entity.get("kind", ""))
			if kind == "boss":
				boss_count += 1
			elif kind in [
				"enemy", "elite", "fast", "normal", "shooting", "jumping", "chaotic", "miniboss",
				"bomber", "healer", "charger", "summoner", "spinner",
				"capacitor_enemy", "resistor_enemy", "diode_enemy", "transistor_enemy", "overclock_enemy",
				"cursor_enemy", "popup_enemy", "folder_enemy", "antivirus_enemy", "trojan_enemy"
			]:
				enemies += 1
	assert_ge(float(treasures), 3.0, "%s must contain 3-4 TREASURE rooms" % label)
	assert_le(float(treasures), 4.0, "%s must contain 3-4 TREASURE rooms" % label)
	assert_eq(boss_count, 1, "%s must contain exactly one boss" % label)
	assert_gt(float(enemies), 0.0, "%s must contain enemies from the shared pools" % label)
