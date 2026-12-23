class_name CombatEffects
extends RefCounted

## Эффекты предметов: цепная молния, поджог и случайные эффекты «Интерлюдии».
## Урон считается от текущей характеристики урона игрока (PlayerStats).

const LIGHTNING_COLOR: Color = Color(0.65, 0.85, 1.0, 0.95)
const BURN_DURATION: float = 5.0
## Шанс «Нунчаков» фиксирован и не складывается. Копии увеличивают только урон.
const NUNCHAKU_CHANCE: float = 0.25
const NUNCHAKU_DAMAGE_PER_COPY: float = 0.5
## Базовые шансы предметов. «Яблоко», «Огонь!» и «Интерлюдия» не помечены
## как складывающиеся, поэтому их шанс фиксирован; копии усиливают эффект.
const SODOM_APPLE_CHANCE: float = 0.20
const FIRE_IGNITE_CHANCE: float = 0.25
const INTERLUDE_CHANCE: float = 0.25
const GUITAR_CHANCE: float = 0.05
const CRITICAL_CHANCE: float = 0.20
const CRYO_CORE_CHILL_CHANCE: float = 0.25
const VAMPIRE_FANG_FLAT_HEAL: int = 3
const VAMPIRIC_CROWN_FLAT_HEAL: int = 4
const BLOOD_CHIP_PERCENT_HEAL: float = 0.02


## Шанс срабатывания предмета: растёт с копиями и ограничен 100%.
static func chance_per_copy(base_chance: float, count: int) -> float:
	return clampf(base_chance * float(maxi(0, count)), 0.0, 1.0)


static func sodom_apple_chance(count: int) -> float:
	return SODOM_APPLE_CHANCE if count > 0 else 0.0


static func guitar_chain_chance(count: int) -> float:
	return chance_per_copy(GUITAR_CHANCE, count)


static func fire_ignite_chance(count: int) -> float:
	return FIRE_IGNITE_CHANCE if count > 0 else 0.0


static func cryo_chill_chance(count: int) -> float:
	return CRYO_CORE_CHILL_CHANCE if count > 0 else 0.0


static func flat_lifesteal_amount(fang_count: int, crown_count: int = 0) -> int:
	return maxi(0, fang_count) * VAMPIRE_FANG_FLAT_HEAL + maxi(0, crown_count) * VAMPIRIC_CROWN_FLAT_HEAL


static func percent_lifesteal_amount(max_health: int, chip_count: int) -> int:
	if max_health <= 0 or chip_count <= 0:
		return 0
	return maxi(1, int(round(float(max_health) * BLOOD_CHIP_PERCENT_HEAL * float(chip_count))))


static func apply_lifesteal_on_hit(player: Node2D, fang_count: int, crown_count: int, chip_count: int) -> int:
	if player == null or not is_instance_valid(player):
		return 0
	var health = player.get_node_or_null("HealthComponent")
	if health == null or health.is_dead():
		return 0
	var total_heal := flat_lifesteal_amount(fang_count, crown_count) \
		+ percent_lifesteal_amount(int(health.max_health), chip_count)
	if total_heal <= 0:
		return 0
	health.heal(total_heal)
	health.health_changed.emit(health.current_health)
	preload("res://scripts/audio_event.gd").sfx(player, "heal")
	return total_heal


static func interlude_chance(count: int) -> float:
	return INTERLUDE_CHANCE if count > 0 else 0.0


## «Критический удар»: шанс складывается с каждой копией и ограничен 100%.
static func critical_chance(count: int) -> float:
	return chance_per_copy(CRITICAL_CHANCE, count)


static func critical_extra_damage(base_damage: float) -> float:
	return maxf(0.0, base_damage)


static func roll_critical(count: int, rng: RandomNumberGenerator = null) -> bool:
	if count <= 0:
		return false
	var roll: float = rng.randf() if rng != null else randf()
	return roll < critical_chance(count)


## Критический удар наносит дополнительный урон, равный обычному удару,
## поэтому итоговый урон атаки удваивается. Дополнительный урон идёт как
## эффект: он не блокируется неуязвимостью от основной атаки.
static func try_critical(enemy: Node2D, base_damage: float, count: int,
		rng: RandomNumberGenerator = null) -> bool:
	if count <= 0 or not is_instance_valid(enemy):
		return false
	if not roll_critical(count, rng):
		return false
	var extra := critical_extra_damage(base_damage)
	_damage_enemy(enemy, extra)
	var parent := enemy.get_parent()
	if parent is Node2D and enemy.get_tree() != null:
		SkillVisuals.hit_spark(parent as Node2D, enemy.global_position, Color(1.0, 0.86, 0.25, 1.0), 64.0)
		SkillVisuals.damage_popup(parent as Node2D, enemy.global_position, int(round(extra)), true)
		preload("res://scripts/audio_event.gd").sfx(enemy, "crit_hit")
	return true


## Одна копия «Интерлюдии» даёт один эффект, каждая следующая — ещё один.
static func interlude_effect_count(count: int) -> int:
	return maxi(0, count)

## Цепная молния: стартует с врага и перескакивает на jumps ближайших врагов.
## damage_start=true — первый враг тоже получает урон (эффект «Интерлюдии»),
## false — первый враг уже задет атакой, молния бьёт только по целям отскока.
static func chain_lightning(player: Node2D, start_enemy: Node2D, jumps: int, damage_per_hit: float, damage_start: bool) -> void:
	if not is_instance_valid(start_enemy):
		return
	var visited: Dictionary = {start_enemy: true}
	var current: Node2D = start_enemy
	if damage_start:
		_damage_enemy(current, damage_per_hit)
	for i in range(jumps):
		var next := _nearest_unvisited_enemy(current, visited)
		if next == null:
			break
		visited[next] = true
		_draw_lightning(current, next)
		_damage_enemy(next, damage_per_hit)
		current = next

## Поджог: dps урона в секунду на duration секунд.
static func ignite(enemy: Node2D, dps: float, duration: float = BURN_DURATION) -> void:
	if is_instance_valid(enemy) and enemy.has_method("apply_burn"):
		enemy.apply_burn(dps, duration)

## «Нунчаки»: шанс на повторный удар фиксирован — копии его не повышают.
## Урон складывается: каждая копия добавляет 50% от текущего урона игрока.
static func nunchaku_chance(count: int) -> float:
	return NUNCHAKU_CHANCE if count > 0 else 0.0

static func nunchaku_extra_damage(base_damage: float, count: int) -> float:
	return maxf(0.0, base_damage) * NUNCHAKU_DAMAGE_PER_COPY * float(maxi(0, count))

## Бросок шанса «Нунчаков» без нанесения урона: игрок сам разыгрывает
## дополнительный взмах и его попадания.
static func roll_nunchaku(count: int, rng: RandomNumberGenerator = null) -> bool:
	if count <= 0:
		return false
	var roll: float = rng.randf() if rng != null else randf()
	return roll < nunchaku_chance(count)

## Пробует сработать «Нунчаки» и сразу наносит дополнительный удар.
## Используется тестами и внешними эффектами; игрок применяет урон вторым взмахом.
static func try_nunchaku(enemy: Node2D, base_damage: float, count: int, rng: RandomNumberGenerator = null) -> bool:
	if count <= 0 or not is_instance_valid(enemy):
		return false
	if not roll_nunchaku(count, rng):
		return false
	nunchaku_strike(enemy, nunchaku_extra_damage(base_damage, count))
	return true

## Дополнительный удар «Нунчаков»: проходит сквозь неуязвимость, полученную
## от первой атаки, и не даёт новую (как урон от эффектов). Визуал — второй
## ускоренный взмах мечом — запускает сам игрок, а не отдельный эффект.
static func nunchaku_strike(enemy: Node2D, damage: float) -> void:
	if not is_instance_valid(enemy):
		return
	_damage_enemy(enemy, damage)

## «Интерлюдия»: каждый эффект — один из трёх случайных вариантов.
## effect_count равен числу копий предмета.
static func trigger_interlude(player: Node2D, effect_count: int = 1) -> void:
	for i in range(maxi(0, effect_count)):
		_trigger_single_interlude(player)


static func _trigger_single_interlude(player: Node2D) -> void:
	var damage: float = float(player.stats.damage)
	var enemies := alive_enemies(player)
	match randi() % 3:
		0:
			# Удар молнией по случайному врагу, 3 отскока.
			if not enemies.is_empty():
				var target: Node2D = enemies[randi() % enemies.size()]
				chain_lightning(player, target, 3, damage * 0.5, true)
		1:
			# Поджечь одного случайного врага.
			enemies.shuffle()
			if not enemies.is_empty():
				ignite(enemies[0], damage * 0.25)
		2:
			# Лечение на 10% максимального здоровья.
			var health = player.get_node_or_null("HealthComponent")
			if health:
				health.heal(int(ceil(float(health.max_health) * 0.10)))

static func alive_enemies(player: Node2D) -> Array:
	var result: Array = []
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return result
	for enemy in tree.get_nodes_in_group("enemy"):
		if _is_alive(enemy):
			result.append(enemy)
	return result

static func _is_alive(enemy: Node) -> bool:
	if not is_instance_valid(enemy) or not (enemy is Node2D):
		return false
	if enemy.get("is_respawning") == true:
		return false
	var health = enemy.get("health")
	return health != null and not health.is_dead()

static func _nearest_unvisited_enemy(from: Node2D, visited: Dictionary) -> Node2D:
	var best: Node2D = null
	var best_dist := INF
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	for enemy in tree.get_nodes_in_group("enemy"):
		if visited.has(enemy) or not _is_alive(enemy):
			continue
		var dist: float = from.global_position.distance_squared_to(enemy.global_position)
		if dist < best_dist:
			best_dist = dist
			best = enemy
	return best

static func _damage_enemy(enemy: Node2D, amount: float) -> void:
	var whole := int(round(amount))
	if whole > 0 and enemy.has_method("take_effect_damage"):
		enemy.take_effect_damage(whole)

## Ретро 32-битный зигзаг цепной молнии с неоновой обводкой и искрами.
static func _draw_lightning(from: Node2D, to: Node2D) -> void:
	var room := from.get_parent()
	if room == null or not (room is Node2D):
		return
	if from.get_tree() == null:
		return
	var a: Vector2 = room.to_local(from.global_position)
	var b: Vector2 = room.to_local(to.global_position)
	var points := PackedVector2Array()
	var segments := 7
	for i in range(segments + 1):
		var t := float(i) / float(segments)
		var point := a.lerp(b, t)
		if i > 0 and i < segments:
			var perpendicular := (b - a).normalized().orthogonal()
			point += perpendicular * randf_range(-13.0, 13.0)
		points.append(point.snapped(Vector2(2.0, 2.0)))

	var glow_line := Line2D.new()
	glow_line.width = 7.0
	glow_line.default_color = Color(0.25, 0.82, 1.0, 0.42)
	glow_line.z_index = 18
	glow_line.points = points
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow_line.material = mat
	room.add_child(glow_line)

	var core_line := Line2D.new()
	core_line.width = 2.5
	core_line.default_color = Color(0.92, 0.99, 1.0, 0.98)
	core_line.z_index = 19
	core_line.points = points
	room.add_child(core_line)

	SkillVisuals.hit_spark(room as Node2D, to.global_position, Color(0.52, 0.94, 1.0, 1.0), 46.0)

	var tw1 := glow_line.create_tween()
	tw1.tween_property(glow_line, "modulate:a", 0.0, 0.24)
	tw1.tween_callback(glow_line.queue_free)
	var tw2 := core_line.create_tween()
	tw2.tween_property(core_line, "modulate:a", 0.0, 0.20)
	tw2.tween_callback(core_line.queue_free)


