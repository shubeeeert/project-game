extends "res://tests/framework/test_case.gd"

## Характеристики игрока и предметы: базовые значения, складывание дубликатов,
## редкости, спрайты предметов и набор допустимых типов комнат. Интеграция
## молнии/поджога проверяется в game_smoke (там дерево сцены уже запущено).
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


## Генератор с заранее заданным броском: позволяет проверить границы редкостей.
class FixedRng extends RefCounted:
	var value: float = 0.0

	func _init(fixed_value: float) -> void:
		value = fixed_value

	func randf() -> float:
		return value

	func randi_range(_from: int, _to: int) -> int:
		return _from


func run() -> void:
	_test_base_stats()
	_test_item_stacking()
	_test_item_effect_chances()
	_test_item_rarities()
	_test_descriptions_match_balance()
	_test_nunchaku()
	_test_critical()
	_test_item_sprites()
	_test_random_item()
	_test_reference_file_order()
	_test_allowed_room_types()


func _test_base_stats() -> void:
	var stats := PlayerStats.new()
	assert_eq(stats.damage, 15.0, "base damage must be 15.00")
	assert_eq(stats.attack_speed, 1.0, "base attack speed must be 1.00")
	assert_eq(stats.move_speed, 1.0, "base move speed must be 1.00")
	assert_eq(stats.attack_range, 1.0, "base attack range must be 1.00 of a cell")
	stats.free()


func _test_item_stacking() -> void:
	var player := MockPlayer.new()
	# Геймпад: скорость передвижения и урон складываются.
	Items.apply(player, "gamepad")
	Items.apply(player, "gamepad")
	assert_lt(absf(player.stats.move_speed - 1.2), 0.0001, "two gamepads must give move speed 1.20")
	assert_eq(player.stats.damage, 25.0, "two gamepads must give +10 damage")
	# Огонь!: урон складывается.
	Items.apply(player, "fire")
	Items.apply(player, "fire")
	assert_eq(player.stats.damage, 35.0, "two Fire! items must give +10 damage")
	# Точилка и копыто: характеристики складываются.
	Items.apply(player, "sharpener")
	assert_eq(player.stats.damage, 40.0, "sharpener must give +5 damage")
	assert_lt(absf(player.stats.attack_speed - 1.2), 0.0001, "sharpener must give +0.2 attack speed")
	Items.apply(player, "hoof")
	assert_lt(absf(player.stats.move_speed - 1.5), 0.0001, "hoof must give +0.3 move speed")
	assert_lt(absf(player.stats.attack_speed - 1.6), 0.0001, "hoof must give +0.4 attack speed")
	# Яблоко Содома: макс. здоровье складывается и сразу восстанавливает столько же.
	var health = player.get_node("HealthComponent")
	health.current_health = health.max_health
	var base_max: int = health.max_health
	Items.apply(player, "sodom_apple")
	Items.apply(player, "sodom_apple")
	assert_eq(health.max_health, base_max + 240, "two apples must add 240 max health")
	assert_eq(health.current_health, base_max + 240, "apples must heal for the same amount")
	# Таблетка: +50 макс. здоровья и лечение на 50.
	var pill_base: int = health.max_health
	Items.apply(player, "pill")
	assert_eq(health.max_health, pill_base + 50, "pill must add 50 max health")
	assert_eq(health.current_health, health.max_health, "pill must heal by 50 immediately")
	# Гитара, Интерлюдия, Нунчаки, Подкова и Крит не меняют характеристики напрямую.
	var damage_before: float = player.stats.damage
	Items.apply(player, "electric_guitar")
	Items.apply(player, "interlude")
	Items.apply(player, "nunchaku")
	Items.apply(player, "nunchaku")
	Items.apply(player, "lucky_horseshoe")
	Items.apply(player, "critical_hit")
	assert_eq(player.stats.damage, damage_before, "passive items must not change damage")
	assert_eq(int(player.items.get("nunchaku", 0)), 0, "Items.apply must not touch the item counter")
	player.free()


## Шансы с пометкой «складывается» растут с копиями. Фиксированные шансы
## («Яблоко», «Огонь!», «Интерлюдия», «Нунчаки») от копий не зависят.
func _test_item_effect_chances() -> void:
	assert_eq(CombatEffects.sodom_apple_chance(0), 0.0, "zero apples must have zero chance")
	assert_eq(CombatEffects.sodom_apple_chance(1), 0.2, "one apple must have 20% chance")
	assert_eq(CombatEffects.sodom_apple_chance(2), 0.2, "apple chance must not stack")
	assert_eq(CombatEffects.sodom_apple_chance(5), 0.2, "apple chance must stay at 20%")
	assert_eq(CombatEffects.fire_ignite_chance(1), 0.25, "one Fire! must have 25% ignite chance")
	assert_eq(CombatEffects.fire_ignite_chance(2), 0.25, "Fire! chance must not stack")
	assert_eq(CombatEffects.fire_ignite_chance(4), 0.25, "Fire! chance must stay at 25%")
	assert_eq(CombatEffects.guitar_chain_chance(1), 0.05, "one guitar must have 5% lightning chance")
	assert_eq(CombatEffects.guitar_chain_chance(2), 0.1, "guitar chance must stack")
	assert_eq(CombatEffects.guitar_chain_chance(20), 1.0, "guitar chance must cap at 100%")
	assert_eq(CombatEffects.interlude_chance(1), 0.25, "one Interlude must have 25% chance")
	assert_eq(CombatEffects.interlude_chance(2), 0.25, "Interlude chance must not stack")
	assert_eq(CombatEffects.interlude_effect_count(0), 0, "zero Interludes must give no effects")
	assert_eq(CombatEffects.interlude_effect_count(1), 1, "one Interlude must give one effect")
	assert_eq(CombatEffects.interlude_effect_count(3), 3, "three Interludes must give three effects")
	assert_eq(CombatEffects.nunchaku_chance(1), 0.25, "one nunchaku must have 25% chance")
	assert_eq(CombatEffects.nunchaku_chance(4), 0.25, "nunchaku chance must not stack")


func _test_item_rarities() -> void:
	assert_eq(Items.MIN_RARITY, 1, "minimum rarity must be 1")
	assert_eq(Items.MAX_RARITY, 4, "maximum rarity must be 4")
	assert_eq(Items.rarity("gamepad"), 1, "gamepad must be rarity 1")
	assert_eq(Items.rarity("sharpener"), 1, "sharpener must be rarity 1")
	assert_eq(Items.rarity("interlude"), 2, "interlude must be rarity 2")
	assert_eq(Items.rarity("fire"), 2, "fire must be rarity 2")
	assert_eq(Items.rarity("pill"), 2, "pill must be rarity 2")
	assert_eq(Items.rarity("hoof"), 2, "hoof must be rarity 2")
	assert_eq(Items.rarity("sodom_apple"), 3, "apple must be rarity 3")
	assert_eq(Items.rarity("electric_guitar"), 3, "guitar must be rarity 3")
	assert_eq(Items.rarity("nunchaku"), 3, "nunchaku must be rarity 3")
	assert_eq(Items.rarity("lucky_horseshoe"), 4, "horseshoe must be rarity 4")
	assert_eq(Items.rarity("critical_hit"), 4, "critical hit must be rarity 4")
	assert_eq(Items.items_of_rarity(1), ["loop_drive", "gamepad", "sharpener", "battery", "iron_plate"], "rarity 1 pool mismatch")
	assert_eq(Items.items_of_rarity(2), ["hive", "mirror", "interlude", "fire", "pill", "hoof", "vampire_fang", "long_cable", "overclock_paste"],
		"rarity 2 pool mismatch")
	assert_eq(Items.items_of_rarity(3), ["heart_pin", "sodom_apple", "electric_guitar", "nunchaku", "blood_chip", "cryo_core", "surge_coil"],
		"rarity 3 pool mismatch")
	assert_eq(Items.items_of_rarity(4), ["lucky_horseshoe", "critical_hit", "quantum_heart", "vampiric_crown"],
		"rarity 4 pool mismatch")
	assert_eq(CombatEffects.flat_lifesteal_amount(2, 1), 10, "2 vampire fangs + 1 vampiric crown must heal 10 flat HP")
	assert_eq(CombatEffects.percent_lifesteal_amount(200, 2), 8, "2 blood chips at 200 max HP must heal 8 HP (4%)")

	# Цвета редкостей: серый, зелёный, фиолетовый, золотой.
	assert_eq(Items.rarity_color(1), Color(0.72, 0.74, 0.78, 1.0),
		"rarity 1 must be gray")
	assert_eq(Items.rarity_color(2), Color(0.35, 0.85, 0.40, 1.0),
		"rarity 2 must be green")
	assert_eq(Items.rarity_color(3), Color(0.77, 0.48, 1.00, 1.0),
		"rarity 3 must be purple")
	assert_eq(Items.rarity_color(4), Color(1.00, 0.80, 0.25, 1.0),
		"rarity 4 must be gold")

	# Базовые веса: 55% / 30% / 10% / 5%.
	assert_eq(Items.RARITY_WEIGHTS, [55.0, 30.0, 10.0, 5.0], "base rarity weights mismatch")
	assert_eq(Items.rarity_weights(0), [55.0, 30.0, 10.0, 5.0],
		"zero horseshoes must keep base weights")
	var boosted: Array = Items.rarity_weights(1)
	assert_eq(boosted[0], 55.0, "horseshoe must not change rarity 1 weight")
	assert_eq(boosted[1], 30.0, "horseshoe must not change rarity 2 weight")
	assert_lt(absf(float(boosted[2]) - 12.5), 0.0001, "one horseshoe must boost rarity 3 by 25%")
	assert_lt(absf(float(boosted[3]) - 6.25), 0.0001, "one horseshoe must boost rarity 4 by 25%")
	var boosted_twice: Array = Items.rarity_weights(2)
	assert_lt(absf(float(boosted_twice[2]) - 15.0), 0.0001,
		"two horseshoes must stack the rarity 3 bonus")
	assert_lt(absf(float(boosted_twice[3]) - 7.5), 0.0001,
		"two horseshoes must stack the rarity 4 bonus")

	# Границы броска: 0–54.99 → 1, 55–84.99 → 2, 85–94.99 → 3, 95–99.99 → 4.
	assert_eq(Items.roll_rarity(0, FixedRng.new(0.0)), 1, "roll 0 must give rarity 1")
	assert_eq(Items.roll_rarity(0, FixedRng.new(0.5499)), 1, "roll 54.99 must give rarity 1")
	assert_eq(Items.roll_rarity(0, FixedRng.new(0.55)), 2, "roll 55 must give rarity 2")
	assert_eq(Items.roll_rarity(0, FixedRng.new(0.8499)), 2, "roll 84.99 must give rarity 2")
	assert_eq(Items.roll_rarity(0, FixedRng.new(0.85)), 3, "roll 85 must give rarity 3")
	assert_eq(Items.roll_rarity(0, FixedRng.new(0.9499)), 3, "roll 94.99 must give rarity 3")
	assert_eq(Items.roll_rarity(0, FixedRng.new(0.95)), 4, "roll 95 must give rarity 4")
	assert_eq(Items.roll_rarity(0, FixedRng.new(0.9999)), 4, "roll 99.99 must give rarity 4")
	# Подкова сдвигает границы: 83% без неё — редкость 2, с ней — редкость 3.
	assert_eq(Items.roll_rarity(0, FixedRng.new(0.83)), 2, "83% without horseshoe must be rarity 2")
	assert_eq(Items.roll_rarity(1, FixedRng.new(0.83)), 3, "83% with horseshoe must be rarity 3")
	assert_eq(Items.random_item_id(null, FixedRng.new(0.0)), "loop_drive",
		"rarity-first roll must pick the first rarity 1 item")
	assert_eq(Items.random_item_id(null, FixedRng.new(0.99)), "lucky_horseshoe",
		"rarity-first roll must pick the first rarity 4 item")


func _test_descriptions_match_balance() -> void:
	var apple := Items.description("sodom_apple")
	assert_true(apple.contains("на 120"), "apple description must mention 120 max health")
	assert_true(apple.contains("шанс 20%"), "apple description must mention 20% heal chance")
	assert_true(apple.contains("восстанавливает 120 здоровья"),
		"apple description must mention healing on pickup")
	var gamepad := Items.description("gamepad")
	assert_true(gamepad.contains("0.1"), "gamepad description must mention 0.1 move speed")
	assert_true(gamepad.contains("урон на 5"), "gamepad description must mention 5 damage")
	assert_true(not gamepad.contains("[color"), "plain description must not contain BBCode")
	assert_true(Items.bbcode_description("gamepad").contains("[color="),
		"rich description must highlight stacking values")
	var interlude := Items.description("interlude")
	assert_true(interlude.contains("шанс 25%"), "Interlude description must mention 25% chance")
	assert_true(interlude.contains("1 случайного врага"), "Interlude must burn one enemy")
	assert_true(interlude.contains("+1 дополнительный эффект"),
		"Interlude must add one effect per copy")
	var fire := Items.description("fire")
	assert_true(fire.contains("+5 урона"), "Fire! description must mention 5 damage")
	assert_true(fire.contains("шанс 25%"), "Fire! description must mention 25% chance")
	var hoof := Items.description("hoof")
	assert_true(hoof.contains("0.3"), "hoof description must mention 0.3 move speed")
	assert_true(hoof.contains("0.4"), "hoof description must mention 0.4 attack speed")
	assert_true(hoof.contains("2.0"), "hoof description must mention the 2.0 cap")
	var pill := Items.description("pill")
	assert_true(pill.contains("+50 макс. здоровья"), "pill description must mention 50 max health")
	assert_true(pill.contains("лечение на 50"), "pill description must mention 50 healing")
	var horseshoe := Items.description("lucky_horseshoe")
	assert_true(horseshoe.contains("3 и 4 редкости"), "horseshoe must mention rarities 3 and 4")
	assert_true(horseshoe.contains("25%"), "horseshoe must mention 25%")
	var critical := Items.description("critical_hit")
	assert_true(critical.contains("20%"), "critical hit must mention 20% chance")
	assert_true(critical.contains("двойной урон"), "critical hit must mention double damage")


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


## «Критический удар»: 20% за копию, шанс складывается, урон удваивается.
func _test_critical() -> void:
	assert_eq(CombatEffects.critical_chance(0), 0.0, "zero critical hits must have zero chance")
	assert_eq(CombatEffects.critical_chance(1), 0.2, "one critical hit must have 20% chance")
	assert_eq(CombatEffects.critical_chance(2), 0.4, "critical chance must stack")
	assert_eq(CombatEffects.critical_chance(5), 1.0, "critical chance must cap at 100%")
	assert_eq(CombatEffects.critical_extra_damage(10.0), 10.0,
		"critical extra damage must equal the base hit")
	var enemy := MockEnemy.new()
	var rng := RandomNumberGenerator.new()
	var proc_seed := 0
	for seed_value in range(1, 100):
		rng.seed = seed_value
		if rng.randf() < CombatEffects.critical_chance(1):
			proc_seed = seed_value
			break
	assert_gt(float(proc_seed), 0.0, "test must find a seed that triggers a critical hit")
	assert_false(CombatEffects.try_critical(enemy, 10.0, 0, rng),
		"zero critical hits must never trigger")
	assert_eq(enemy.effect_damage, 0, "failed critical proc must not damage the enemy")
	rng.seed = proc_seed
	assert_true(CombatEffects.try_critical(enemy, 10.0, 1, rng),
		"one critical hit must trigger on a successful roll")
	assert_eq(enemy.effect_damage, 10, "critical hit must add 100% damage")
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
		assert_true(Items.rarity(item_id) >= 1 and Items.rarity(item_id) <= 4,
			"random item must have a valid rarity")


## Файл предметов должен быть отсортирован по редкости, а описания не меняются:
## проверяем порядок, названия и соответствие реестру. Поддерживаются как
## секции «Редкость N:», так и явная пометка редкости в строке предмета.
func _test_reference_file_order() -> void:
	var text := FileAccess.get_file_as_string("res://предметы.txt")
	assert_true(not text.is_empty(), "items reference file must be readable")
	var header_regex := RegEx.new()
	assert_eq(header_regex.compile("^\\s*[Рр]едкость\\s+(\\d+)\\s*:\\s*$"), OK,
		"items reference header regex must compile")
	var item_regex := RegEx.new()
	assert_eq(item_regex.compile("^\\s*\\d+\\.\\s+\"([^\"]+)\"(.*)$"), OK,
		"items reference item regex must compile")
	var explicit_rarity_regex := RegEx.new()
	assert_eq(explicit_rarity_regex.compile("[Рр]едкость\\s+(\\d+)"), OK,
		"items reference rarity regex must compile")
	var section_rarity := 0
	var previous := 0
	var found := 0
	for line in text.split("\n"):
		var header_match := header_regex.search(line)
		if header_match != null:
			section_rarity = int(header_match.get_string(1))
			continue
		var item_match := item_regex.search(line)
		if item_match == null:
			continue
		var item_name := item_match.get_string(1)
		var item_rarity := section_rarity
		var explicit_match := explicit_rarity_regex.search(item_match.get_string(2))
		if explicit_match != null:
			item_rarity = int(explicit_match.get_string(1))
		assert_gt(float(item_rarity), 0.0, "items reference item %s must have a rarity" % item_name)
		assert_ge(float(item_rarity), float(previous),
			"items reference must be sorted by rarity (%s goes after rarity %d)" % [item_name, previous])
		previous = item_rarity
		found += 1
		assert_true(Items.item_id_by_name(item_name) != "",
			"items reference name %s must exist in the registry" % item_name)
	assert_eq(found, Items.ITEM_IDS.size(), "items reference must contain all 21 items")


func _test_allowed_room_types() -> void:
	var generator := Fixtures.generator()
	for floor_index in [1, 2, 3]:
		for seed_value in range(30):
			var floor_data: Dictionary = Fixtures.generate(generator, seed_value, floor_index)
			for room_id in floor_data.get("rooms", {}):
				var room_type := String(floor_data["rooms"][room_id].get("type", ""))
				assert_true(Types.ROOM_TYPES.has(room_type),
					"seed=%d floor=%d room=%s: unsupported room type %s" % [seed_value, floor_index, room_id, room_type])
