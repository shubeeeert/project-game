extends SceneTree

## Headless smoke-проверка игровой интеграции генератора.
##
## Проверяет то, что не видно юнит-тестам домена:
##   - сцены комнат загружаются и инстанциируются;
##   - предметы/NPC превращаются в RoomFeature;
##   - сундук требует ключ, магазин продаёт ключ;
##   - запертая дверь сокровищницы открывается ключом игрока;
##   - таймер, сложность и масштабирование монет/цен;
##   - после зачистки комнаты босса появляется портал.
##
## Запуск:
##   godot --headless --path E:\ill-try --script res://tests/tools/game_smoke.gd

const RoomGrid = preload("res://scripts/room_grid.gd")
const DevTools = preload("res://scripts/developer_tools.gd")

const SCENES: Dictionary = {
	"start": "res://scenes/rooms/room_start.tscn",
	"normal": "res://scenes/rooms/room_normal.tscn",
	"boss": "res://scenes/rooms/room_boss.tscn"
}

## Лёгкая цель для проверки дуги второго взмаха «Нунчаков».
class NunchakuDummy extends Node2D:
	var effect_damage: int = 0
	var health: HealthComponent = null

	func _init() -> void:
		health = HealthComponent.new()
		add_child(health)

	func take_effect_damage(amount: int) -> void:
		effect_damage += amount

## Минимальный игрок для проверки иконок инвентаря.
class InventoryProbe extends Node2D:
	var items: Dictionary = {"fire": 2}

## Приёмник урона от взрыва бомбера: заменяет настоящего игрока в проверке.
class DamageProbe extends Node2D:
	var environment_damage: int = 0

	func take_environment_damage(amount: int) -> bool:
		environment_damage += amount
		return true

## Лёгкая цель для проверки выбора ближайшего игрока врагами.
class TargetProbe extends Node2D:
	var is_dead: bool = false
	var is_falling: bool = false

var errors: Array[String] = []
var checks: int = 0
var _map = null
var _started: bool = false

func _initialize() -> void:
	# Автозагрузки появляются в дереве после _initialize() главного скрипта,
	# поэтому smoke-проверка ждёт первый кадр.
	process_frame.connect(_on_first_frame)

func _on_first_frame() -> void:
	if _started:
		return
	_started = true
	process_frame.disconnect(_on_first_frame)
	_map = root.get_node_or_null("/root/MapGenerator")
	_check(_map != null, "MapGenerator autoload must be available")
	if _map == null:
		_finish()
		return
	_check_scenes_load()
	_check_player()
	_check_network_foundation()
	_check_collision_layers()
	_check_render_layers()
	_check_ui_layout()
	_check_level_up_menu_hotkeys()
	_check_combat_effects()
	_check_skills_and_elements()
	_check_skill_execution()
	_check_special_rooms_no_enemies()
	_check_treasure_pickups()
	_check_chest_always_gives_item()
	_check_reward_chest_persists()
	_check_new_enemies()
	_check_boss_variants()
	_check_boss2_attacks()
	_check_boss3_attacks()
	_check_run_economy()
	_check_enemy_kill_reward()
	_check_ui_hud()
	_check_developer_tools()
	_check_room_clear_reward()
	_check_shop_key_purchase()
	_check_shop_item_tooltip()
	_check_ground_item_tooltip()
	_check_inventory_item_tooltip()
	var sample := _find_floor_with_lock()
	if sample.is_empty():
		_check(false, "no generated floor with a locked treasure door was found in 60 seeds")
	else:
		_check_rooms(sample)
		_check_room_visuals(sample)
		_check_normal_room_walls(sample)
		_check_locked_door(sample)
		_check_boss_stairs(sample)
	_check_enemy_counts_follow_difficulty()
	await _check_camera_fixed_zoom()
	await _check_dash_stops_at_solids()
	await _check_obstacles_block_movement()
	await _check_shape_door_clearance()
	_check_floor_three_choice()
	_finish()

func _finish() -> void:
	print("=== GAME SMOKE ===")
	print("checks=", checks, " errors=", errors.size())
	if errors.is_empty():
		print(JSON.stringify({"status": "PASS", "checks": checks}, "  "))
		quit(0)
	else:
		print(JSON.stringify({"status": "FAIL", "errors": errors}, "  "))
		quit(1)

func _check_scenes_load() -> void:
	for key in SCENES:
		var scene: PackedScene = load(SCENES[key])
		_check(scene != null, "scene %s must load" % String(key))
		if scene == null:
			continue
		var node: Node = scene.instantiate()
		_check(node != null, "scene %s must instantiate" % String(key))
		if node != null:
			_check(node.has_method("setup"), "scene %s must expose setup()" % String(key))
			node.free()

func _check_player() -> void:
	var scene: PackedScene = load("res://scenes/player.tscn")
	if scene == null:
		_check(false, "player.tscn must load")
		return
	var player = scene.instantiate()
	root.add_child(player)
	_check(player.stats != null, "player must expose PlayerStats")
	if player.stats != null:
		_check(player.stats.damage == 10.0, "player base damage must be 10.00")
		_check(player.stats.attack_speed == 1.0, "player base attack speed must be 1.00")
		_check(player.stats.move_speed == 1.0, "player base move speed must be 1.00")
		_check(player.stats.attack_range == 1.0, "player base attack range must be 1.00")
	var hitbox = player.get_node_or_null("AttackPivot/HitboxArea")
	_check(hitbox != null and hitbox.damage == 10, "attack hitbox damage must sync with stats")
	var hurtbox = player.get_node_or_null("HurtboxComponent")
	_check(hurtbox != null and (hurtbox.collision_mask & 32) != 0,
		"player hurtbox must listen to the bullet layer (32)")
	# Дубликаты предметов складываются.
	player.add_item("gamepad")
	player.add_item("gamepad")
	_check(player.item_count("gamepad") == 2, "duplicate items must be counted")
	_check(absf(player.stats.move_speed - 1.2) < 0.0001, "two gamepads must give move speed 1.20")
	player.add_item("fire")
	_check(player.stats.damage == 25.0, "Fire! must add 5 damage on top of two gamepads")
	_check(hitbox != null and hitbox.damage == 25, "attack hitbox damage must follow item bonuses")
	# Визуал меча: след и подсветка лезвия должны быть частью сцены игрока.
	var trail = player.get_node_or_null("SwordTrail")
	_check(trail != null, "player must have a sword trail node")
	var glow := player.get_node_or_null("SwordPivot/Sword/SwordGlow") as Sprite2D
	var blade := player.get_node_or_null("SwordPivot/Sword/SwordSprite") as Sprite2D
	_check(glow != null and blade != null and glow.texture == blade.texture,
		"sword glow must use the blade texture")

	# Подключившийся второй игрок отличается красным фильтром спрайта.
	var sprite := player.get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
	_check(sprite != null, "player must have AnimatedSprite2D")
	if sprite != null:
		player.network_id = 2
		player.apply_network_tint()
		_check(sprite.self_modulate.is_equal_approx(Color(1.0, 0.38, 0.38, 1.0)),
			"joined player sprite must be tinted red")
		player.network_id = 1
		player.apply_network_tint()
		_check(sprite.self_modulate.is_equal_approx(Color.WHITE),
			"host player sprite must stay white")
		player.network_id = 0
		player.apply_network_tint()

	# Базовая атака: одно нажатие — один взмах. Серию продолжает только
	# следующий клик в окне 0.75 с, а между ударами выдерживается 0.3 с.
	player.aim_direction = Vector2.RIGHT
	player.knockback_velocity = Vector2.ZERO
	player.start_attack()
	_check(player.is_attacking, "attack must start immediately")
	_check(player._combo_hits_done == 1,
		"first press must start only the first hit")
	_check(player.hitbox_area.monitoring, "attack hitbox must activate immediately")
	_check(absf(player.attack_pivot.rotation) < 0.001,
		"attack hitbox must face the cursor")
	_check(player.knockback_velocity.dot(Vector2.RIGHT) > 0.0,
		"each attack must lunge slightly forward")
	_check(not player.has_method("_shake_camera"),
		"attack hits must not shake the camera")
	_check(absf(player._combo_window() - 0.75) < 0.0001,
		"base window between hits must be 0.75s")
	_check(absf(player._combo_recovery() - 0.75) < 0.0001,
		"base recovery after the third hit must be 0.75s")
	_check(absf(player._combo_hit_interval() - 0.3) < 0.0001,
		"base interval between hits in one series must be 0.3s")

	# Клик во время взмаха запоминается, но следующий удар начинается
	# не раньше минимального интервала 0.3 с.
	player.start_attack()
	_check(player._attack_buffered and player._combo_hits_done == 1,
		"a click during a swing must be buffered for the next hit")
	player.sword_pivot.rotation = -1.18
	player._kill_attack_tweens()
	player._end_swing()
	_check(player._combo_hits_done == 1 and player._attack_buffered \
			and not player.is_attacking,
		"buffered hit must wait for the 0.3s interval")
	_check(player._combo_hit_cooldown_left > 0.0,
		"hit interval must be counted from the swing start")
	player._update_combo(0.2)
	_check(player._combo_hits_done == 1 and not player.is_attacking,
		"second hit must not start before 0.3s")
	player._update_combo(0.1)
	_check(player._combo_hits_done == 2 and player.is_attacking,
		"buffered click must start the second hit after the interval")
	_check(absf(player.sword_pivot.rotation + 1.18) < 0.001,
		"second hit must start where the first blade stopped")
	_check(absf(player._combo_window_left) < 0.0001,
		"combo window must start only after the swing ends")

	# Без клика серия ждёт: меч держит конечный угол, окно тикает.
	player._kill_attack_tweens()
	var held_angle: float = player.sword_pivot.rotation
	player._end_swing()
	_check(not player.is_attacking and player._combo_hits_done == 2,
		"combo must wait for the next press after a swing")
	_check(absf(player._combo_window_left - player._combo_window()) < 0.0001,
		"each of the first two hits must open the next-hit window")
	_check(absf(player.sword_pivot.rotation - held_angle) < 0.001,
		"blade must hold its angle between hits")
	player._update_combo(player._combo_window() * 0.5)
	_check(player._combo_hits_done == 2,
		"combo must not advance without a click")
	player._update_combo(player._combo_window() * 0.5 + 0.001)
	_check(player._combo_hits_done == 0,
		"combo must reset when the 0.75s window expires")

	# Третий удар завершает серию и включает восстановление.
	player._kill_attack_tweens()
	player.start_attack()
	_check(player._combo_hits_done == 1 and player.is_attacking,
		"expired combo must restart from the first hit")
	player.start_attack()
	player._kill_attack_tweens()
	player._end_swing()
	_check(player._combo_hits_done == 1 and player._attack_buffered,
		"first buffered click must wait for the hit interval")
	player._update_combo(0.3)
	_check(player._combo_hits_done == 2,
		"first buffered click must start the second hit")
	player.start_attack()
	_check(player._attack_buffered,
		"click during the second swing must buffer the third hit")
	player._kill_attack_tweens()
	player._end_swing()
	_check(player._combo_hits_done == 2 and player._attack_buffered,
		"second buffered click must wait for the hit interval")
	player._update_combo(0.3)
	_check(player._combo_hits_done == 3,
		"second buffered click must start the third hit")
	player._kill_attack_tweens()
	player._end_swing()
	_check(not player.is_attacking and player._combo_hits_done == 3,
		"third hit must finish the series")
	_check(absf(player._combo_recovery_left - player._combo_recovery()) < 0.002,
		"third hit must start the 0.75s recovery")
	# Клик во время восстановления после третьего удара игнорируется.
	player.start_attack()
	_check(player._combo_hits_done == 3 and not player.is_attacking,
		"clicks during third-hit recovery must be ignored")
	var recovery_left: float = player._combo_recovery_left
	player._update_combo(recovery_left * 0.5)
	_check(player._combo_hits_done == 3,
		"new series must not start before recovery ends")
	player._update_combo(player._combo_recovery_left + 0.001)
	_check(player._combo_hits_done == 0,
		"new series must be allowed after recovery")
	# Каждые +0.1 скорости атаки ускоряют окно и восстановление на 10%.
	var base_window: float = player._combo_window()
	var base_recovery: float = player._combo_recovery()
	player.stats.attack_speed = 1.2
	_check(absf(player._combo_window() - base_window * 0.81) < 0.0001,
		"each +0.1 attack speed must shorten the combo window by 10%")
	_check(absf(player._combo_recovery() - base_recovery * 0.81) < 0.0001,
		"each +0.1 attack speed must shorten the combo recovery by 10%")
	_check(absf(player._combo_hit_interval() - 0.3) < 0.0001,
		"attack speed must not shorten the minimum hit interval")
	player.stats.attack_speed = PlayerStats.BASE_ATTACK_SPEED
	player._reset_combo()
	player._kill_attack_tweens()
	player.is_attacking = false
	player.hitbox_area.monitoring = false
	player.hitbox_shape.disabled = true

	player._perform_strike(0.0, 1.0, 0.2, 1.0)
	_check(trail != null and trail.visible, "sword trail must appear during the strike")
	player._set_swing_angle(0.5)
	_check(absf(player.sword_pivot.rotation - 0.5) < 0.001,
		"swing tween must rotate the sword pivot and feed the trail")
	player._end_swing()
	_check(hitbox != null and not hitbox.monitoring, "hitbox must turn off after the strike")
	player._finish_attack()
	_check(not player.is_attacking, "attack state must reset after recovery")
	player._kill_attack_tweens()

	# «Нунчаки»: дополнительный удар — ускоренный второй взмах мечом.
	player.add_item("nunchaku")
	player.add_item("nunchaku")
	player.add_item("nunchaku")
	player.add_item("nunchaku")
	var nunchaku_target := Node2D.new()
	nunchaku_target.global_position = player.global_position + Vector2(120.0, 0.0)
	root.add_child(nunchaku_target)
	player.hitbox_area.monitoring = true
	player.is_attacking = true
	player._queue_nunchaku_swing(nunchaku_target, 20.0)
	_check(player._nunchaku_swing_pending,
		"nunchaku proc must queue an extra sword swing")
	_check(player._nunchaku_damage == 20.0,
		"nunchaku extra swing must store the stacked extra damage")
	player._end_swing()
	_check(not player._nunchaku_swing_pending,
		"nunchaku extra swing must start after the main strike")
	_check(player._slash_tween != null and player._slash_tween.is_valid(),
		"nunchaku extra hit must animate a fast second swing")
	_check(absf(angle_difference(player.attack_pivot.rotation, 0.0)) < 0.001,
		"nunchaku extra swing must face the struck enemy")
	player._kill_attack_tweens()
	player._perform_nunchaku_strike(0.0, 0.0, 1.0, 0.1, 1.0)
	_check(trail != null and trail.visible,
		"nunchaku extra swing must show the sword trail")
	player._end_nunchaku_swing()
	_check(hitbox != null and not hitbox.monitoring,
		"nunchaku extra swing must not re-enable the hitbox")
	player._finish_attack()
	_check(not player.is_attacking, "nunchaku extra swing must return to idle")
	player._kill_attack_tweens()

	# Дальность второго взмаха — две обычные атаки: 100 px попадает,
	# 200 px — уже нет.
	var close_dummy := NunchakuDummy.new()
	close_dummy.add_to_group("enemy")
	root.add_child(close_dummy)
	close_dummy.global_position = player.global_position + Vector2(100.0, 0.0)
	var far_dummy := NunchakuDummy.new()
	far_dummy.add_to_group("enemy")
	root.add_child(far_dummy)
	far_dummy.global_position = player.global_position + Vector2(200.0, 0.0)
	var behind_dummy := NunchakuDummy.new()
	behind_dummy.add_to_group("enemy")
	root.add_child(behind_dummy)
	behind_dummy.global_position = player.global_position + Vector2(-100.0, 0.0)
	player._nunchaku_damage = 10.0
	player._perform_nunchaku_strike(0.0, -1.3, 1.3, 0.1, 1.0)
	_check(close_dummy.effect_damage == 10,
		"nunchaku extra swing must reach twice the normal attack range")
	_check(far_dummy.effect_damage == 0,
		"nunchaku extra swing must not reach beyond twice the normal range")
	_check(behind_dummy.effect_damage == 0,
		"nunchaku extra swing must respect its arc")
	close_dummy.free()
	far_dummy.free()
	behind_dummy.free()
	nunchaku_target.free()

	_check(player.get_node_or_null("Shadow") != null, "player must have a floor shadow")
	_check(player.get_node_or_null("EntityGlow") != null, "player must have a neon glow")

	# Следование за курсором: кратчайший поворот и плавность, не зависящая от FPS.
	player.aim_direction = Vector2.UP
	player._aim_angle = 0.0
	player._update_aim_angle(1.0 / 60.0)
	_check(player._aim_angle < 0.0, "aim must turn the short way toward the cursor")
	player._aim_angle = 0.0
	for i in range(60):
		player._update_aim_angle(1.0 / 60.0)
	var angle_60fps: float = player._aim_angle
	player._aim_angle = 0.0
	for i in range(144):
		player._update_aim_angle(1.0 / 144.0)
	_check(absf(player._aim_angle - angle_60fps) < 0.05,
		"aim smoothing must not depend on frame rate")
	_check(absf(player._aim_angle) <= PI + 0.001, "aim angle must stay wrapped")

	# В покое меч остаётся ниже игрока при любом угле прицела.
	player.aim_direction = Vector2.LEFT
	player._aim_angle = PI
	player.sword_pivot.rotation = PI
	player.sword_scabbard_pose()
	var sword_offset: Vector2 = player.sword.global_position - player.global_position
	_check(sword_offset.y > 0.0, "idle sword must stay below the player at any aim angle")
	player.free()

## Сетевой фундамент: ближайшая цель врагов, дружественный огонь и
## сетевые экраны главного меню. Настоящее соединение не поднимается.
func _check_network_foundation() -> void:
	var network = root.get_node_or_null("/root/NetworkManager")
	_check(network != null, "NetworkManager autoload must be available")
	if network != null:
		_check(not network.is_coop(), "single player must not report a coop session")
		_check(not network.is_host() and not network.is_client(),
			"network mode must be empty before hosting or joining")
		network.reset_session()
		_check(not network.is_coop(), "reset_session must leave an empty session")

	# Враги выбирают ближайшего живого игрока, мёртвых пропускают.
	var near := TargetProbe.new()
	var far := TargetProbe.new()
	root.add_child(near)
	root.add_child(far)
	near.global_position = Vector2(10, 0)
	far.global_position = Vector2(100, 0)
	near.add_to_group("player")
	far.add_to_group("player")
	_check(CombatTargets.nearest_player(self, Vector2.ZERO) == near,
		"enemies must target the nearest player")
	near.is_dead = true
	_check(CombatTargets.nearest_player(self, Vector2.ZERO) == far,
		"enemies must skip dead players when choosing a target")
	far.is_falling = true
	_check(CombatTargets.nearest_player(self, Vector2.ZERO) != null,
		"enemies must still pick a fallback target")
	near.free()
	far.free()

	# Игроки не ранят друг друга, но урон врага по игроку работает.
	var player_scene: PackedScene = load("res://scenes/player.tscn")
	if player_scene == null:
		_check(false, "player.tscn must load for friendly fire check")
		return
	var first = player_scene.instantiate()
	var second = player_scene.instantiate()
	root.add_child(first)
	root.add_child(second)
	var hurtbox = first.get_node_or_null("HurtboxComponent")
	_check(hurtbox != null, "player must expose HurtboxComponent")
	if hurtbox != null:
		var hp_before: int = first.health.current_health
		var friendly_hitbox = HitboxComponent.new()
		friendly_hitbox.damage = 10
		second.add_child(friendly_hitbox)
		friendly_hitbox.owner = second
		hurtbox._on_area_entered(friendly_hitbox)
		_check(first.health.current_health == hp_before,
			"coop players must not damage each other")

		var enemy_probe := Node2D.new()
		enemy_probe.add_to_group("enemy")
		root.add_child(enemy_probe)
		var enemy_hitbox = HitboxComponent.new()
		enemy_hitbox.damage = 7
		enemy_probe.add_child(enemy_hitbox)
		enemy_hitbox.owner = enemy_probe
		hurtbox._on_area_entered(enemy_hitbox)
		_check(first.health.current_health == hp_before - 7,
			"enemy hitbox must still damage the player")
		enemy_probe.free()
	first.free()
	second.free()

	# Главное меню должно содержать одиночную игру и сетевые экраны.
	var menu_scene: PackedScene = load("res://scenes/main_menu.tscn")
	if menu_scene == null:
		_check(false, "main_menu.tscn must load for network menu check")
		return
	var menu_root = menu_scene.instantiate()
	root.add_child(menu_root)
	var menu = menu_root.get_node_or_null("Control")
	_check(menu != null, "main menu scene must contain the Control with MainMenu script")
	if menu != null:
		var texts := _collect_button_texts(menu)
		_check(texts.has("Одиночная игра"), "main menu must offer a single player game")
		_check(texts.has("Игра по сети"), "main menu must offer a network game")
		_check(texts.has("Создать"), "network menu must offer hosting a lobby")
		_check(texts.has("Присоединиться"), "network menu must offer joining a lobby")
		_check(texts.has("Начать игру"), "host lobby must offer starting the game")
		_check(menu._panels.size() >= 7, "main menu must build all network panels")
	menu_root.free()

func _collect_button_texts(node: Node) -> Array[String]:
	var texts: Array[String] = []
	if node is Button:
		texts.append((node as Button).text)
	for child in node.get_children():
		texts.append_array(_collect_button_texts(child))
	return texts

## Игрок и враги не должны быть твёрдыми друг для друга: именно это
## заставляло врага «застревать» между игроком и мечом. Стены остаются
## отдельным слоем 128 и по-прежнему блокируют обоих.
func _check_collision_layers() -> void:
	var player_scene: PackedScene = load("res://scenes/player.tscn")
	var enemy_scene: PackedScene = load("res://scenes/enemies/Enemy.tscn")
	if player_scene == null or enemy_scene == null:
		_check(false, "collision layer check requires player and enemy scenes")
		return

	var player = player_scene.instantiate()
	var enemy = enemy_scene.instantiate()
	root.add_child(player)
	root.add_child(enemy)

	_check(player.collision_layer == 4, "player body must live on layer 4")
	_check((player.collision_mask & 128) != 0, "player must collide with room walls")
	_check((player.collision_mask & 16) != 0, "player must collide with solid obstacles")
	_check((player.collision_mask & 8) == 0, "player must not be blocked by enemy bodies")

	_check(enemy.collision_layer == 8, "enemy body must live on layer 8")
	_check((enemy.collision_mask & 128) != 0, "enemy must collide with room walls")
	_check((enemy.collision_mask & 16) != 0, "enemy must collide with solid obstacles")
	_check((enemy.collision_mask & 4) == 0, "enemy must not physically block the player")

	# Враг стоит вплотную к игроку, между ним и хитбоксом меча: отбрасывание
	# всё равно направлено от игрока, а не от центра хитбокса.
	player.global_position = Vector2(4000, 4000)
	player.sword_pivot.rotation = 0.0
	player.sword.position = Vector2.ZERO
	player.sword.rotation = 0.0
	player.sword.scale = Vector2.ONE
	var sword_hitbox: Area2D = player.get_node("AttackPivot/HitboxArea")
	enemy.global_position = sword_hitbox.global_position - Vector2(10, 0)
	enemy._on_damage_taken(1, sword_hitbox, false)
	_check(enemy.is_stunned() and enemy.can_act(),
		"sword hit must briefly stun the enemy without disabling actions")
	_check(enemy.current_move_speed() == 0.0,
		"stunned enemy must have zero movement speed")
	_check(enemy.knockback_velocity.x > 0.0,
		"knockback must push a close enemy away from the player")
	_check(enemy.contact_hitbox.damage == 0,
		"stunned enemy must not deal contact damage")
	_check(player.knockback_velocity.x == 0.0,
		"sword hit must not push the player away from the enemy")
	enemy._process_stun(enemy.HIT_STUN_TIME + 0.01)
	_check(not enemy.is_stunned() and enemy.contact_hitbox.damage == enemy.contact_damage,
		"contact damage must return after the stun ends")
	# Урон от эффектов не оглушает: стан даёт только обычная атака.
	enemy.take_effect_damage(1)
	_check(not enemy.is_stunned(), "effect damage must not stun the enemy")

	player.free()
	enemy.free()


## Порядок отрисовки: пол/фон → стены → препятствия → враги → игрок.
## Эффекты и снаряды остаются выше сущностей.
func _check_render_layers() -> void:
	var player_scene: PackedScene = load("res://scenes/player.tscn")
	if player_scene != null:
		var player = player_scene.instantiate()
		root.add_child(player)
		_check(player.z_index == 6, "player must render above enemies (z=6)")
		player.free()

	var enemy_paths := [
		"res://scenes/enemies/Enemy.tscn",
		"res://scenes/enemies/FastEnemy.tscn",
		"res://scenes/enemies/EliteEnemy.tscn",
		"res://scenes/enemies/Boss1.tscn",
		"res://scenes/enemies/Boss2.tscn",
		"res://scenes/enemies/Boss3.tscn",
		"res://scenes/enemies/ShootingEnemy.tscn",
		"res://scenes/enemies/JumpingEnemy.tscn",
		"res://scenes/enemies/ChaoticEnemy.tscn",
		"res://scenes/enemies/BomberEnemy.tscn",
		"res://scenes/enemies/HealerEnemy.tscn",
		"res://scenes/enemies/ChargerEnemy.tscn",
		"res://scenes/enemies/SummonerEnemy.tscn",
		"res://scenes/enemies/SpinnerEnemy.tscn",
	]
	for path in enemy_paths:
		var scene: PackedScene = load(path)
		if scene == null:
			continue
		var enemy = scene.instantiate()
		root.add_child(enemy)
		_check(enemy.z_index == 5, "%s must render above obstacles (z=5)" % path.get_file())
		enemy.free()

	var obstacle_paths := [
		"res://scenes/obstacles/rock.tscn",
		"res://scenes/obstacles/spike.tscn",
		"res://scenes/obstacles/pit.tscn",
	]
	for path in obstacle_paths:
		var scene: PackedScene = load(path)
		if scene == null:
			continue
		var obstacle = scene.instantiate()
		root.add_child(obstacle)
		_check(obstacle.z_index == 2, "%s must render above walls (z=2)" % path.get_file())
		var sprite := obstacle.get_node_or_null("Sprite2D") as Sprite2D
		if sprite != null and sprite.texture != null:
			_check(String(sprite.texture.resource_path).ends_with("_cyber.png"),
				"%s must use the new cyber sprite" % path.get_file())
			_check(is_equal_approx(sprite.scale.x, 0.5) and is_equal_approx(sprite.scale.y, 0.5),
				"%s sprite must be scaled to the 64px grid" % path.get_file())
		obstacle.free()

	var feature = load("res://scripts/room_feature.gd").new()
	root.add_child(feature)
	_check(feature.z_index == 3, "interactive features must render above obstacles (z=3)")
	feature.free()

	var bullet = load("res://scripts/enemy_bullet.gd").new()
	root.add_child(bullet)
	_check(bullet.z_index == 7, "enemy bullets must render above enemies (z=7)")
	_check((bullet.collision_mask & ProjectileWallRule.ROOM_WALL_LAYER) != 0,
		"enemy bullets must listen to room wall layer 128")
	var wall_probe := StaticBody2D.new()
	wall_probe.collision_layer = ProjectileWallRule.ROOM_WALL_LAYER
	_check(ProjectileWallRule.is_room_wall(wall_probe),
		"projectile rule must recognize room walls")
	wall_probe.free()
	bullet.free()

	var room_scene: PackedScene = load("res://scenes/rooms/room_normal.tscn")
	if room_scene != null:
		var room = room_scene.instantiate()
		root.add_child(room)
		var floor_node = room.get_node_or_null("Floor")
		_check(floor_node != null and floor_node.z_index == -20,
			"room floor must be the lowest render layer (z=-20)")
		room.free()


func _check_ui_layout() -> void:
	var menu = load("res://scripts/level_up_menu.gd").new()
	root.add_child(menu)
	var panel = menu.get_node_or_null("Panel") as PanelContainer
	var menu_viewport_width: float = menu.get_viewport().get_visible_rect().size.x
	var expected_half_width: float = clampf(menu_viewport_width / 3.0, 520.0, 680.0) * 0.5
	_check(panel != null and is_equal_approx(panel.offset_right, expected_half_width)
		and is_equal_approx(panel.offset_left, -expected_half_width),
		"level-up menu must be about one third of the screen width")
	menu.free()


func _check_level_up_menu_hotkeys() -> void:
	var manager := SkillManager.new()
	root.add_child(manager)
	var user := Node2D.new()
	root.add_child(user)
	manager.set_skill(0, SkillLibrary.create(SkillLibrary.FIREBALL))

	var menu = load("res://scripts/level_up_menu.gd").new()
	root.add_child(menu)
	menu.show_offer(manager, user)
	var layout = menu.get_node("Panel").get_child(0).get_child(0)
	var cards = layout.get_child(2)
	var hint = layout.get_child(1)
	var target: int = -1
	for i in range(cards.get_child_count()):
		var card_text: String = cards.get_child(i).get_child(0).get_parsed_text()
		if not card_text.contains("Огненный шар"):
			target = i
			break
	_check(target >= 0, "level-up menu must offer a skill that is not owned")
	var new_card_text: String = cards.get_child(target).get_child(0).get_parsed_text()
	var short_description: String = menu._short_description(menu._choices[target])
	_check(new_card_text.contains(short_description), "new skill card must show the short description")
	_check(not new_card_text.contains("за уровень"), "new skill card must not show level-scaling formulas")
	_check(not new_card_text.contains("КД:"), "new skill card must not show unchanged stats")
	menu._on_skill_selected(target)

	var occupied := InputEventAction.new()
	occupied.action = &"1"
	occupied.pressed = true
	menu._input(occupied)
	_check(menu.visible, "occupied skill hotkey must keep level-up menu open")
	_check(hint.text.contains("занят"), "occupied skill hotkey must report a busy slot")
	_check(manager.get_skill_count() == 1, "occupied skill hotkey must not assign a skill")

	var free := InputEventAction.new()
	free.action = &"2"
	free.pressed = true
	menu._input(free)
	_check(not menu.visible, "free skill hotkey must close level-up menu")
	_check(not paused, "free skill hotkey must unpause the game")
	_check(manager.get_skill(1) != null, "free skill hotkey must assign the selected skill")

	# Четвёртый свободный слот назначается клавишей 4.
	menu.show_offer(manager, user)
	var target4: int = -1
	for i in range(menu._choices.size()):
		if not manager.has_skill(menu._choices[i].skill_id):
			target4 = i
			break
	_check(target4 >= 0, "level-up menu must offer an unowned skill for slot four")
	if target4 >= 0:
		menu._on_skill_selected(target4)
		var fourth := InputEventAction.new()
		fourth.action = &"4"
		fourth.pressed = true
		menu._input(fourth)
		_check(not menu.visible, "fourth skill hotkey must close level-up menu")
		_check(manager.get_skill(3) != null, "fourth skill hotkey must assign the selected skill")

	# Экипированный навык показываем без описания — только изменение стата.
	menu.show_offer(manager, user)
	menu._choices = [manager.get_skill(0), SkillLibrary.create(SkillLibrary.ICE_SLASH)]
	menu._refresh()
	var owned_cards = menu.get_node("Panel").get_child(0).get_child(0).get_child(2)
	var owned_card_text: String = owned_cards.get_child(0).get_child(0).get_parsed_text()
	_check(not owned_card_text.contains("Поджигающий"), "owned skill card must not show a description")
	_check(owned_card_text.contains("→"), "owned skill card must show stat change only")
	_check(not owned_card_text.contains("КД:"), "owned skill card must not show unchanged stats")

	# «Сила земли» показывает радиус и его рост при улучшении.
	manager.set_skill(2, SkillLibrary.create(SkillLibrary.EARTH_PULSE))
	menu._choices = [manager.get_skill(2)]
	menu._refresh()
	var earth_card_text: String = owned_cards.get_child(0).get_child(0).get_parsed_text()
	_check(earth_card_text.contains("Радиус"), "earth pulse card must show the radius stat")
	_check(earth_card_text.contains("2.0") and earth_card_text.contains("2.5"),
		"earth pulse card must preview radius growth from 2.0 to 2.5 cells")
	menu.close()

	menu.free()
	manager.free()
	user.free()


func _check_combat_effects() -> void:
	var room := Node2D.new()
	root.add_child(room)
	var player := Node2D.new()
	player.add_to_group("player")
	root.add_child(player)

	var enemy_scene: PackedScene = load("res://scenes/enemies/Enemy.tscn")
	var enemies: Array = []
	for i in range(3):
		var enemy = enemy_scene.instantiate()
		room.add_child(enemy)
		enemy.global_position = Vector2(i * 100, 0)
		enemies.append(enemy)

	var hp: Array = []
	for enemy in enemies:
		hp.append(int(enemy.health.current_health))

	# Цепная молния «Электрогитары»: 2 отскока, стартовый враг не повреждается.
	CombatEffects.chain_lightning(player, enemies[0], 2, 5.0, false)
	_check(int(enemies[0].health.current_health) == hp[0], "guitar lightning must skip the attack target")
	_check(int(enemies[1].health.current_health) == hp[1] - 5, "lightning first bounce must deal 5 damage")
	_check(int(enemies[2].health.current_health) == hp[2] - 5, "lightning second bounce must deal 5 damage")

	# Поджог: урон в секунду, без неуязвимости, истекает по времени.
	var enemy = enemies[0]
	var before: int = enemy.health.current_health
	enemy.apply_burn(10.0, 5.0)
	enemy._process_burn(1.0)
	_check(int(enemy.health.current_health) == before - 10, "burn must deal 10 damage after 1s at 10 dps")
	_check(enemy.health._invincibility_timer == 0.0, "burn must not grant invincibility")
	enemy._burn_time_left = 0.1
	enemy._process_burn(0.2)
	_check(enemy._burn_time_left == 0.0, "burn must expire after its duration")

	# «Нунчаки»: шанс фиксирован, 4 копии дают 200% урона при срабатывании.
	# Дополнительный урон проходит сквозь неуязвимость первой атаки.
	var nunchaku_target = enemies[2]
	nunchaku_target.health.take_damage(1)
	var nunchaku_after_first: int = nunchaku_target.health.current_health
	var nunchaku_rng := RandomNumberGenerator.new()
	var proc_seed := 0
	for seed_value in range(1, 100):
		nunchaku_rng.seed = seed_value
		if nunchaku_rng.randf() < CombatEffects.nunchaku_chance(1):
			proc_seed = seed_value
			break
	_check(proc_seed > 0, "smoke test must find a seed that triggers nunchaku")
	var nunchaku_children_before: int = room.get_child_count()
	_check(not CombatEffects.try_nunchaku(nunchaku_target, 10.0, 0, nunchaku_rng),
		"zero nunchaku must not trigger")
	nunchaku_rng.seed = proc_seed
	_check(CombatEffects.try_nunchaku(nunchaku_target, 10.0, 4, nunchaku_rng),
		"four nunchaku must trigger on a successful 25% roll")
	_check(int(nunchaku_target.health.current_health) == nunchaku_after_first - 20,
		"four nunchaku must deal 200% extra damage through invincibility")
	_check(room.get_child_count() == nunchaku_children_before,
		"nunchaku must be animated by the player's sword, not a detached flash")

	player.free()
	room.free()

## В магазине и сокровищнице враги не должны появляться, даже если список
## врагов в данных пуст (fallback-спавн по маркерам сцены отключён).
func _check_skills_and_elements() -> void:
	var player_scene: PackedScene = load("res://scenes/player.tscn")
	if player_scene == null:
		_check(false, "player.tscn must load for skill check")
		return
	var player = player_scene.instantiate()
	root.add_child(player)
	var manager = player.get_node_or_null("SkillManager")
	_check(manager != null and manager.get_skill_count() == 0,
		"player must start with all four skill slots locked")
	_check(manager != null and manager.get_skill(0) == null and manager.get_skill(3) == null,
		"no skills may be installed at run start")

	# Слоты SkillBar изначально показывают замок.
	var bar_script = load("res://scripts/skill_bar.gd")
	var bar = bar_script.new()
	root.add_child(bar)
	var lock_icon = bar.get_node_or_null("SkillSlot_1/StatusIcon")
	_check(lock_icon != null and lock_icon.icon_type == &"lock",
		"locked skill slot must draw a lock icon")
	var fourth_slot = bar.get_node_or_null("SkillSlot_4")
	_check(fourth_slot != null, "skill bar must show a fourth slot")
	var fourth_key = bar.get_node_or_null("SkillSlot_4/KeyLabel")
	_check(fourth_key != null and fourth_key.text == "4",
		"fourth skill slot must be labeled with key 4")
	bar.free()

	# Четвёртый слот активируется клавишей 4.
	var key_four := InputEventAction.new()
	key_four.action = &"4"
	key_four.pressed = true
	manager.set_skill(3, Skill.new())
	manager._input(key_four)
	_check(manager.get_skill(3).current_cooldown > 0.0,
		"fourth skill slot must activate when key 4 is pressed")
	manager.set_skill(3, null)

	# Выбор навыка: слот занимается, дубликат повышает уровень, замена запрещена.
	var fireball := SkillLibrary.create(SkillLibrary.FIREBALL)
	_check(manager.acquire_skill(fireball, 1), "first skill must be assignable")
	var replacement := SkillLibrary.create(SkillLibrary.ICE_SLASH)
	_check(not manager.acquire_skill(replacement, 1), "chosen skill must not be replaceable")
	var duplicate := SkillLibrary.create(SkillLibrary.FIREBALL)
	_check(manager.acquire_skill(duplicate, 2), "duplicate must be accepted")
	_check(manager.get_skill(1).level == 2, "duplicate must upgrade skill to level 2")
	_check(manager.get_skill(2) == null, "duplicate must not take another slot")

	# Рывок: неуязвимость, проход сквозь врагов и остановка у препятствий.
	var mask_before: int = player.collision_mask
	player.grant_invincibility(1.0)
	_check(player.health._invincibility_timer >= 0.99, "dash must grant 1s invincibility")
	player.start_dash(Vector2.RIGHT, 256.0, 0.24)
	_check(player.is_dashing, "dash must start")
	_check(player.collision_mask == (16 | 128),
		"dash must keep solids in the mask and ignore the enemy layer")
	_check(not player.take_environment_damage(10), "dash must ignore obstacle damage")
	for i in range(3):
		player._update_dash(0.1)
	_check(not player.is_dashing and player.collision_mask == mask_before,
		"dash must finish and restore collision mask")

	player.free()

	# Синергии стихий.
	var room := Node2D.new()
	root.add_child(room)
	var enemy_scene: PackedScene = load("res://scenes/enemies/Enemy.tscn")
	var a = enemy_scene.instantiate()
	var b = enemy_scene.instantiate()
	room.add_child(a)
	room.add_child(b)
	a.global_position = Vector2(0, 0)
	b.global_position = Vector2(80, 0)

	var hp_a: int = a.health.current_health
	ElementalReactions.apply_attack(a, [Elements.FIRE], 10)
	_check(a.health.current_health == hp_a - 10, "fire attack must deal its damage")
	_check(a.is_burning(), "fire attack must apply burn")

	# Поджог + лёд: снять поджог, не наложить обморожение, урон x2.
	var hp_before_ice: int = a.health.current_health
	ElementalReactions.apply_attack(a, [Elements.ICE], 10)
	_check(a.health.current_health == hp_before_ice - 20,
		"ice vs burning target must deal 2x damage")
	_check(not a.is_burning(), "ice must remove burn")
	_check(not a.is_chilled(), "ice must not chill a burning target")

	# Поджог + ветер: обновить горение цели и поджечь остальные цели этой атаки.
	a.apply_burn(10.0, 5.0)
	a._burn_time_left = 1.0
	ElementalReactions.apply_attack(a, [Elements.WIND], 5, [a, b])
	_check(a.is_burning() and a._burn_time_left > 4.9,
		"wind must refresh burn on the target")
	_check(b.is_burning(), "wind must spread burn to other enemies of the same attack")
	_check(absf(b.burn_dps() - 10.0) < 0.001,
		"spread burn must keep the original burn damage")

	# Поджог + земля: снять поджог.
	b.apply_burn(10.0, 5.0)
	ElementalReactions.apply_attack(b, [Elements.EARTH], 5)
	_check(not b.is_burning(), "earth must remove burn")

	# Обморожение: -30% скорости действий; ветер по замороженному — заморозка.
	b.apply_chill(3.0)
	_check(absf(b.action_speed() - 0.70) < 0.0001, "chill must slow actions by 30%")
	ElementalReactions.apply_attack(b, [Elements.WIND], 5)
	_check(b.is_frozen(), "wind vs chilled target must freeze it for 1 second")
	_check(b.action_speed() == 0.0, "freeze must stop all actions")
	var hp_before_fire: int = b.health.current_health
	ElementalReactions.apply_attack(b, [Elements.FIRE], 5)
	_check(b.health.current_health == hp_before_fire - 10,
		"fire vs chilled target must deal 2x damage")
	_check(not b.is_chilled(), "fire must remove chill")

	room.free()


## Непосредственный вызов всех восьми навыков: проверяем урон, статусы,
## снаряд, мгновенные области, рывки, торнадо и стену.
func _check_skill_execution() -> void:
	var player_scene: PackedScene = load("res://scenes/player.tscn")
	var enemy_scene: PackedScene = load("res://scenes/enemies/Enemy.tscn")
	if player_scene == null or enemy_scene == null:
		_check(false, "skill execution requires player and enemy scenes")
		return

	var room := Node2D.new()
	root.add_child(room)
	var user = player_scene.instantiate()
	room.add_child(user)
	user.set("aim_direction", Vector2.RIGHT)

	var target = enemy_scene.instantiate()
	room.add_child(target)
	var far_target = enemy_scene.instantiate()
	room.add_child(far_target)
	for enemy in [target, far_target]:
		enemy.health.max_health = 2000
		enemy.health.current_health = 2000
	target.global_position = user.global_position + Vector2(96, 0)
	far_target.global_position = user.global_position + Vector2(160, 0)

	# Огненный шар: снаряд, радиус 1 клетка, поджог.
	var fireball := SkillLibrary.create(SkillLibrary.FIREBALL)
	var hp_before: int = target.health.current_health
	fireball.use(user)
	_check(fireball.current_cooldown > 0.0, "fireball use must start its cooldown")
	var projectile = null
	for child in room.get_children():
		if child is SkillProjectile:
			projectile = child
	_check(projectile != null, "fireball must spawn a projectile")
	if projectile != null:
		_check((projectile.collision_mask & ProjectileWallRule.ROOM_WALL_LAYER) != 0,
			"skill projectiles must listen to room wall layer 128")
	if projectile != null:
		projectile.global_position = target.global_position
		projectile._explode()
	_check(target.health.current_health == hp_before - fireball.damage_for(user),
		"fireball blast must deal player-scaled damage")
	_check(target.is_burning(), "fireball blast must apply burn")
	_check(absf(target.burn_dps() - user.stats.damage * 0.25) < 0.001,
		"burn must deal 25% of player damage per second")

	# Ледяной взмах: 3 клетки, обычный урон и обморожение.
	target.remove_burn()
	var ice := SkillLibrary.create(SkillLibrary.ICE_SLASH)
	hp_before = target.health.current_health
	ice.use(user)
	_check(target.health.current_health == hp_before - ice.damage_for(user),
		"ice slash must deal player-scaled damage")
	_check(target.is_chilled(), "ice slash must apply chill")

	# Сила земли: радиус 2 клетки, не задевает цель на 160px.
	target.remove_chill()
	var earth := SkillLibrary.create(SkillLibrary.EARTH_PULSE)
	hp_before = target.health.current_health
	var far_hp_before: int = far_target.health.current_health
	earth.use(user)
	_check(target.health.current_health == hp_before - earth.damage_for(user),
		"earth pulse must deal player-scaled damage inside 2 cells")
	_check(far_target.health.current_health == far_hp_before,
		"earth pulse must not hit enemies outside 2 cells")

	# На втором уровне радиус растёт до 2.5 клеток и достаёт цель на 160px.
	earth.upgrade()
	earth.reset_cooldown()
	far_hp_before = far_target.health.current_health
	earth.use(user)
	_check(far_target.health.current_health == far_hp_before - earth.damage_for(user),
		"upgraded earth pulse radius must reach 2.5 cells")

	# Рывок ветра: урон только после завершения, одна цель = базовый урон.
	var wind_target = enemy_scene.instantiate()
	room.add_child(wind_target)
	wind_target.health.max_health = 2000
	wind_target.health.current_health = 2000
	wind_target.global_position = user.global_position + Vector2(64, 0)
	var wind := SkillLibrary.create(SkillLibrary.WIND_DASH)
	var wind_hp_before: int = wind_target.health.current_health
	wind.use(user)
	for i in range(4):
		user._update_dash(0.03)
	_check(wind_target.health.current_health == wind_hp_before,
		"wind dash must deal no damage while dashing")
	for i in range(4):
		user._update_dash(0.03)
	# Три врага стоят на траектории рывка: урон умножается на их количество.
	_check(wind_target.health.current_health == wind_hp_before - wind.damage_for(user, 3),
		"wind dash must multiply player-scaled damage by the number of enemies hit")

	# Огненные путы: урон по области базовой атаки, обездвиживание и исчезновение.
	wind_target.global_position = Vector2(2000, 2000)
	target.remove_burn()
	target.remove_chill()
	user.global_position = Vector2.ZERO
	target.global_position = Vector2(48, 0)
	var bind := SkillLibrary.create(SkillLibrary.FIRE_BIND)
	var bind_hp: int = target.health.current_health
	bind.use(user)
	_check(target.health.current_health == bind_hp - bind.damage_for(user),
		"fire bind must damage enemies inside basic attack range")
	_check(target.is_rooted(), "fire bind must root enemies")
	_check(user.health._invincibility_timer >= 0.9,
		"fire bind must make the player invincible for one second")
	_check(user._invisibility_tween != null,
		"fire bind must start the invisibility effect")

	# Ледяное копьё: останавливается на первом враге и отбрасывает игрока назад.
	target.remove_burn()
	target.remove_chill()
	user.global_position = Vector2.ZERO
	target.global_position = Vector2(96, 0)
	var lance := SkillLibrary.create(SkillLibrary.ICE_LANCE)
	var lance_hp: int = target.health.current_health
	lance.use(user)
	_check(user.is_dashing, "ice lance must start a dash")
	_check(user._dash_trail_color == Elements.color(Elements.ICE),
		"ice lance dash trail must be ice blue, not wind green")
	var lance_guard := 0
	while user.is_dashing and lance_guard < 20:
		user._update_dash(0.03)
		lance_guard += 1
	_check(not user.is_dashing, "ice lance must stop after hitting an enemy")
	_check(target.health.current_health == lance_hp - lance.damage_for(user),
		"ice lance must deal player-scaled damage to the first enemy")
	_check(user.knockback_velocity.x < -0.1,
		"ice lance must bounce the player backwards")

	# Торнадо: тянет врагов за собой и наносит урон раз в полсекунды.
	target.remove_burn()
	target.remove_chill()
	user.global_position = Vector2.ZERO
	target.global_position = Vector2(220, 0)
	var tornado := SkillLibrary.create(SkillLibrary.TORNADO)
	var tornado_hp: int = target.health.current_health
	tornado.use(user)
	var tornado_script = load("res://scripts/skills/tornado_effect.gd")
	var tornado_effect = null
	for child in room.get_children():
		if child.get_script() == tornado_script:
			tornado_effect = child
	_check(tornado_effect != null, "tornado must spawn a moving effect")
	if tornado_effect != null:
		for i in range(6):
			tornado_effect._physics_process(0.1)
		_check(target.health.current_health < tornado_hp,
			"tornado must damage enemies inside its radius")
		_check(target.knockback_velocity.length() > 0.1,
			"tornado must pull enemies with it")
		tornado_effect.queue_free()

	# Стена: блокирует снаряды слоем 128, затем летит и сбивает врагов.
	target.remove_burn()
	target.remove_chill()
	user.global_position = Vector2.ZERO
	user.set("aim_direction", Vector2.RIGHT)
	target.global_position = Vector2(200, 0)
	var wall := SkillLibrary.create(SkillLibrary.EARTH_WALL)
	var wall_hp: int = target.health.current_health
	wall.use(user)
	var wall_script = load("res://scripts/skills/earth_wall_effect.gd")
	var wall_effect = null
	for child in room.get_children():
		if child.get_script() == wall_script:
			wall_effect = child
	_check(wall_effect != null, "earth wall must spawn a wall")
	if wall_effect != null:
		_check((wall_effect.collision_layer & ProjectileWallRule.ROOM_WALL_LAYER) != 0,
			"earth wall must block enemy projectiles on the room wall layer")
		wall_effect._physics_process(1.01)
		_check(not wall_effect._charging, "earth wall must fly forward after one second")
		for i in range(4):
			wall_effect._physics_process(0.05)
		_check(target.health.current_health == wall_hp - wall.damage_for(user),
			"flying earth wall must deal player-scaled damage")
		_check(target.knockback_velocity.x > 0.1,
			"flying earth wall must push enemies forward")
		wall_effect.queue_free()

	room.free()


## Рывок ветра проходит сквозь врагов, но камни и стены комнаты обязаны его
## останавливать.
func _check_dash_stops_at_solids() -> void:
	var player_scene: PackedScene = load("res://scenes/player.tscn")
	if player_scene == null:
		_check(false, "dash wall check requires the player scene")
		return

	var props := Node2D.new()
	root.add_child(props)
	# Четыре стены комнаты: отдельный слой границ (128).
	# На слое 8 лежат тела врагов — стенами они больше не являются.
	var wall_specs := [
		[Vector2(2000, 2000), Vector2(16, 600)],
		[Vector2(-2000, 2000), Vector2(16, 600)],
		[Vector2(0, -2000), Vector2(600, 16)],
		[Vector2(0, 2000), Vector2(600, 16)],
	]
	for spec in wall_specs:
		_add_static_box(props, spec[0], spec[1], 128)
	# Камень на пути рывка (слой препятствий 16) должен его остановить.
	_add_static_box(props, Vector2(3130, -3000), Vector2(64, 200), 16)

	# Даём физическому движку зарегистрировать новые тела.
	await physics_frame
	await physics_frame

	var user = player_scene.instantiate()
	root.add_child(user)
	# [сторона, старт, направление, ось, предел центра, знак движения]
	var cases := [
		["right", Vector2(1744, 2000), Vector2.RIGHT, "x", 1976.0, 1.0],
		["left", Vector2(-1744, 2000), Vector2.LEFT, "x", -1976.0, -1.0],
		["up", Vector2(0, -1744), Vector2.UP, "y", -1976.0, -1.0],
		["down", Vector2(0, 1744), Vector2.DOWN, "y", 1976.0, 1.0],
	]
	for dash_case in cases:
		user.global_position = dash_case[1]
		user.set("aim_direction", dash_case[2])
		var start: float = dash_case[1].x if dash_case[3] == "x" else dash_case[1].y
		var forward: float = dash_case[5]
		var wind := SkillLibrary.create(SkillLibrary.WIND_DASH)
		wind.use(user)
		var guard := 0
		var extreme: float = start
		while user.is_dashing and guard < 60:
			user._update_dash(0.016)
			var value: float = user.global_position.x if dash_case[3] == "x" else user.global_position.y
			extreme = maxf(extreme, value) if forward > 0.0 else minf(extreme, value)
			guard += 1
		var limit: float = dash_case[4]
		var stopped: bool = extreme <= limit + 1.0 if forward > 0.0 else extreme >= limit - 1.0
		_check(stopped,
			"wind dash must be stopped by the %s room wall (%.1f -> %.1f)"
			% [dash_case[0], start, extreme])
		var advanced: bool = extreme >= start + 64.0 if forward > 0.0 else extreme <= start - 64.0
		_check(advanced, "wind dash must still reach the %s wall before stopping" % dash_case[0])
		_check(not user.is_dashing, "wind dash must end after hitting the %s wall" % dash_case[0])

	# Камень (слой 16) останавливает рывок так же, как стена: игрок должен
	# упереться в его левую грань, а не проскочить насквозь.
	var rock_mask_before: int = user.collision_mask
	user.global_position = Vector2(3000, -3000)
	user.set("aim_direction", Vector2.RIGHT)
	var obstacle_wind := SkillLibrary.create(SkillLibrary.WIND_DASH)
	obstacle_wind.use(user)
	var obstacle_guard := 0
	while user.is_dashing and obstacle_guard < 60:
		user._update_dash(0.016)
		obstacle_guard += 1
	var rock_limit: float = 3130.0 - 32.0 - 16.0
	_check(user.global_position.x <= rock_limit + 0.5,
		"wind dash must be stopped by a solid obstacle (x %.1f <= %.1f)"
		% [user.global_position.x, rock_limit])
	_check(user.global_position.x >= 3000.0 + 64.0,
		"wind dash must still advance before hitting the obstacle")
	_check(not user.is_dashing, "wind dash must end after hitting an obstacle")
	_check(user.collision_mask == rock_mask_before,
		"dash must restore collision mask after hitting an obstacle")
	_check(absf(user.global_position.y + 3000.0) < 0.5,
		"wind dash must not drift sideways when stopped by an obstacle")

	# Страховка от просачивания: если тело оказалось внутри камня (сетевой
	# снапшот, смена комнаты), физический кадр возвращает его на безопасную
	# сторону, а не оставляет внутри препятствия.
	user.global_position = Vector2(3000, -3000)
	for i in range(12):
		user.velocity = Vector2(1200, 0)
		user.move_and_slide()
		user._guard_solid_overlap()
	var safe_x: float = user.global_position.x
	_check(safe_x <= rock_limit + 1.0,
		"safe point before the rock must stay outside it (x %.1f)" % safe_x)
	user.global_position = Vector2(3130, -3000)
	user._guard_solid_overlap()
	_check(user.global_position.x <= rock_limit + 1.0,
		"embedded player must return to the safe side of the rock (x %.1f)"
		% user.global_position.x)

	# В свободном пространстве рывок не должен сдвигать игрока вбок.
	user.global_position = Vector2(3000, -2000)
	user.set("aim_direction", Vector2.RIGHT)
	var free_wind := SkillLibrary.create(SkillLibrary.WIND_DASH)
	free_wind.use(user)
	var free_guard := 0
	while user.is_dashing and free_guard < 60:
		user._update_dash(0.016)
		free_guard += 1
	_check(absf(user.global_position.x - (3000.0 + 256.0)) < 0.5,
		"wind dash in open space must land exactly 4 cells away")
	_check(absf(user.global_position.y + 2000.0) < 0.5,
		"wind dash must not drift sideways in open space")

	props.free()
	user.free()


func _add_static_box(parent: Node, at: Vector2, size: Vector2, layer: int) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	body.global_position = at
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	shape.shape = rect
	body.add_child(shape)
	parent.add_child(body)
	return body


## Обычное движение (не рывок) тоже должно упираться в камень: и игрок,
## и враг останавливаются у его грани, а не проходят насквозь.
func _check_obstacles_block_movement() -> void:
	var props := Node2D.new()
	root.add_child(props)
	var rock = load("res://scenes/obstacles/rock.tscn").instantiate()
	rock.global_position = Vector2(400, 0)
	props.add_child(rock)

	var walker = load("res://scenes/player.tscn").instantiate()
	walker.global_position = Vector2.ZERO
	walker.set_physics_process(false)
	props.add_child(walker)

	var pursuer = load("res://scenes/enemies/Enemy.tscn").instantiate()
	pursuer.global_position = Vector2.ZERO
	pursuer.set_physics_process(false)
	props.add_child(pursuer)

	# Даём физическому движку зарегистрировать тела.
	await physics_frame
	await physics_frame

	for i in range(180):
		walker.velocity = Vector2(1200, 0)
		walker.move_and_slide()
	var player_limit: float = 400.0 - 32.0 - 16.0
	_check(walker.global_position.x <= player_limit + 1.0,
		"player walking must stop at a rock (%.1f <= %.1f)"
		% [walker.global_position.x, player_limit])
	_check(walker.global_position.x >= player_limit - 24.0,
		"player walking must reach the rock before stopping")

	for i in range(240):
		pursuer.velocity = Vector2(900, 0)
		pursuer.move_and_slide()
	var enemy_limit: float = 400.0 - 32.0 - 15.0
	_check(pursuer.global_position.x <= enemy_limit + 1.0,
		"enemy walking must stop at a rock (%.1f <= %.1f)"
		% [pursuer.global_position.x, enemy_limit])
	_check(pursuer.global_position.x >= enemy_limit - 24.0,
		"enemy walking must reach the rock before stopping")

	props.free()


func _check_special_rooms_no_enemies() -> void:
	_map.use_procedural_generator = true
	var checked := 0
	for floor_index in [1, 2, 3]:
		for seed_value in range(30):
			_map.generation_seed = seed_value
			_map.floor_index = floor_index
			_map.generate_map()
			for pos in _map.rooms:
				var data: Dictionary = _map.rooms[pos]
				var domain_type := String(data.get("domain_type", ""))
				if not (domain_type in ["SHOP", "TREASURE"]):
					continue
				var room = _instantiate_room(String(data.get("type", "normal")), pos)
				if room == null:
					continue
				room.setup(data)
				_check(room.active_enemies == 0, "%s room must not spawn enemies" % domain_type)
				var enemy_children := 0
				for child in room.get_children():
					if child.is_in_group("enemy"):
						enemy_children += 1
				_check(enemy_children == 0, "%s room must contain no enemy nodes" % domain_type)
				room.free()
				checked += 1
				if checked >= 8:
					break
			if checked >= 8:
				break
		if checked >= 8:
			break
	_check(checked > 0, "must find at least one SHOP/TREASURE room to verify")

## Сокровищница содержит 2-3 предмета-подбиралки, и каждый выдаёт предмет.
func _check_treasure_pickups() -> void:
	_map.use_procedural_generator = true
	_map.generation_seed = 0
	_map.floor_index = 1
	_map.generate_map()
	var treasure_data: Dictionary = {}
	for pos in _map.rooms:
		var data: Dictionary = _map.rooms[pos]
		if String(data.get("domain_type", "")) == "TREASURE" and (data.get("items", []) as Array).size() >= 2:
			treasure_data = data
			break
	_check(not treasure_data.is_empty(), "smoke floor must contain a TREASURE room with loot")
	if treasure_data.is_empty():
		return
	var room = _instantiate_room(String(treasure_data.get("type", "normal")), _map.current_room_pos)
	if room == null:
		_check(false, "TREASURE room scene must instantiate")
		return
	room.setup(treasure_data)
	var pickups: Array = []
	for feature in room.features:
		if String(feature.feature_kind) == "pickup":
			pickups.append(feature)
	_check(pickups.size() >= 2, "TREASURE room must spawn 2-3 pickup features")
	if not pickups.is_empty():
		var player_scene: PackedScene = load("res://scenes/player.tscn")
		var player = player_scene.instantiate()
		player.add_to_group("player")
		root.add_child(player)
		var before := 0
		for item_id in player.items:
			before += int(player.items[item_id])
		pickups[0]._on_body_entered(player)
		var after := 0
		for item_id in player.items:
			after += int(player.items[item_id])
		_check(after == before + 1, "treasure pickup must grant exactly one item")
		player.free()
	room.free()

## Сундук всегда выдаёт случайный предмет вместе с монетами.
func _check_chest_always_gives_item() -> void:
	var scene: PackedScene = load("res://scenes/player.tscn")
	if scene == null:
		_check(false, "player.tscn must load for chest check")
		return
	var player = scene.instantiate()
	root.add_child(player)
	var game_manager = root.get_node_or_null("/root/GameManager")
	if game_manager == null:
		_check(false, "GameManager autoload must be available for chest check")
		player.free()
		return
	var feature_script = load("res://scripts/room_feature.gd")

	# Без ключа сундук остаётся на месте.
	game_manager.keys = 0
	var locked = feature_script.new()
	locked.setup("chest", {"item_id": "smoke_chest_locked", "value": 1, "rarity": "common"})
	_check(not locked._try_open_chest(player), "chest must not open without a key")
	_check(not locked._used, "locked chest must remain unused")
	locked.free()

	var gold_before: int = game_manager.gold
	var keys_before: int = game_manager.get_key_count()
	game_manager.add_key(5)
	for i in range(5):
		var feature = feature_script.new()
		feature.setup("chest", {"item_id": "smoke_chest_%d" % i, "value": 1, "rarity": "common"})
		_check(feature._try_open_chest(player), "chest must open when a key is available")
		_check(feature.is_opened(), "opened chest must stay opened")
		# Первые 0.5 секунды левитирующий предмет нельзя забрать случайно.
		feature._collect_chest_loot(player)
		_check(feature.is_loot_available(), "chest loot must stay locked for 0.5s")
		feature._loot_ready_at_ms = 0
		feature._collect_chest_loot(player)
		_check(not feature.is_loot_available(), "opened chest loot must be taken on contact")
		_check(feature.is_opened(), "chest must remain opened after loot is taken")
		feature.free()
	_check(game_manager.gold > gold_before, "chest must grant coins")
	_check(game_manager.get_key_count() == keys_before,
		"each opened chest must consume exactly one key")
	var total := 0
	for item_id in player.items:
		total += int(player.items[item_id])
	_check(total == 5, "every chest must grant an item (5 chests -> 5 items, got %d)" % total)

	# Клиент видит открытый сундук и левитирующий предмет, а после подбора
	# хоста предмет исчезает, но сам сундук остаётся открытым.
	var mirror = feature_script.new()
	mirror.setup("chest", {"item_id": "smoke_chest_mirror", "value": 1, "rarity": "common"})
	mirror.network_open("smoke_mirror_item")
	_check(mirror.is_opened(), "client chest must show the host opened state")
	_check(mirror.is_loot_available(), "client chest must show levitating loot")
	mirror.network_take_loot()
	_check(not mirror.is_loot_available(), "client loot must disappear after host pickup")
	_check(mirror.is_opened(), "client chest must stay opened after loot pickup")
	mirror.free()
	player.free()


## Динамический сундук должен переживать выгрузку комнаты и не возрождаться после открытия.
func _check_reward_chest_persists() -> void:
	var scene: PackedScene = load("res://scenes/rooms/room_start.tscn")
	if scene == null:
		_check(false, "room_start.tscn must load for reward chest persistence check")
		return
	var data: Dictionary = _map.get_room_data(_map.starting_room).duplicate(true)
	data["items"] = []
	data["enemies"] = []
	data["npcs"] = []
	data["obstacles"] = []
	if not data.has("doors"):
		data["doors"] = {}

	var first = scene.instantiate()
	root.add_child(first)
	first.room_position = Vector2i(3, 3)
	first.setup(data)
	var chest = first.spawn_reward_chest_at(Vector2.ZERO)
	_check(chest != null, "reward chest must spawn immediately")
	_check((data["items"] as Array).size() == 1, "reward chest must be saved in room data")
	var chest_id: String = String((data["items"] as Array)[0].get("item_id", ""))
	first.free()

	var second = scene.instantiate()
	root.add_child(second)
	second.room_position = Vector2i(3, 3)
	second.setup(data)
	_check(second.features.size() == 1, "reward chest must be restored after re-entering the room")
	second.free()

	_map.mark_item_claimed(chest_id)
	var third = scene.instantiate()
	root.add_child(third)
	third.room_position = Vector2i(3, 3)
	third.setup(data)
	_check(third.features.size() == 0, "opened reward chest must not respawn")
	third.free()


## Поведение новых врагов: симулируем _physics_process вручную на первом кадре.
func _check_new_enemies() -> void:
	var tree := root.get_tree()
	var room := Node2D.new()
	root.add_child(room)
	var player := Node2D.new()
	player.add_to_group("player")
	room.add_child(player)
	player.global_position = Vector2(400, 300)

	# Стрелковый: держит дистанцию 3–4 клетки и стреляет после замаха.
	var shooter = load("res://scenes/enemies/ShootingEnemy.tscn").instantiate()
	room.add_child(shooter)
	shooter.global_position = player.global_position + Vector2(224, 0)
	for i in range(40):
		shooter._physics_process(0.1)
	var bullets := tree.get_nodes_in_group("enemy_bullet")
	_check(bullets.size() >= 1, "shooting enemy must fire a bullet within 4s")
	if bullets.size() > 0:
		_check(bullets[0].damage == 8, "bullet damage must be 8")
		_check(bullets[0].collision_layer == 32, "bullet must live on layer 32")
		_check((bullets[0].collision_mask & 128) != 0, "bullet must stop at room walls")
		_check((bullets[0].collision_mask & 8) == 0, "bullet must not hit enemy bodies")
	var shooter_dist: float = shooter.global_position.distance_to(player.global_position)
	_check(shooter_dist >= 160.0 and shooter_dist <= 290.0,
		"shooter must keep 3-4 cell distance (got %.0f px)" % shooter_dist)

	# Оглушение останавливает перебежки стрелка, но не стрельбу.
	shooter.knockback_velocity = Vector2.ZERO
	var stunned_pos: Vector2 = shooter.global_position
	shooter.apply_stun(0.6)
	shooter._winding_up = false
	shooter._windup_left = 0.0
	shooter._fire_timer = 0.0
	var bullets_before_stun: int = tree.get_nodes_in_group("enemy_bullet").size()
	for i in range(4):
		shooter._physics_process(0.1)
	_check(shooter.global_position.distance_to(stunned_pos) < 1.0,
		"stunned shooter must stop moving")
	for i in range(5):
		shooter._physics_process(0.1)
	var bullets_after_stun: int = tree.get_nodes_in_group("enemy_bullet").size()
	_check(bullets_after_stun > bullets_before_stun,
		"stunned shooter must keep shooting")

	# Прыгун: прыжком сокращает дистанцию до игрока.
	var jumper = load("res://scenes/enemies/JumpingEnemy.tscn").instantiate()
	room.add_child(jumper)
	jumper.global_position = player.global_position + Vector2(320, 0)
	var jump_start_dist: float = jumper.global_position.distance_to(player.global_position)
	var jumper_mask_before: int = jumper.collision_mask
	jumper._start_jump(player)
	_check((jumper.collision_mask & 16) == 0,
		"jumping enemy must ignore obstacle layer while airborne")
	_check((jumper.collision_mask & 128) != 0,
		"jumping enemy must still collide with room walls while airborne")
	# Один прыжок длится 0.5 с: 6 кадров по 0.1 с гарантируют приземление.
	for i in range(6):
		jumper._physics_process(0.1)
	var jump_end_dist: float = jumper.global_position.distance_to(player.global_position)
	_check(jump_end_dist < jump_start_dist - 60.0,
		"jumping enemy must close distance with a jump (%.0f -> %.0f)" % [jump_start_dist, jump_end_dist])
	_check(jumper.collision_mask == jumper_mask_before,
		"jumping enemy must restore obstacle collision after landing")

	# Оглушение в прыжке замораживает движение, но не отменяет сам прыжок.
	jumper.global_position = player.global_position + Vector2(320, 0)
	jumper.knockback_velocity = Vector2.ZERO
	jumper._start_jump(player)
	jumper.apply_stun(0.3)
	var air_pos: Vector2 = jumper.global_position
	jumper._physics_process(0.1)
	_check(jumper.global_position.distance_to(air_pos) < 1.0,
		"stunned jumper must freeze mid-jump")
	jumper._physics_process(0.2)
	_check(jumper.global_position.distance_to(air_pos) > 1.0,
		"jumper must resume the jump after the stun")

	# Хаотичный: случайные перебежки, а при игроке рядом — рывок к нему.
	var chaos = load("res://scenes/enemies/ChaoticEnemy.tscn").instantiate()
	room.add_child(chaos)
	chaos.global_position = player.global_position + Vector2(400, 0)
	var chaos_start: Vector2 = chaos.global_position
	for i in range(40):
		chaos._physics_process(0.1)
	_check(chaos.global_position.distance_to(chaos_start) > 10.0,
		"chaotic enemy must make random dashes")
	chaos.global_position = player.global_position + Vector2(-96, 0)
	chaos._dash_timer = 0.0
	chaos._dash_time_left = 0.0
	var chaos_before_x: float = chaos.global_position.x
	for i in range(3):
		chaos._physics_process(0.1)
	_check(chaos.global_position.x > chaos_before_x + 30.0,
		"chaotic enemy must dash toward a nearby player")
	var wall_margin: float = RoomGrid.CELL_SIZE * 0.5
	chaos.global_position = Vector2(-RoomGrid.ROOM_WIDTH * 0.5 + wall_margin, player.global_position.y)
	_check(chaos.avoid_wall_direction(Vector2.LEFT) == Vector2.ZERO,
		"chaotic enemy near a wall must cancel a dash into it")

	# Бомбер: зажигает запал рядом с целью и взрывается, нанося урон по площади.
	# На время проверки подменяем игрока приёмником урона.
	player.remove_from_group("player")
	var probe := DamageProbe.new()
	probe.add_to_group("player")
	room.add_child(probe)
	probe.global_position = player.global_position
	var bomber = load("res://scenes/enemies/BomberEnemy.tscn").instantiate()
	room.add_child(bomber)
	bomber.global_position = probe.global_position + Vector2(80, 0)
	bomber._physics_process(0.1)
	_check(bomber.is_fuse_lit(), "bomber must light its fuse near the player")
	var blast_damage: int = bomber.scaled_damage(24)
	for i in range(12):
		bomber._physics_process(0.1)
		if bomber.is_queued_for_deletion():
			break
	_check(bomber.is_queued_for_deletion(), "bomber must self-destruct after its fuse")
	_check(probe.environment_damage == blast_damage,
		"bomber explosion must damage a nearby player (%d)" % probe.environment_damage)
	probe.remove_from_group("player")
	room.remove_child(probe)
	probe.free()
	player.add_to_group("player")

	# Лекарь: лечит раненого союзника в радиусе трёх клеток.
	var patient = load("res://scenes/enemies/Enemy.tscn").instantiate()
	room.add_child(patient)
	patient.global_position = player.global_position + Vector2(-250, 0)
	patient.health.current_health = 40
	var healer = load("res://scenes/enemies/HealerEnemy.tscn").instantiate()
	room.add_child(healer)
	healer.global_position = patient.global_position + Vector2(64, 0)
	healer._heal_timer = 0.0
	for i in range(10):
		healer._physics_process(0.1)
	_check(patient.health.current_health > 40,
		"healer must heal a wounded ally within three cells")
	_check(patient.health.current_health <= 60,
		"healer must not overheal past its heal amount")

	# Таран: после замаха переходит в рывок и быстро сокращает дистанцию.
	var charger = load("res://scenes/enemies/ChargerEnemy.tscn").instantiate()
	room.add_child(charger)
	charger.global_position = player.global_position + Vector2(250, 0)
	charger._physics_process(0.1)
	_check(not charger.is_charging(), "charger must wind up before dashing")
	for i in range(8):
		charger._physics_process(0.1)
		if charger.is_charging():
			break
	_check(charger.is_charging(), "charger must enter a dash after the windup")
	if charger.is_charging():
		_check(charger.contact_hitbox.damage == charger.scaled_damage(16),
			"charger dash must use its stronger contact damage")
	var dash_start: Vector2 = charger.global_position
	for i in range(5):
		charger._physics_process(0.1)
	_check(charger.global_position.distance_to(dash_start) > 100.0,
		"charger must cover distance during its dash")
	_check(not charger.is_charging(), "charger dash must end in recovery")

	# Призыватель: после замаха вызывает миньонов и не превышает лимит.
	var summoner = load("res://scenes/enemies/SummonerEnemy.tscn").instantiate()
	room.add_child(summoner)
	summoner.global_position = player.global_position + Vector2(250, 0)
	summoner._summon_timer = 0.0
	var minions_before: int = tree.get_nodes_in_group("summoned_minion").size()
	for i in range(12):
		summoner._physics_process(0.1)
	var minions_after: int = tree.get_nodes_in_group("summoned_minion").size()
	_check(minions_after > minions_before,
		"summoner must call minions after its windup")
	_check(summoner.alive_minion_count() >= 1,
		"summoner must track its living minions")
	_check(summoner.alive_minion_count() <= 4,
		"summoner must not exceed its minion cap")

	# Вертушка: выпускает круговой залп ровно из восьми пуль.
	var spinner = load("res://scenes/enemies/SpinnerEnemy.tscn").instantiate()
	room.add_child(spinner)
	spinner.global_position = player.global_position + Vector2(240, 0)
	spinner._fire_timer = 0.0
	var bullets_before: int = tree.get_nodes_in_group("enemy_bullet").size()
	for i in range(10):
		spinner._physics_process(0.1)
	var bullets_after: int = tree.get_nodes_in_group("enemy_bullet").size()
	_check(bullets_after - bullets_before == 8,
		"spinner must fire an eight-bullet ring (got %d)" % (bullets_after - bullets_before))

	room.free()


## Три босса: отдельные сцены/спрайты, одинаковый контактный урон и
## выбор сцены по этажу. Сфера boss2 живёт на пулевом слое.
func _check_boss_variants() -> void:
	var expected := {
		1: "res://scenes/enemies/Boss1.tscn",
		2: "res://scenes/enemies/Boss2.tscn",
		3: "res://scenes/enemies/Boss3.tscn",
	}
	for floor_index in expected:
		var path := String(expected[floor_index])
		var scene: PackedScene = load(path)
		_check(scene != null, "boss scene %s must load" % path.get_file())
		if scene == null:
			continue
		var boss = scene.instantiate()
		_check(int(boss.contact_damage) == 25,
			"boss %d contact damage must match the other bosses (25)" % floor_index)
		var health = boss.get_node_or_null("HealthComponent")
		_check(health != null and int(health.max_health) == 700,
			"boss %d must have 700 HP" % floor_index)
		var sprite := boss.get_node_or_null("Sprite2D") as Sprite2D
		_check(sprite != null and sprite.texture != null,
			"boss %d must have a sprite" % floor_index)
		if sprite != null and sprite.texture != null:
			_check(String(sprite.texture.resource_path).ends_with("boss%d.png" % floor_index),
				"boss %d must use its own sprite" % floor_index)
		_check(boss.stun_immune,
			"boss %d must be immune to attack stun" % floor_index)
		boss.apply_stun(1.0)
		_check(not boss.is_stunned(),
			"boss %d must not be stunned by regular attacks" % floor_index)
		boss.free()

	var room_scene: PackedScene = load("res://scenes/rooms/room_boss.tscn")
	var room = room_scene.instantiate()
	for floor_index in expected:
		var scene: PackedScene = room.boss_scene_for_floor(floor_index)
		_check(scene != null and scene.resource_path == String(expected[floor_index]),
			"floor %d must select its own boss scene" % floor_index)
	room.free()

	var orb = load("res://scripts/boss_orb.gd").new()
	root.add_child(orb)
	orb.setup(Vector2.RIGHT, 260.0, 20, Color.WHITE, 10.0)
	_check(int(orb.damage) == 20, "boss2 orb base damage must be 20")
	_check(int(orb.collision_layer) == 32, "boss2 orb must live on the bullet layer")
	_check((int(orb.collision_mask) & 128) != 0, "boss2 orb must stop at room walls")
	_check((int(orb.collision_mask) & 16) != 0, "boss2 orb must stop at obstacles")
	orb.free()

	var laser = load("res://scripts/boss_laser.gd").new()
	root.add_child(laser)
	laser.setup(Vector2.RIGHT, 30, Color.WHITE, 15.0)
	_check(int(laser.damage) == 30, "boss3 laser base damage must be 30")
	_check(int(laser.collision_layer) == 32, "boss3 laser must live on the bullet layer")
	_check((int(laser.collision_mask) & 2) != 0, "boss3 laser must hit the player hurtbox")
	laser.free()

	var debris = load("res://scripts/boss_debris.gd").new()
	root.add_child(debris)
	debris.setup(0.0, 20, 0.2)
	_check(int(debris.damage) == 20, "boss3 debris base damage must be 20")
	_check((int(debris.collision_mask) & 16) != 0, "boss3 debris must stop at obstacles")
	_check((int(debris.collision_mask) & 128) != 0, "boss3 debris must stop at room walls")
	debris.free()


## Полный цикл атак boss2: каждая атака запускается и возвращает босса в
## кулдаун. Сферы проверяются по количеству созданных снарядов.
func _check_boss2_attacks() -> void:
	var room := Node2D.new()
	root.add_child(room)
	var player := Node2D.new()
	player.add_to_group("player")
	room.add_child(player)
	player.global_position = Vector2(400.0, 0.0)

	var boss = load("res://scenes/enemies/Boss2.tscn").instantiate()
	room.add_child(boss)
	boss.global_position = Vector2.ZERO
	_check(boss.sprite != null and boss.sprite.texture != null,
		"boss2 must initialise its sprite in the scene tree")

	boss._start_vanish()
	for i in range(120):
		boss._physics_process(0.02)
	_check(int(boss._state) == 0, "boss2 vanish must finish and return to cooldown")

	boss._start_orbs()
	for i in range(100):
		boss._physics_process(0.02)
	var orb_script = load("res://scripts/boss_orb.gd")
	var orb_count := 0
	for child in room.get_children():
		if child.get_script() == orb_script:
			orb_count += 1
	_check(orb_count == 3, "boss2 must fire exactly three homing orbs")
	_check(int(boss._state) == 0, "boss2 orbs attack must return to cooldown")

	boss._start_spin_windup()
	for i in range(110):
		boss._physics_process(0.02)
	_check(int(boss._state) == 6, "boss2 spinner must enter flight after 2 seconds")
	for i in range(320):
		boss._physics_process(0.02)
	_check(int(boss._state) == 0, "boss2 spinner must end after 6 seconds of flight")

	boss._start_summon()
	for i in range(50):
		boss._physics_process(0.02)
	_check(int(boss._state) == 0, "boss2 summon must return to cooldown")

	room.free()


## Полный цикл атак boss3: рычание с падающими микросхемами, три лазера
## и серия из 5–7 прыжков с четырьмя лазерами после каждого приземления.
func _check_boss3_attacks() -> void:
	var room := Node2D.new()
	root.add_child(room)
	var player := Node2D.new()
	player.add_to_group("player")
	room.add_child(player)
	player.global_position = Vector2(320.0, 0.0)

	var boss = load("res://scenes/enemies/Boss3.tscn").instantiate()
	room.add_child(boss)
	boss.global_position = Vector2.ZERO
	_check(boss.sprite != null and boss.sprite.texture != null,
		"boss3 must initialise its sprite in the scene tree")

	boss._start_roar()
	for i in range(260):
		boss._physics_process(0.02)
		if int(boss._state) == 0:
			break
	_check(int(boss._state) == 0, "boss3 roar must finish and return to cooldown")
	_check(int(boss.debris_spawned) > 0, "boss3 roar must drop microchip debris")
	_check(_count_script(room, load("res://scripts/boss_debris.gd")) > 0,
		"boss3 roar must add debris to the room")

	boss._start_lasers()
	for i in range(220):
		boss._physics_process(0.02)
		if int(boss._state) == 0:
			break
	_check(int(boss._state) == 0, "boss3 laser attack must return to cooldown")
	_check(int(boss.lasers_fired) == 3, "boss3 must fire exactly three lasers")

	boss._start_jump_sequence()
	for i in range(1000):
		boss._physics_process(0.02)
		if int(boss._state) == 0:
			break
	_check(int(boss._state) == 0, "boss3 jump sequence must return to cooldown")
	_check(int(boss.jumps_done) >= 5 and int(boss.jumps_done) <= 7,
		"boss3 must jump between five and seven times")
	_check(int(boss.lasers_fired) == 3 + int(boss.jumps_done) * 4,
		"boss3 must release four lasers after every landing")

	room.free()


## После босса третьего этажа: экран выбора, продолжение без сброса забега.
## Сложность забега должна доходить до генератора: тот же этаж и seed на
## сложности 10 содержит больше врагов, но не больше 20 в комнате.
func _check_enemy_counts_follow_difficulty() -> void:
	var game_manager = root.get_node_or_null("/root/GameManager")
	_check(game_manager != null, "GameManager must be available for enemy difficulty check")
	if game_manager == null:
		return
	var saved_floor: int = game_manager.current_floor
	var saved_time: float = game_manager.run_time
	var saved_seed: int = _map.generation_seed
	var saved_floor_index: int = _map.floor_index
	var saved_mode: bool = _map.use_procedural_generator

	game_manager.stop_run_timer()
	game_manager.set_floor(1)
	game_manager.set_run_time(0.0)
	_map.use_procedural_generator = true
	_map.generation_seed = 0
	_map.floor_index = 3
	_map.generate_map()
	var soft := _enemy_count_stats()
	game_manager.set_run_time(600.0)
	_check(is_equal_approx(game_manager.get_difficulty(), 10.0),
		"ten minutes of run time must reach difficulty 10")
	_map.generate_map()
	var hard := _enemy_count_stats()

	_check(int(soft.get("rooms", 0)) > 0 and int(hard.get("rooms", 0)) > 0,
		"enemy difficulty check must sample normal rooms")
	_check(int(soft.get("max_normal", 0)) <= 6,
		"starting normal room must not exceed 6 enemies")
	_check(int(soft.get("max_shaped", 0)) <= 10,
		"starting big/L/long room must not exceed 10 enemies")
	_check(int(hard.get("max", 0)) <= 20,
		"difficulty 10 must never exceed 20 enemies per room")
	_check(int(hard.get("total", 0)) > int(soft.get("total", 0)),
		"difficulty 10 must place more enemies on the same floor")
	_check(int(hard.get("max", 0)) > int(soft.get("max", 0)),
		"difficulty 10 must allow larger squads than the start")

	game_manager.set_floor(saved_floor)
	game_manager.set_run_time(saved_time)
	_map.generation_seed = saved_seed
	_map.floor_index = saved_floor_index
	_map.use_procedural_generator = saved_mode

func _enemy_count_stats() -> Dictionary:
	var stats := {
		"rooms": 0,
		"total": 0,
		"max": 0,
		"max_normal": 0,
		"max_shaped": 0,
	}
	for pos in _map.rooms:
		var data: Dictionary = _map.rooms[pos]
		if String(data.get("domain_type", "")) != "NORMAL":
			continue
		var count: int = (data.get("enemies", []) as Array).size()
		stats["rooms"] = int(stats["rooms"]) + 1
		stats["total"] = int(stats["total"]) + count
		stats["max"] = maxi(int(stats["max"]), count)
		if String(data.get("shape", "normal")) == "normal":
			stats["max_normal"] = maxi(int(stats["max_normal"]), count)
		else:
			stats["max_shaped"] = maxi(int(stats["max_shaped"]), count)
	return stats

## Камера использует один близкий зум независимо от размера комнаты. Кадр по
## высоте равен обычной комнате, поэтому её стены стоят на краях экрана.
func _check_camera_fixed_zoom() -> void:
	var scene: PackedScene = load("res://scenes/game_camera.tscn")
	_check(scene != null, "game camera scene must load")
	if scene == null:
		return
	var camera = scene.instantiate()
	root.add_child(camera)
	await process_frame
	var viewport_size: Vector2 = camera.get_viewport_rect().size
	var factor: float = viewport_size.y / RoomGrid.ROOM_HEIGHT
	var expected := Vector2(factor, factor)
	_check(camera.zoom.is_equal_approx(expected),
		"game camera must use the fixed close zoom for the window")
	_check(is_equal_approx(camera.zoom.x, camera.zoom.y),
		"game camera zoom must stay uniform")
	var visible: Vector2 = viewport_size / camera.zoom
	_check(is_equal_approx(visible.y, RoomGrid.ROOM_HEIGHT),
		"camera frame height must equal a normal room")
	_check(camera.is_in_group("game_camera"),
		"game camera must register itself in the game_camera group")
	camera.free()

## Двери нестандартных комнат должны быть реально проходимы: стена формы не
## имеет права закрывать дверную клетку и подход к ней изнутри.
func _check_shape_door_clearance() -> void:
	var sample: Dictionary = {}
	for floor_index in [3, 2, 1]:
		for seed_value in range(8):
			_map.use_procedural_generator = true
			_map.generation_seed = seed_value
			_map.floor_index = floor_index
			_map.generate_map()
			for pos in _map.rooms:
				var data: Dictionary = _map.rooms[pos]
				if String(data.get("shape", "normal")) == "normal":
					continue
				var doors: Dictionary = data.get("doors", {})
				var has_door := false
				for direction in ["up", "down", "left", "right"]:
					if bool(doors.get(direction, false)):
						has_door = true
						break
				if not has_door:
					continue
				sample = {"pos": pos, "data": data}
				break
			if not sample.is_empty():
				break
		if not sample.is_empty():
			break
	_check(not sample.is_empty(), "a generated floor must contain a shaped room with a door")
	if sample.is_empty():
		return

	var pos: Vector2i = sample["pos"]
	var data: Dictionary = sample["data"]
	var room = _instantiate_room(String(data.get("type", "normal")), pos)
	_check(room != null, "a shaped room scene must instantiate")
	if room == null:
		return
	room.setup(data)
	var floor_tex = room.get_node_or_null("FloorTexture")
	_check(floor_tex is TextureRect,
		"shaped room floor must tile at the normal cell size")
	if floor_tex is TextureRect:
		var floor_rect: TextureRect = floor_tex
		_check(floor_rect.stretch_mode == TextureRect.STRETCH_TILE,
			"shaped room floor texture must repeat instead of stretching")
		_check(floor_rect.scale == Vector2.ONE,
			"shaped room floor must keep the normal tile scale")
		_check(floor_rect.size == Vector2(room.room_width, room.room_height),
			"shaped room floor must cover the enlarged room with tiles")
		_check(floor_rect.texture.get_size() == Vector2(RoomGrid.ROOM_WIDTH, RoomGrid.ROOM_HEIGHT),
			"shaped room floor must use the normal 960x576 cell texture")
	room.open_doors()
	await physics_frame
	await physics_frame

	var checked_doors := 0
	for direction in ["up", "down", "left", "right"]:
		if not bool(data.get("doors", {}).get(direction, false)):
			continue
		var raw: Variant = data.get("door_cells", {}).get(direction, null)
		_check(raw is Dictionary,
			"shaped room %s must publish the %s door cell" % [str(pos), direction])
		if not (raw is Dictionary):
			continue
		var raw_cell: Dictionary = raw
		var cell := Vector2i(int(raw_cell.get("grid_x", -1)), int(raw_cell.get("grid_y", -1)))
		var inward := _inward_step(direction)
		# Внешняя клетка рамки тоже должна быть открыта: именно её стена
		# раньше запирала дверь снаружи.
		var points: Array = [cell - inward, cell, cell + inward, cell + inward * 2]
		var previous: Vector2 = room.get_door_spawn_position(direction)
		for index in range(points.size()):
			var world: Vector2 = room.to_global(room.grid_to_world(points[index]))
			_check(not _point_blocked_by_wall(world),
				"shaped room %s %s door point %d must be walkable" % [
					str(pos), direction, index
				])
			_check_wall_segment(previous, world,
				"shaped room %s %s door path" % [str(pos), direction])
			previous = world
		checked_doors += 1
	_check(checked_doors > 0, "shaped room door clearance must cover at least one door")
	room.free()

func _inward_step(direction: String) -> Vector2i:
	match direction:
		"up":
			return Vector2i.DOWN
		"down":
			return Vector2i.UP
		"left":
			return Vector2i.RIGHT
		"right":
			return Vector2i.LEFT
	return Vector2i.ZERO

func _check_wall_segment(from: Vector2, to: Vector2, label: String) -> void:
	for index in range(1, 6):
		var point := from.lerp(to, float(index) / 6.0)
		_check(not _point_blocked_by_wall(point),
			"%s must stay clear at %s" % [label, str(point)])

func _point_blocked_by_wall(point: Vector2) -> bool:
	var space: PhysicsDirectSpaceState2D = root.world_2d.direct_space_state
	var query := PhysicsPointQueryParameters2D.new()
	query.position = point
	query.collision_mask = 128
	query.collide_with_bodies = true
	query.collide_with_areas = false
	return not space.intersect_point(query, 1).is_empty()

func _check_floor_three_choice() -> void:
	var screen = load("res://scripts/end_choice_screen.gd").new()
	root.add_child(screen)
	_check(screen.continue_button != null, "end choice must offer a continue button")
	_check(screen.end_button != null, "end choice must offer an end-game button")
	_check(screen.new_run_button != null and screen.menu_button != null,
		"end page must offer new-run and main-menu buttons")
	_check(screen._choice_box.visible and not screen._end_box.visible,
		"end choice must start on the choice page")
	screen.show_end_page()
	_check(screen._end_box.visible and not screen._choice_box.visible,
		"ending the run must switch to the results page")
	screen.free()

	var game_manager = root.get_node_or_null("/root/GameManager")
	var room_manager = root.get_node_or_null("/root/RoomManager")
	if game_manager == null or room_manager == null:
		_check(false, "continue check requires GameManager and RoomManager")
		return
	game_manager.stop_run_timer()
	game_manager.set_floor(3)
	game_manager.gold = 123
	game_manager.keys = 4
	game_manager.set_run_time(120.0)
	var difficulty_before: float = game_manager.difficulty
	var time_before: float = game_manager.run_time

	var player_scene: PackedScene = load("res://scenes/player.tscn")
	var player = player_scene.instantiate()
	player.add_to_group("player")
	root.add_child(player)
	player.add_item("fire")
	var xp = player.get_node_or_null("XPComponent")
	if xp != null:
		xp.current_level = 7
	var items_before: Dictionary = player.items.duplicate()

	room_manager.show_end_choice()
	var choice_screen = room_manager._end_choice_screen
	_check(choice_screen != null, "floor three must open the end choice screen")
	_check(paused, "end choice screen must pause the game")
	if choice_screen != null:
		choice_screen._on_continue_pressed()
	_check(not paused, "continue must unpause the game")

	_check(game_manager.current_floor == 4, "continue must start the endless run on floor 4")
	_check(_map.floor_index == 4, "continue must regenerate floor 4")
	_check(_map.rooms.size() == 60, "endless floor 4 must contain exactly 60 rooms")
	_check(game_manager.gold == 123, "continue must preserve gold")
	_check(game_manager.keys == 4, "continue must preserve keys")
	_check(absf(game_manager.difficulty - (difficulty_before + 5.0)) < 0.0001,
		"continue to floor 4 must add 5 difficulty")
	_check(absf(game_manager.run_time - time_before) < 0.0001,
		"continue must preserve run time")
	_check(player.items == items_before, "continue must preserve collected items")
	if xp != null:
		_check(xp.current_level == 7, "continue must preserve player level")
	player.free()

## Таймер, сложность, масштабирование монет/цен и пороги случайных наград.
func _check_run_economy() -> void:
	var game_manager = root.get_node_or_null("/root/GameManager")
	if game_manager == null:
		_check(false, "GameManager must be available for economy check")
		return

	game_manager.reset_run(4242)
	game_manager.stop_run_timer()
	game_manager.set_run_time(0.0)
	_check(is_equal_approx(game_manager.get_difficulty(), 0.0),
		"difficulty must start at zero")
	_check(game_manager.format_time(65.432) == "1:05:432",
		"timer must render minutes:seconds:milliseconds")
	game_manager.set_run_time(60.0)
	_check(is_equal_approx(game_manager.get_difficulty(), 1.0),
		"difficulty must grow by 1 per minute")
	_check(is_equal_approx(game_manager.coin_multiplier(), 1.25),
		"coin gains must grow by 25% per difficulty unit")
	_check(is_equal_approx(game_manager.price_multiplier(), 1.20),
		"prices must grow by 20% per difficulty unit")

	# Опыт: +10% за каждые 0.1 сложности, то есть множитель 1 + difficulty.
	_check(is_equal_approx(XPComponent.xp_multiplier_for(0.1), 1.1),
		"0.1 difficulty must add exactly 10% XP")
	_check(is_equal_approx(XPComponent.xp_multiplier_for(1.0), 2.0),
		"1.0 difficulty must double XP")
	_check(is_equal_approx(XPComponent.scaled_xp_for(1.0, 0.1), 1.1),
		"base 1 XP must become 1.1 at difficulty 0.1")
	var xp_probe := XPComponent.new()
	root.add_child(xp_probe)
	xp_probe.add_xp(1)
	_check(is_equal_approx(xp_probe.current_xp, 2.0),
		"difficulty 1.0 must grant 2 XP for a base 1 XP enemy")
	game_manager.set_run_time(6.0)
	_check(is_equal_approx(game_manager.get_difficulty(), 0.1),
		"6 seconds must give 0.1 difficulty for the XP check")
	xp_probe.current_xp = 0.0
	xp_probe.add_xp(1)
	_check(is_equal_approx(xp_probe.current_xp, 1.1),
		"difficulty 0.1 must grant 1.1 XP for a base 1 XP enemy")
	xp_probe.free()
	game_manager.set_run_time(60.0)

	var gold_before: int = game_manager.gold
	var granted: int = game_manager.grant_coins(40)
	_check(granted == 50, "base 40 coins must become 50 at difficulty 1.0")
	_check(game_manager.gold == gold_before + 50, "granted coins must reach the wallet")
	_check(game_manager.scaled_price(50) == 60, "base price 50 must become 60 at difficulty 1.0")

	# Каждый следующий этаж добавляет 5 к сложности; время добавляет 1 за минуту.
	game_manager.set_floor(3)
	_check(is_equal_approx(game_manager.get_difficulty(), 11.0),
		"each floor after the first must add 5 difficulty")
	game_manager.set_floor(1)
	_check(is_equal_approx(game_manager.get_difficulty(), 1.0),
		"returning to the first floor must keep only the time difficulty")

	_check(game_manager.roll_enemy_kill_reward(0.005, 0.1) == "key",
		"enemy kill reward must be a key for a winning low kind roll")
	_check(game_manager.roll_enemy_kill_reward(0.005, 0.9) == "chest",
		"enemy kill reward must be a chest for a winning high kind roll")
	_check(game_manager.roll_enemy_kill_reward(0.02, 0.1) == "",
		"enemy kill reward must not trigger above 1%")
	_check(game_manager.roll_room_clear_reward(0.05) == "chest",
		"room clear reward must be a chest in the first 10%")
	_check(game_manager.roll_room_clear_reward(0.2) == "coins",
		"room clear reward must be coins in the next 40%")
	_check(game_manager.roll_room_clear_reward(0.6) == "key",
		"room clear reward must be a key in the next 25%")
	_check(game_manager.roll_room_clear_reward(0.9) == "nothing",
		"room clear reward must be nothing in the last 25%")

	# Враг масштабируется от времени забега.
	var enemy_scene: PackedScene = load("res://scenes/enemies/Enemy.tscn")
	if enemy_scene == null:
		_check(false, "enemy scene must load for difficulty check")
		return
	var enemy = enemy_scene.instantiate()
	root.add_child(enemy)
	enemy.configure_difficulty(1.0)
	_check(is_equal_approx(enemy.damage_multiplier, 1.2),
		"one difficulty unit must add 20% enemy damage")
	_check(is_equal_approx(enemy.health_multiplier, 1.2),
		"one difficulty unit must add 20% enemy health")
	_check(enemy.contact_damage == 12, "base contact damage 10 must scale to 12")
	_check(enemy.health.max_health == 120, "base enemy health 100 must scale to 120")
	_check(enemy.scaled_damage(8) == 10, "bullet damage must scale with the same multiplier")
	enemy.free()

## HUD показывает монеты, таймер по центру и сложность под картой этажа.
func _check_ui_hud() -> void:
	var scene: PackedScene = load("res://scenes/ui.tscn")
	if scene == null:
		_check(false, "ui.tscn must load for HUD check")
		return
	# Для проверки миникарты нужен большой этаж: босс заведомо далеко.
	_map.use_procedural_generator = true
	_map.generation_seed = 0
	_map.floor_index = 3
	_map.generate_map()
	var ui = scene.instantiate()
	root.add_child(ui)
	var game_manager = root.get_node_or_null("/root/GameManager")
	_check(game_manager != null, "GameManager must be available for HUD check")
	if game_manager == null:
		ui.free()
		return
	var panel = ui.get_node_or_null("StatusPanel")
	_check(panel != null and panel.get_child_count() >= 3, "HUD status panel must exist")
	if panel != null and panel.get_child_count() >= 3:
		_check(String(panel.get_child(1).text).begins_with("Монеты:"),
			"HUD must display Монеты instead of Золото")
	var timer := ui.get_node_or_null("RunTimerLabel") as Label
	_check(timer != null and timer.text == game_manager.format_time(game_manager.run_time),
		"HUD timer must use minutes:seconds:milliseconds at top center")
	var difficulty := ui.get_node_or_null("MinimapContainer/Minimap/DifficultyLabel") as Label
	_check(difficulty != null and difficulty.text == "Сложность: %.1f" % game_manager.get_difficulty(),
		"HUD must show current difficulty under the floor map")
	var minimap = ui.get_node_or_null("MinimapContainer/Minimap")
	var boss_pos: Vector2i = _map.boss_room_position
	_check(minimap != null, "HUD must contain the minimap")
	if minimap != null:
		_check(minimap._bg_rect != null
			and is_equal_approx(minimap._bg_rect.color.a, 0.25),
			"minimap background must be a 25% dark transparent overlay")
		_check(minimap._frame_style != null
			and not minimap._frame_style.draw_center
			and minimap._frame_style.bg_color.a <= 0.001,
			"minimap frame must draw only its border, not an opaque fill")
		var rooms_opaque: bool = not minimap._room_cells.is_empty()
		for cell in minimap._room_cells.values():
			if cell is ColorRect and not is_equal_approx((cell as ColorRect).color.a, 1.0):
				rooms_opaque = false
				break
		_check(rooms_opaque, "minimap rooms must stay fully opaque and clearly visible")
	if minimap != null and boss_pos != Vector2i(-1, -1):
		# Босс либо виден в локальном окне красной клеткой, либо за его
		# пределами отмечен стрелкой направления. Одно из двух обязано быть.
		var start_delta: Vector2i = boss_pos - _map.current_room_pos
		var boss_in_window: bool = absi(start_delta.x) <= int(minimap.max_visible_range) and absi(start_delta.y) <= int(minimap.max_visible_range)
		if boss_in_window:
			_check(minimap._room_cells.has(boss_pos),
				"minimap must mark the boss room inside the local window")
			if minimap._room_cells.has(boss_pos):
				var boss_cell = minimap._room_cells[boss_pos]
				_check(boss_cell.color == Color(0.9, 0.2, 0.2, 1.0),
					"boss room must be marked red on the minimap")
		else:
			_check(minimap._boss_arrow != null and minimap._boss_arrow.visible,
				"minimap must show a direction arrow when the boss is outside the local window")
		var far_pos: Vector2i = _map.starting_room
		var far_delta := boss_pos - far_pos
		if absi(far_delta.x) <= minimap.max_visible_range and absi(far_delta.y) <= minimap.max_visible_range:
			for pos in _map.rooms:
				var delta: Vector2i = boss_pos - pos
				if absi(delta.x) > minimap.max_visible_range or absi(delta.y) > minimap.max_visible_range:
					far_pos = pos
					break
		_map.current_room_pos = far_pos
		minimap._rebuild_map()
		_check(minimap._boss_arrow != null and minimap._boss_arrow.visible,
			"minimap must show a direction arrow when the boss is outside the local window")
		_map.current_room_pos = boss_pos
		minimap._rebuild_map()
		_check(minimap._room_cells.has(boss_pos),
			"minimap must mark the boss room when it is the current room")
		if minimap._room_cells.has(boss_pos):
			var boss_cell = minimap._room_cells[boss_pos]
			_check(boss_cell.color == Color(0.9, 0.2, 0.2, 1.0),
				"boss room must be marked red on the minimap")
		_check(minimap._boss_arrow == null or not minimap._boss_arrow.visible,
			"minimap must hide the arrow when the boss is inside the local window")
		_map.current_room_pos = _map.starting_room
		minimap._rebuild_map()

		# Нестандартная комната рисуется всеми своими блоками, а не одним
		# квадратом: big/L занимают 2x2, long — 2x1 или 1x2.
		var shaped_pos := Vector2i(-1, -1)
		for pos in _map.rooms:
			if String(_map.rooms[pos].get("shape", "normal")) != "normal":
				shaped_pos = pos
				break
		_check(shaped_pos != Vector2i(-1, -1),
			"generated floor must contain a shaped room for the minimap check")
		if shaped_pos != Vector2i(-1, -1):
			for pos in _map.rooms:
				_map.mark_room_discovered(pos)
			_map.current_room_pos = shaped_pos
			minimap._rebuild_map()
			var shaped_data: Dictionary = _map.rooms[shaped_pos]
			var blocks: Array = minimap._block_cells.get(shaped_pos, [])
			_check(blocks.size() == (shaped_data.get("shape_blocks", []) as Array).size(),
				"minimap must draw every block of a shaped room")
			_check(minimap._icon_rects.has(shaped_pos),
				"minimap must keep the shaped room footprint")
			if minimap._icon_rects.has(shaped_pos):
				var rect: Rect2 = minimap._icon_rects[shaped_pos]
				_check(maxf(rect.size.x, rect.size.y) >= minimap._effective_cell_size * 1.9,
					"minimap must scale big/L/long rooms larger than a normal room")
			_map.current_room_pos = _map.starting_room
			minimap._rebuild_map()

	# TAB: карта увеличивается вдвое и остаётся в углу, а подпись сложности
	# сохраняет обычный размер шрифта.
	if minimap != null:
		var viewport_size: Vector2 = minimap.get_viewport_rect().size
		var tab := InputEventKey.new()
		tab.physical_keycode = KEY_TAB
		tab.pressed = true
		minimap._input(tab)
		_check(minimap.is_expanded(), "TAB must expand the minimap")
		var expected_factor: float = minimap.scale_for_viewport(viewport_size, true)
		_check(is_equal_approx(minimap.scale.x, expected_factor)
			and is_equal_approx(minimap.scale.y, expected_factor),
			"expanded minimap must scale every element by the same factor")
		var expected_pos: Vector2 = minimap.layout_position(viewport_size, true)
		_check(minimap.position.is_equal_approx(expected_pos),
			"expanded minimap must stay in its top-right corner")
		_check(minimap._room_layer.get_global_transform().get_scale().is_equal_approx(
			Vector2(expected_factor, expected_factor)),
			"minimap room layer must scale together with the map")
		var difficulty_label = minimap._difficulty_label
		_check(difficulty_label != null
			and is_equal_approx(difficulty_label.scale.x * expected_factor, 1.0)
			and is_equal_approx(difficulty_label.scale.y * expected_factor, 1.0),
			"difficulty label must keep its normal text size when the minimap expands")
		var visual: Rect2 = minimap.visual_rect()
		_check(visual.position.x >= -0.01 and visual.end.x <= viewport_size.x + 0.01,
			"expanded minimap must stay between the left and right screen edges")
		_check(visual.position.y >= -0.01 and visual.end.y <= viewport_size.y + 0.01,
			"expanded minimap must stay between the top and bottom screen edges")
		minimap._input(tab)
		_check(not minimap.is_expanded(), "TAB must collapse the minimap back")
		_check(is_equal_approx(minimap.scale.x, 1.0)
			and is_equal_approx(minimap.scale.y, 1.0),
			"collapsed minimap must return to its normal size")
		_check(difficulty_label != null
			and is_equal_approx(difficulty_label.scale.x, 1.0)
			and is_equal_approx(difficulty_label.scale.y, 1.0),
			"collapsed minimap must restore the difficulty label scale")
	ui.free()

## Инструменты разработчика: переключатель в паузе, M-меню и каталог врагов.
func _check_developer_tools() -> void:
	var player_scene: PackedScene = load("res://scenes/player.tscn")
	var ui_scene: PackedScene = load("res://scenes/ui.tscn")
	if player_scene == null or ui_scene == null:
		_check(false, "developer tools check requires player and ui scenes")
		return

	var player = player_scene.instantiate()
	root.add_child(player)
	var ui = ui_scene.instantiate()
	root.add_child(ui)

	var pause_menu = ui.get_node_or_null("PauseMenu")
	_check(pause_menu != null, "pause menu must be part of the UI")
	if pause_menu != null:
		var toggle = _find_node_by_name(pause_menu, "DeveloperToolsCheckBox")
		_check(toggle is CheckBox, "pause settings must contain a developer tools checkbox")
		if toggle is CheckBox:
			_check(String(toggle.text) == "Инструменты разработчика",
				"developer tools checkbox must have a clear Russian label")

	var dev_menu = ui.get_node_or_null("DeveloperMenu")
	_check(dev_menu != null, "developer menu must be part of the UI")
	if dev_menu != null:
		_check(dev_menu.get_node_or_null("Center/Panel") != null, "developer menu must build its panel")
		_check(dev_menu._section_buttons.size() == DevTools.SECTIONS.size(),
			"developer menu must build a button for every section")

		var original_enabled := DevTools.is_enabled()
		DevTools.set_enabled(true, false)
		var m_event := InputEventKey.new()
		m_event.physical_keycode = KEY_M
		m_event.pressed = true
		dev_menu._unhandled_input(m_event)
		_check(dev_menu.visible, "M must open the developer menu when enabled")
		_check(paused, "developer menu must pause the game")
		for section_id in DevTools.section_ids():
			dev_menu._show_section(String(section_id))
			_check(dev_menu._content != null and dev_menu._content.get_child_count() > 0,
				"developer menu %s section must build its content" % section_id)

		dev_menu._show_section("game")
		_check(dev_menu._content != null and dev_menu._content.get_child_count() > 0,
			"developer menu game section must build its content")

		var fire_before: int = player.item_count("fire")
		dev_menu._give_item("fire", 2)
		_check(player.item_count("fire") == fire_before + 2,
			"developer menu must give the requested item copies")

		var skill_manager = player.get_node_or_null("SkillManager")
		dev_menu._grant_skill(SkillLibrary.FIREBALL)
		_check(skill_manager.has_skill(SkillLibrary.FIREBALL),
			"developer menu must grant a skill")
		var fireball_slot: int = skill_manager.slot_for_skill(SkillLibrary.FIREBALL)
		var fireball_level: int = skill_manager.get_skill(fireball_slot).level
		dev_menu._grant_skill(SkillLibrary.FIREBALL)
		_check(skill_manager.get_skill(fireball_slot).level == fireball_level + 1,
			"developer menu must upgrade an owned skill")

		var game_manager = root.get_node_or_null("/root/GameManager")
		var original_difficulty: float = game_manager.get_difficulty()
		dev_menu._on_difficulty_changed(1.0)
		_check(is_equal_approx(game_manager.get_difficulty(), 1.0),
			"developer menu must set the run difficulty")
		dev_menu._on_difficulty_changed(original_difficulty)
		var gold_before: int = game_manager.gold
		game_manager.set_gold(gold_before + 123)
		_check(game_manager.gold == gold_before + 123, "developer menu must set exact gold")
		game_manager.set_gold(gold_before)
		var keys_before: int = game_manager.get_key_count()
		game_manager.set_keys(keys_before + 2)
		_check(game_manager.get_key_count() == keys_before + 2, "developer menu must set exact keys")
		game_manager.set_keys(keys_before)

		dev_menu.close()
		_check(not dev_menu.visible and not paused, "closing developer menu must resume the game")
		DevTools.set_enabled(original_enabled, false)

	# Каталог должен находить сцены и обычных врагов, и боссов.
	var room = load("res://scenes/rooms/room_normal.tscn").instantiate()
	root.add_child(room)
	for entry in DevTools.ENEMY_CATALOG:
		var enemy_id := String(entry["id"])
		_check(room._scene_for_enemy_type(enemy_id) != null,
			"room must resolve the %s enemy scene" % enemy_id)

	# Реальный спавн в комнате: обычный враг и босс учитываются в зачистке.
	var room_data: Dictionary = _map.get_room_data(_map.starting_room)
	_check(not room_data.is_empty(), "developer spawn check requires generated room data")
	if not room_data.is_empty():
		room.setup(room_data)
		var before: int = room.active_enemies
		var spawned = room.spawn_debug_enemy("normal")
		_check(spawned != null, "developer menu must spawn a regular enemy")
		_check(room.active_enemies == before + 1,
			"developer-spawned enemy must count toward room clear")
		var boss = room.spawn_debug_enemy("boss1")
		_check(boss != null, "developer menu must spawn a boss")
		_check(room.active_enemies == before + 2,
			"developer-spawned boss must count toward room clear")
	room.free()
	ui.free()
	player.free()

func _find_node_by_name(node: Node, target_name: String) -> Node:
	if node.name == target_name:
		return node
	for child in node.get_children():
		var found := _find_node_by_name(child, target_name)
		if found != null:
			return found
	return null

## Награда за зачистку выдаётся один раз на комнату с врагами.
func _check_room_clear_reward() -> void:
	var room_manager = root.get_node_or_null("/root/RoomManager")
	var game_manager = root.get_node_or_null("/root/GameManager")
	if room_manager == null or game_manager == null:
		_check(false, "RoomManager and GameManager must be available for reward check")
		return
	var key_pos := Vector2i(900, 100)
	var coins_pos := Vector2i(901, 100)
	var nothing_pos := Vector2i(902, 100)
	var gold_before: int = game_manager.gold
	var keys_before: int = game_manager.get_key_count()
	_check(room_manager.grant_room_clear_reward(key_pos, 0.05) == "chest",
		"10% room reward must spawn a chest")
	_check(room_manager.grant_room_clear_reward(key_pos, 0.2) == "",
		"room clear reward must not be granted twice")
	_check(room_manager.grant_room_clear_reward(coins_pos, 0.2) == "coins",
		"40% room reward must grant coins")
	_check(game_manager.gold == gold_before + game_manager.scale_coins(40),
		"room reward coins must use the scaled coin path")
	var gold_after_coins: int = game_manager.gold
	_check(room_manager.grant_room_clear_reward(Vector2i(903, 100), 0.6) == "key",
		"25% room reward must grant a key")
	_check(game_manager.get_key_count() == keys_before + 1,
		"key reward must add one persistent key")
	_check(room_manager.grant_room_clear_reward(nothing_pos, 0.9) == "nothing",
		"last 25% room reward must grant nothing")
	_check(game_manager.gold == gold_after_coins,
		"nothing reward must not change the wallet")

## Магазин продаёт ключ за базовые 50 монет с учётом сложности.
func _check_shop_key_purchase() -> void:
	var game_manager = root.get_node_or_null("/root/GameManager")
	if game_manager == null:
		_check(false, "GameManager must be available for shop key check")
		return
	var feature_script = load("res://scripts/room_feature.gd")
	var buyer := Node2D.new()
	root.add_child(buyer)
	var feature = feature_script.new()
	feature.setup("shop_key", {
		"item_id": "smoke_shop_key",
		"price": 50,
		"value": 1
	})
	var title := String(feature._title())
	_check(title.contains("КЛЮЧ") and title.contains(str(game_manager.scaled_price(50))),
		"shop key must display the scaled key price in coins")
	game_manager.add_gold(1000)
	var gold_before: int = game_manager.gold
	var keys_before: int = game_manager.get_key_count()
	feature._try_buy_key(buyer)
	_check(game_manager.get_key_count() == keys_before + 1,
		"buying a shop key must add one persistent key")
	_check(game_manager.gold == gold_before - game_manager.scaled_price(50),
		"buying a shop key must spend the scaled price")
	feature.free()
	buyer.free()

## Наведение на товар магазина показывает имя, описание и цену
## в общем окне описания.
func _check_shop_item_tooltip() -> void:
	var game_manager = root.get_node_or_null("/root/GameManager")
	var tooltip = root.get_node_or_null("/root/ItemTooltip")
	var feature_script = load("res://scripts/room_feature.gd")
	var tooltip_script = load("res://scripts/item_tooltip.gd")
	if game_manager == null or tooltip == null or feature_script == null or tooltip_script == null:
		_check(false, "shop tooltip check requires GameManager, ItemTooltip and RoomFeature")
		return

	var feature = feature_script.new()
	feature.setup("shop_good", {
		"item_id": "smoke_shop_tooltip",
		"reward_item_id": "fire",
		"price": 100
	})
	root.add_child(feature)
	feature.set_process(false)
	feature._set_feature_hover(true)
	_check(tooltip.is_visible_for(feature),
		"hovering a shop item must show the shared tooltip")
	if tooltip.is_visible_for(feature):
		_check(tooltip._title_label.text == Items.display_name("fire"),
			"shop tooltip must show the item name")
		_check(tooltip._description_label.get_parsed_text() == Items.description("fire"),
			"shop tooltip must show the item description")
		_check(tooltip._description_label.text.contains("[color="),
			"shop tooltip must highlight stacking values in green")
		_check(tooltip._footer_label.text.contains(
			str(game_manager.scaled_price(100))),
			"shop tooltip must show the scaled item price")
		_check(is_equal_approx(tooltip._panel.size.x, tooltip_script.TOOLTIP_WIDTH)
			and tooltip._panel.size.y > 60.0
			and tooltip._panel.size.y < 600.0,
			"shop tooltip must wrap long descriptions inside a readable panel")
	feature._set_feature_hover(false)
	_check(not tooltip._panel.visible,
		"leaving a shop item must hide the shared tooltip")
	feature.free()

	var key = feature_script.new()
	key.setup("shop_key", {"item_id": "smoke_shop_tooltip_key", "price": 50})
	root.add_child(key)
	key.set_process(false)
	key._set_feature_hover(true)
	_check(tooltip.is_visible_for(key)
		and tooltip._title_label.text == "Ключ"
		and not tooltip._description_label.get_parsed_text().is_empty(),
		"hovering a shop key must show its description")
	key._set_feature_hover(false)
	key.free()

## Предмет, лежащий на земле, показывает то же окно описания, что магазин
## и инвентарь, независимо от комнаты.
func _check_ground_item_tooltip() -> void:
	var tooltip = root.get_node_or_null("/root/ItemTooltip")
	var feature_script = load("res://scripts/room_feature.gd")
	if tooltip == null or feature_script == null:
		_check(false, "ground item tooltip check requires ItemTooltip and RoomFeature")
		return

	var pickup = feature_script.new()
	pickup.setup("pickup", {
		"item_id": "smoke_ground_tooltip",
		"reward_item_id": "critical_hit",
	})
	root.add_child(pickup)
	pickup.set_process(false)
	pickup._set_feature_hover(true)
	_check(tooltip.is_visible_for(pickup),
		"hovering a ground item must show the shared tooltip")
	if tooltip.is_visible_for(pickup):
		_check(tooltip._title_label.text == Items.display_name("critical_hit"),
			"ground tooltip must show the item name")
		_check(tooltip._description_label.get_parsed_text() == Items.description("critical_hit"),
			"ground tooltip must show the item description")
		_check(tooltip._description_label.text.contains("[color="),
			"ground tooltip must highlight stacking values in green")
		_check(tooltip._footer_label.text.contains("Редкость: 4"),
			"ground tooltip must show the item rarity")
		_check(tooltip._title_label.get_theme_color("font_color") == Items.rarity_color(4),
			"ground tooltip must color rarity 4 titles gold")
	pickup._set_feature_hover(false)
	_check(not tooltip._panel.visible,
		"leaving a ground item must hide the shared tooltip")
	pickup.free()

## Инвентарь использует то же окно описания, что и магазин.
func _check_inventory_item_tooltip() -> void:
	var ui_scene: PackedScene = load("res://scenes/ui.tscn")
	var tooltip = root.get_node_or_null("/root/ItemTooltip")
	var tooltip_script = load("res://scripts/item_tooltip.gd")
	if ui_scene == null or tooltip == null or tooltip_script == null:
		_check(false, "inventory tooltip check requires UI and ItemTooltip")
		return

	var ui = ui_scene.instantiate()
	root.add_child(ui)
	var probe := InventoryProbe.new()
	root.add_child(probe)
	ui._refresh_items(probe)
	var icon: TextureRect = null
	for child in ui._items_row.get_children():
		if child is TextureRect:
			icon = child
			break
	_check(icon != null, "inventory must show an icon for a collected item")
	if icon != null:
		_check(icon.mouse_filter == Control.MOUSE_FILTER_STOP,
			"inventory item icon must receive mouse hover")
		_check(icon.tooltip_text.is_empty(),
			"inventory item must use the shared tooltip instead of the built-in one")
		icon.mouse_entered.emit()
		_check(tooltip.is_visible_for(icon),
			"hovering an inventory item must show the shared tooltip")
		_check(tooltip._title_label.text == Items.display_name("fire"),
			"inventory tooltip must show the item name")
		_check(tooltip._description_label.get_parsed_text() == Items.description("fire"),
			"inventory tooltip must show the same description as the shop")
		_check(tooltip._footer_label.text.contains("x2"),
			"inventory tooltip must show the item count")
		_check(is_equal_approx(tooltip._panel.size.x, tooltip_script.TOOLTIP_WIDTH),
			"inventory tooltip must use the same window as the shop")
		icon.mouse_exited.emit()
		_check(not tooltip._panel.visible,
			"leaving an inventory item must hide the shared tooltip")
	probe.free()
	ui.free()

## Шанс 1% за убийство врага: ключ или сундук.
func _check_enemy_kill_reward() -> void:
	var game_manager = root.get_node_or_null("/root/GameManager")
	var enemy_scene: PackedScene = load("res://scenes/enemies/Enemy.tscn")
	if game_manager == null or enemy_scene == null:
		_check(false, "enemy kill reward check requires GameManager and enemy scene")
		return
	var enemy = enemy_scene.instantiate()
	root.add_child(enemy)

	var key_seed := _find_reward_seed(true)
	_check(key_seed >= 0, "must find a deterministic key reward seed")
	if key_seed >= 0:
		var keys_before: int = game_manager.get_key_count()
		seed(key_seed)
		enemy._grant_random_reward()
		_check(game_manager.get_key_count() == keys_before + 1,
			"enemy kill key reward must add one persistent key")

	var chest_seed := _find_reward_seed(false)
	_check(chest_seed >= 0, "must find a deterministic chest reward seed")
	if chest_seed >= 0:
		var messages: Array[String] = []
		var callback := func(text: String) -> void:
			messages.append(String(text))
		game_manager.message_shown.connect(callback)
		seed(chest_seed)
		enemy._grant_random_reward()
		game_manager.message_shown.disconnect(callback)
		_check(messages.has("Удача: сундук!"),
			"enemy kill chest reward must announce a chest")
	enemy.free()

## Подбираем seed, при котором roll < 1% и нужный тип награды.
func _find_reward_seed(want_key: bool) -> int:
	for seed_value in range(5000):
		seed(seed_value)
		if randf() >= 0.01:
			continue
		var is_key: bool = randf() < 0.5
		if is_key == want_key:
			return seed_value
	return -1

func _find_floor_with_lock() -> Dictionary:
	_map.use_procedural_generator = true
	for floor_index in [2, 3, 1]:
		for seed_value in range(60):
			_map.generation_seed = seed_value
			_map.floor_index = floor_index
			_map.generate_map()
			for pos in _map.rooms:
				var locks: Dictionary = _map.rooms[pos].get("door_locks", {})
				for direction in locks:
					if String(locks[direction]) != "":
						return {
							"floor": floor_index,
							"seed": seed_value,
							"room_data": _room_data_snapshot()
						}
	return {}

func _room_data_snapshot() -> Dictionary:
	var result: Dictionary = {}
	for pos in _map.rooms:
		result[pos] = _map.rooms[pos].duplicate(true)
	return result

func _check_rooms(sample: Dictionary) -> void:
	var rooms: Dictionary = sample["room_data"]
	var room_positions: Array = rooms.keys()
	room_positions.sort()
	var total_features := 0
	var total_keys := 0
	for pos in room_positions:
		var data: Dictionary = rooms[pos]
		var expected := _expected_features(data)
		var room = _instantiate_room(String(data.get("type", "normal")), pos)
		if room == null:
			continue
		room.setup(data)
		var actual := _feature_counts(room)
		total_features += room.features.size()
		total_keys += int(actual.get("key", 0))
		_check(room.features.size() == expected, "room %s: expected %d features, got %d" % [str(pos), expected, room.features.size()])
		for kind in actual:
			_check(int(actual[kind]) >= 0, "room %s: feature kind %s is valid" % [str(pos), String(kind)])
		room.free()
	_check(total_keys == 0, "keys must not spawn as room features")
	_check(total_features >= 0, "room features must be counted")

func _check_room_visuals(sample: Dictionary) -> void:
	var rooms: Dictionary = sample["room_data"]
	for pos in rooms:
		var data: Dictionary = rooms[pos]
		var room = _instantiate_room(String(data.get("type", "normal")), pos)
		if room == null:
			continue
		room.setup(data)

		var floor_tex = room.get_node_or_null("FloorTexture")
		_check(floor_tex != null and floor_tex.texture != null,
			"room must use a cyber floor texture")
		_check(floor_tex != null and floor_tex.z_index == -19,
			"floor texture must render just above the floor color (z=-19)")
		_check(floor_tex is TextureRect,
			"room floor must tile at the normal cell size")
		if floor_tex is TextureRect:
			var floor_rect: TextureRect = floor_tex
			_check(floor_rect.stretch_mode == TextureRect.STRETCH_TILE,
				"room floor texture must repeat instead of stretching")
			_check(floor_rect.texture_repeat == CanvasItem.TEXTURE_REPEAT_ENABLED,
				"room floor texture must allow horizontal and vertical repeat")
			_check(floor_rect.scale == Vector2.ONE,
				"room floor texture must keep its native scale in every room")
			_check(floor_rect.size == Vector2(room.room_width, room.room_height),
				"room floor must cover the whole room with tiled cells")
			_check(floor_rect.texture.get_size() == Vector2(RoomGrid.ROOM_WIDTH, RoomGrid.ROOM_HEIGHT),
				"floor texture must match one normal room, keeping 64 px cells")

		var wall_textured := false
		var walls_block_dash := true
		for child in room.get_children():
			if String(child.name).begins_with("WallAndDoor_"):
				_check(child.z_index == -10, "room walls must render below obstacles (z=-10)")
				for segment in child.get_children():
					for sub in segment.get_children():
						if sub is Sprite2D and sub.texture != null:
							wall_textured = true
						if sub is StaticBody2D and (sub.collision_layer & 128) == 0:
							walls_block_dash = false
		_check(wall_textured, "room wall segments must use a sprite texture")
		_check(walls_block_dash, "room walls must stop the wind dash (boundary layer 128)")


		# Пустое пространство за стенами заполнено невидимыми блоками.
		var bounds = room.get_node_or_null("RoomBounds")
		_check(bounds is StaticBody2D and (bounds.collision_layer & 128) != 0,
			"room must fill the outside space with invisible boundary blocks")
		if bounds is StaticBody2D:
			var shapes: Array = []
			for sub in bounds.get_children():
				if sub is CollisionShape2D and sub.shape is RectangleShape2D:
					shapes.append(sub)
			_check(shapes.size() >= 4, "room boundary must be a closed ring of blocks")
			var interior := Rect2(-RoomGrid.ROOM_WIDTH * 0.5, -RoomGrid.ROOM_HEIGHT * 0.5, RoomGrid.ROOM_WIDTH, RoomGrid.ROOM_HEIGHT)
			var clear := true
			for sub in shapes:
				var rect: RectangleShape2D = sub.shape
				var box := Rect2(sub.position - rect.size / 2.0, rect.size)
				if box.intersects(interior):
					clear = false
			_check(clear, "boundary blocks must stay outside the playable room")

		for enemy in room.get_children():
			if enemy.is_in_group("enemy"):
				_check(enemy.get_node_or_null("Shadow") != null,
					"enemies must have floor shadows")
				_check(enemy.get_node_or_null("EntityGlow") != null,
					"enemies must have neon glow")
				break

		var obstacle_container = room.get_node_or_null("ObstacleContainer")
		if obstacle_container != null:
			for obstacle in obstacle_container.get_children():
				_check(obstacle.get_node_or_null("Shadow") != null
					and obstacle.get_node_or_null("EntityGlow") != null,
					"obstacles must have shadow and glow")
				break
		room.free()
		break


## Обычная комната: где нет активной двери, там нет и дверного проёма —
## стена идёт сплошным сегментом на всю длину стороны.
func _check_normal_room_walls(sample: Dictionary) -> void:
	var rooms: Dictionary = sample["room_data"]
	var checked_room := false
	for pos in rooms:
		var data: Dictionary = rooms[pos]
		if String(data.get("shape", "normal")) != "normal":
			continue
		var room = _instantiate_room(String(data.get("type", "normal")), pos)
		if room == null:
			continue
		room.setup(data)
		var door_config: Dictionary = data.get("doors", {})
		for direction in ["up", "down", "left", "right"]:
			var wall = room.get_node_or_null("WallAndDoor_" + direction)
			_check(wall != null, "normal room must build the %s wall" % direction)
			if wall == null:
				continue
			var door_node = wall.get_node_or_null("Door_" + direction)
			var segments := 0
			for segment in wall.get_children():
				if String(segment.name).begins_with("Door_"):
					continue
				for sub in segment.get_children():
					if sub is StaticBody2D:
						segments += 1
						break
			if bool(door_config.get(direction, false)):
				_check(door_node != null, "active %s door must keep its doorway" % direction)
				_check(segments == 2, "active %s door must split the wall" % direction)
			else:
				_check(door_node == null,
					"normal room without %s door must not show a doorway" % direction)
				_check(segments == 1,
					"normal room without %s door must have a continuous wall" % direction)
		room.free()
		checked_room = true
		break
	_check(checked_room, "a generated floor must contain a normal room for wall checks")


func _expected_features(data: Dictionary) -> int:
	var count := int((data.get("keys", []) as Array).size())
	count += int((data.get("items", []) as Array).size())
	count += int((data.get("npcs", []) as Array).size())
	return count

func _feature_counts(room) -> Dictionary:
	var counts: Dictionary = {}
	for feature in room.features:
		var kind := String(feature.feature_kind)
		counts[kind] = int(counts.get(kind, 0)) + 1
	return counts

func _check_locked_door(sample: Dictionary) -> void:
	var rooms: Dictionary = sample["room_data"]
	for pos in rooms:
		var data: Dictionary = rooms[pos]
		var locks: Dictionary = data.get("door_locks", {})
		var direction := ""
		for key in locks:
			if String(locks[key]) != "":
				direction = String(key)
				break
		if direction == "":
			continue
		var room = _instantiate_room(String(data.get("type", "normal")), pos)
		if room == null:
			return
		room.setup(data)
		_check(room._is_door_locked(direction), "room %s: door %s must start locked" % [str(pos), direction])
		_check(not room.doors[direction]["trigger"].monitoring, "room %s: locked door %s must not trigger" % [str(pos), direction])

		# Без ключа дверь не открывается.
		var game_manager = root.get_node_or_null("/root/GameManager")
		_check(game_manager != null, "GameManager must be available for locked-door check")
		if game_manager == null:
			room.free()
			return
		game_manager.keys = 0
		_check(not room.try_unlock_door(direction), "locked door must not open without a key")
		_check(room._is_door_locked(direction), "locked door must stay locked without a key")

		game_manager.add_key(1)
		var keys_before: int = game_manager.get_key_count()
		_check(room.try_unlock_door(direction), "locked door must open after a key is spent")
		_check(game_manager.get_key_count() == keys_before - 1,
			"unlocking a door must consume exactly one persistent key")
		_check(not room._is_door_locked(direction), "room %s: door %s must open after unlock" % [str(pos), direction])
		_check(room.doors[direction]["trigger"].monitoring == room.doors_opened, "room %s: unlocked door %s follows the room clear state" % [str(pos), direction])
		room.open_doors()
		_check(room.doors[direction]["trigger"].monitoring, "room %s: unlocked door %s must trigger after the room is cleared" % [str(pos), direction])
		room.free()
		return
	_check(false, "a sampled floor must contain at least one locked treasure door")

func _check_boss_stairs(sample: Dictionary) -> void:
	var rooms: Dictionary = sample["room_data"]
	for pos in rooms:
		var data: Dictionary = rooms[pos]
		if String(data.get("domain_type", "")) != "BOSS":
			continue
		_map.mark_room_cleared(pos)
		var room = _instantiate_room("boss", pos)
		if room == null:
			return
		room.setup(data)
		var counts := _feature_counts(room)
		_check(int(counts.get("stairs", 0)) == 1, "cleared boss room must spawn exactly one stairs portal")
		_check(room.active_enemies == 0, "cleared boss room must not spawn enemies")
		room.free()
		return
	_check(false, "the sample floor must contain a boss room")

func _instantiate_room(scene_type: String, pos: Vector2i):
	var path := String(SCENES.get(scene_type, SCENES["normal"]))
	var scene: PackedScene = load(path)
	if scene == null:
		_check(false, "scene %s must load" % path)
		return null
	var room = scene.instantiate()
	root.add_child(room)
	room.room_position = pos
	return room

func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	errors.append(message)
	push_error("[GAME SMOKE] " + message)

func _count_script(parent: Node, script: Script) -> int:
	var count := 0
	for child in parent.get_children():
		if child.get_script() == script:
			count += 1
	return count
