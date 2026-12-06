extends "res://tests/framework/test_case.gd"

## Характеристики игрока и предметы: базовые значения, складывание дубликатов,
## спрайты предметов и набор допустимых типов комнат. Интеграция молнии/поджога
## проверяется в game_smoke (там дерево сцены уже запущено).
## Тест не зависит от autoload: игрок моделируется лёгким MockPlayer.

const Fixtures = preload("res://tests/framework/fixtures.gd")
const Types = preload("res://scripts/generation/core/generation_types.gd")

class MockPlayer extends Node2D:
	var stats: PlayerStats = null
	var items: Dictionary = {}

	func _init() -> void:
		stats = PlayerStats.new()
		stats.name = "PlayerStats"
		add_child(stats)
		var health := HealthComponent.new()
		health.name = "HealthComponent"
		add_child(health)


class MockEnemy extends Node2D:
	var effect_damage: int = 0

	func take_effect_damage(amount: int) -> void:
		effect_damage += amount


func run() -> void:
	_test_base_stats()
	_test_item_stacking()
	_test_item_effect_chances()
	_test_descriptions_match_balance()
	_test_nunchaku()
	_test_item_sprites()
	_test_random_item()
	_test_allowed_room_types()


func _test_base_stats() -> void:
	var stats := PlayerStats.new()
	assert_eq(stats.damage, 10.0, "base damage must be 10.00")
	assert_eq(stats.attack_speed, 1.0, "base attack speed must be 1.00")
	assert_eq(stats.move_speed, 1.0, "base move speed must be 1.00")
	assert_eq(stats.attack_range, 1.0, "base attack range must be 1.00 of a cell")
	stats.free()


func _test_item_stacking() -> void:
	var player := MockPlayer.new()
	# Геймпад: скорость передвижения складывается.
	Items.apply(player, "gamepad")
	Items.apply(player, "gamepad")
	assert_lt(absf(player.stats.move_speed - 1.2), 0.0001, "two gamepads must give move speed 1.20")
	# Огонь!: урон складывается.
	Items.apply(player, "fire")
	Items.apply(player, "fire")
	assert_eq(player.stats.damage, 20.0, "two Fire! items must give damage 20.00")
	# Яблоко Содома: макс. здоровье складывается, текущее здоровье не лечит.
	var health = player.get_node("HealthComponent")
	health.current_health = health.max_health
	var base_max: int = health.max_health
	Items.apply(player, "sodom_apple")
	Items.apply(player, "sodom_apple")
	assert_eq(health.max_health, base_max + 240, "two apples must add 240 max health")
	assert_eq(health.current_health, base_max, "apples must not heal immediately")
	# Гитара, Интерлюдия и Нунчаки не меняют характеристики напрямую.
	Items.apply(player, "electric_guitar")
	Items.apply(player, "interlude")
	Items.apply(player, "nunchaku")
	Items.apply(player, "nunchaku")
	assert_eq(player.stats.damage, 20.0, "guitar/interlude/nunchaku must not change damage")
	assert_eq(int(player.items.get("nunchaku", 0)), 0, "Items.apply must not touch the item counter")
	player.free()


## Шансы предметов растут с копиями и ограничены 100%; «Интерлюдия» даёт
## по одному случайному эффекту за копию.
func _test_item_effect_chances() -> void:
	assert_eq(CombatEffects.sodom_apple_chance(0), 0.0, "zero apples must have zero chance")
	assert_eq(CombatEffects.sodom_apple_chance(1), 0.2, "one apple must have 20% chance")
	assert_eq(CombatEffects.sodom_apple_chance(2), 0.4, "two apples must have 40% chance")
	assert_eq(CombatEffects.sodom_apple_chance(5), 1.0, "apple chance must cap at 100%")
	assert_eq(CombatEffects.fire_ignite_chance(1), 0.25, "one Fire! must have 25% ignite chance")
	assert_eq(CombatEffects.fire_ignite_chance(2), 0.5, "two Fire! must have 50% ignite chance")
	assert_eq(CombatEffects.fire_ignite_chance(4), 1.0, "Fire! chance must cap at 100%")
	assert_eq(CombatEffects.guitar_chain_chance(1), 0.05, "one guitar must have 5% lightning chance")
	assert_eq(CombatEffects.guitar_chain_chance(20), 1.0, "guitar chance must cap at 100%")
	assert_eq(CombatEffects.interlude_chance(1), 0.25, "one Interlude must have 25% chance")
	assert_eq(CombatEffects.interlude_chance(2), 0.5, "two Interludes must have 50% chance")
	assert_eq(CombatEffects.interlude_effect_count(0), 0, "zero Interludes must give no effects")
	assert_eq(CombatEffects.interlude_effect_count(1), 1, "one Interlude must give one effect")
	assert_eq(CombatEffects.interlude_effect_count(3), 3, "three Interludes must give three effects")


func _test_descriptions_match_balance() -> void:
	var apple := Items.description("sodom_apple")
	assert_true(apple.contains("на 120"), "apple description must mention 120 max health")
	assert_true(apple.contains("шанс 20%"), "apple description must mention 20% heal chance")
	var interlude := Items.description("interlude")
	assert_true(interlude.contains("шанс 25%"), "Interlude description must mention 25% chance")
	assert_true(interlude.contains("1 случайного врага"), "Interlude must burn one enemy")
	assert_true(interlude.contains("+1 дополнительный эффект"),
		"Interlude must add one effect per copy")
	var fire := Items.description("fire")
	assert_true(fire.contains("+5 урона"), "Fire! description must mention 5 damage")
	assert_true(fire.contains("шанс 25%"), "Fire! description must mention 25% chance")


## «Нунчаки»: шанс фиксирован и не складывается, урон 50% за копию.
func _test_nunchaku() -> void:
	assert_true(Items.ITEM_IDS.has("nunchaku"), "nunchaku must be in the item registry")
	assert_eq(Items.display_name("nunchaku"), "Нунчаки", "nunchaku must have a Russian name")
	assert_eq(CombatEffects.nunchaku_chance(0), 0.0, "zero nunchaku must have zero chance")
	assert_eq(CombatEffects.nunchaku_chance(1), 0.25, "one nunchaku must have 25% chance")
	assert_eq(CombatEffects.nunchaku_chance(2), 0.25, "nunchaku chance must not stack")
	assert_eq(CombatEffects.nunchaku_chance(4), 0.25, "nunchaku chance must not stack")
	assert_eq(CombatEffects.nunchaku_chance(8), 0.25, "nunchaku chance must not stack")
	assert_eq(CombatEffects.nunchaku_extra_damage(10.0, 0), 0.0, "zero nunchaku must add no damage")
	assert_eq(CombatEffects.nunchaku_extra_damage(10.0, 1), 5.0, "one nunchaku must add 50% damage")
	assert_eq(CombatEffects.nunchaku_extra_damage(10.0, 2), 10.0, "two nunchaku must add 100% damage")
	assert_eq(CombatEffects.nunchaku_extra_damage(10.0, 4), 20.0, "four nunchaku must add 200% damage")
	var enemy := MockEnemy.new()
	var rng := RandomNumberGenerator.new()
	var proc_seed := 0
	for seed_value in range(1, 100):
		rng.seed = seed_value
		if rng.randf() < CombatEffects.nunchaku_chance(1):
			proc_seed = seed_value
			break
	assert_gt(float(proc_seed), 0.0, "test must find a seed that triggers nunchaku")
	assert_false(CombatEffects.try_nunchaku(enemy, 10.0, 0, rng), "zero nunchaku must never trigger")
	assert_eq(enemy.effect_damage, 0, "failed nunchaku proc must not damage the enemy")
	rng.seed = proc_seed
	assert_true(CombatEffects.try_nunchaku(enemy, 10.0, 4, rng), "four nunchaku must trigger on a successful roll")
	assert_eq(enemy.effect_damage, 20, "four nunchaku must deal 200% extra damage")
	enemy.free()


func _test_item_sprites() -> void:
	var textures: Array = []
	for item_id in Items.ITEM_IDS:
		var texture := ItemSprites.texture_for(item_id)
		assert_true(texture != null, "item %s must have a sprite" % item_id)
		assert_eq(texture.get_width(), 32, "item sprite must be 32px wide")
		var again := ItemSprites.texture_for(item_id)
		assert_true(texture == again, "item sprite must be stable for the same id")
		textures.append(texture)
	for i in range(textures.size()):
		for j in range(i + 1, textures.size()):
			assert_true(textures[i] != textures[j], "different items must have different sprites")


func _test_random_item() -> void:
	for i in range(50):
		var item_id := Items.random_item_id()
		assert_true(Items.ITEM_IDS.has(item_id), "random item must come from the registry")


func _test_allowed_room_types() -> void:
	var generator := Fixtures.generator()
	for floor_index in [1, 2, 3]:
		for seed_value in range(30):
			var floor_data: Dictionary = Fixtures.generate(generator, seed_value, floor_index)
			for room_id in floor_data.get("rooms", {}):
				var room_type := String(floor_data["rooms"][room_id].get("type", ""))
				assert_true(Types.ROOM_TYPES.has(room_type),
					"seed=%d floor=%d room=%s: unsupported room type %s" % [seed_value, floor_index, room_id, room_type])
