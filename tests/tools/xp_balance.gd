extends SceneTree

const F = preload("res://tests/framework/fixtures.gd")
const Adapter = preload("res://scripts/generation/engine/room_payload_adapter.gd")
const X = preload("res://scripts/xp_component.gd")

# Sample combat encounters, without routing, loot or travel time.
func _initialize() -> void:
	var gen := F.generator()
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var results := [[], [], []]
	for i in 10:
		var floors := []
		for f in [1,2,3]:
			var rooms := []
			for room in Adapter.to_map_payload(F.generate(gen, 100+i, f)).rooms.values():
				if room.domain_type == "BOSS" or room.enemies.is_empty():
					continue
				var base := X.clear_base(room.shape == "big", false)
				for enemy in room.enemies:
					base += X.enemy_base(String(enemy.type).to_pascal_case()+"Enemy", false, false)
				rooms.append(base)
			floors.append(rooms)
		for trial in 100:
			var xp := X.new()
			var minutes := 0.0
			var coverage := rng.randf_range(0.55, 1.0)
			var speed := rng.randf_range(0.25, 0.85)
			for index in 3:
				for base in floors[index]:
					if rng.randf() > coverage:
						continue
					minutes += speed
					var bonus := 2.0 if rng.randf() < 0.35 else 0.0
					xp.add_xp(X.scaled_xp_for(base + bonus, minutes + 5 * index), true)
				minutes += 2 * speed
				var perfect := rng.randf() < 0.1
				var boss := X.enemy_base("Boss%d" % (index+1), false, perfect)
				xp.add_xp(X.scaled_xp_for(boss + X.clear_base(false, perfect), minutes + 5 * index), true)
				results[index].append(xp.current_level)
			xp.free()
	for levels in results:
		levels.sort()
		print("After boss n=", levels.size(), " p10/50/90 ", [levels[100],levels[500],levels[900]])
	quit()

