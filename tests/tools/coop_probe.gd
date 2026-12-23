extends SceneTree

## Headless-проверка реального сетевого соединения двух процессов.
##
## Запуск (два окна терминала):
##   godot --headless --path . --script res://tests/tools/coop_probe.gd -- --coop-host
##   godot --headless --path . --script res://tests/tools/coop_probe.gd -- --coop-client
##
## Хост создаёт лобби, клиент подключается по 127.0.0.1, хост запускает игру.
## Проверяются: старт сцены у обоих, два игрока, общие монеты/ключи/опыт,
## переход комнаты по запросу клиента, синхронизация динамических объектов,
## общий раунд выбора навыков, возрождение после босса и двойной дроп.

var _role: String = ""
var _failed: Array[String] = []
var _checks: int = 0

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--coop-host":
			_role = "host"
		elif arg == "--coop-client":
			_role = "client"
	process_frame.connect(_on_first_frame)

func _on_first_frame() -> void:
	process_frame.disconnect(_on_first_frame)
	_run()

func _run() -> void:
	if _role == "":
		_finish("role --coop-host or --coop-client is required")
		return
	var network = root.get_node_or_null("/root/NetworkManager")
	if network == null:
		_finish("NetworkManager autoload is missing")
		return

	if _role == "host":
		if not network.host_lobby():
			_finish("host_lobby failed")
			return
		if not await _wait_until(func(): return network.has_lobby_client(), 15000):
			_finish("client did not join the lobby")
			return
		_ok(network.has_lobby_client(), "host sees the joined client")
		if not network.host_start_game(777):
			_finish("host_start_game failed")
			return
	else:
		if not network.join_lobby("127.0.0.1", 24565):
			_finish("join_lobby failed")
			return
		if not await _wait_until(func(): return network.is_client(), 15000):
			_finish("client did not connect")
			return
		_ok(true, "client connected to the host")

	if not await _wait_until(_in_game_scene, 15000):
		_finish("game scene did not load")
		return
	_ok(true, "game scene loaded")
	_ok(root.get_node("MapGenerator").generation_seed == 777, "both peers use the lobby map code")

	var room_manager = root.get_node_or_null("/root/RoomManager")
	if room_manager == null:
		_finish("RoomManager autoload is missing")
		return
	var start_pos: Vector2i = room_manager.current_room_pos

	# Даём хосту отправить состояние комнаты, а клиенту — создать зеркала.
	await create_timer(1.5).timeout

	var players: Array = get_nodes_in_group("player")
	_ok(players.size() == 2, "both player nodes exist (got %d)" % players.size())
	var ids: Array[int] = []
	for player in players:
		ids.append(int(player.get("network_id")))
	ids.sort()
	_ok(ids == [1, 2], "network ids are 1 and 2 (got %s)" % str(ids))
	_ok(network.is_coop(), "session reports co-op mode")

	# Подключившийся игрок (id 2) красный на обоих экранах, хост — обычный.
	var joined := _player_by_id(2)
	var joined_sprite = joined.get_node_or_null("AnimatedSprite2D") if joined != null else null
	_ok(joined_sprite != null
			and joined_sprite.sprite_frames.get_frame_texture(&"idle",0).atlas.resource_path.ends_with("hero2.png"),
		"joined player sprite uses the red hood")
	var host_player := _player_by_id(1)
	var host_sprite = host_player.get_node_or_null("AnimatedSprite2D") if host_player != null else null
	_ok(host_sprite != null and host_sprite.sprite_frames.get_frame_texture(&"idle",0).atlas.resource_path.ends_with("hero1.png"),
		"host player sprite keeps its normal color")

	if not await _wait_until(func(): return network.is_coop(), 3000):
		_finish("co-op mode is not active")
		return

	var pause = get_first_node_in_group("pause_menu")
	if _role == "client":
		await create_timer(0.25).timeout
		pause.open()
	_ok(await _wait_until(func(): return paused and pause.visible, 2000), "both peers pause at the client's request")
	if _role == "host":
		await create_timer(0.35).timeout
		pause.close()
	_ok(await _wait_until(func(): return not paused and not pause.visible, 2000), "host resumes both peers")

	# Нагрузка из 80 объектов гарантирует разбивку снимка на несколько пакетов.
	var skills = joined.get_node("SkillManager")
	skills.set_skill(0, SkillLibrary.create(&"cyclone"))
	var first = _player_by_id(1)
	first.get_node("SkillManager").set_skill(0,SkillLibrary.create(&"wind_dash"))
	if _role == "host":
		var scanner = load("res://scenes/enemies/AntivirusEnemy.tscn").instantiate()
		room_manager.current_room.add_child(scanner)
		scanner.set_physics_process(false)
		scanner._scanning = true
		scanner._aim_dir = Vector2.LEFT
		first.get_node("SkillManager").use_skill(0)
		var rain := Node2D.new()
		room_manager.current_room.add_child(rain)
		for index in 80:
			var shot := Node2D.new()
			rain.add_child(shot)
			shot.add_to_group("network_projectile")
			shot.position = Vector2(sin(index * 0.22), cos(index * 0.31)) * 220
			shot.rotation = index * 0.2
		await create_timer(1.0).timeout
		_ok(network.largest_fragment == 1024, "large snapshots are split into bounded fragments")
		_ok(joined.dodge_left > 0.0, "host accepted the second player's evade")
		_ok(skills.get_skill(0).current_cooldown > 5.0, "host simulated the second player's spell")
		skills.get_skill(0).update_cooldown(3.0)
		rain.queue_free()
		scanner.queue_free()
		await create_timer(0.60).timeout
	else:
		await create_timer(0.28).timeout
		_ok(room_manager.current_room._network_projectiles.size() == 80, "client reassembled 80 projectiles")
		var telegraph := false
		for enemy in get_nodes_in_group("enemy"):
			if enemy.scene_file_path.ends_with("AntivirusEnemy.tscn"):
				telegraph = enemy.network_mirror and enemy._scanning and enemy._aim_dir == Vector2.LEFT
		_ok(telegraph,"client sees the host's targeting line")
		_ok(not first.is_dashing and first.get_node("SkillManager").get_skill(0).current_cooldown > 0,"mirror renders dash without entering local dash physics")
		skills.use_skill(0)
		_ok(joined.try_dodge(Vector2.DOWN), "evade predicts immediately")
		_ok(not joined.try_dodge(Vector2.LEFT), "evade cannot repeat before cooldown")
		await create_timer(1.32).timeout
		var cd: float = skills.get_skill(0).current_cooldown
		_ok(cd > 0.0 and cd < 4.0, "client received authoritative cooldown reduction")
	# Общие монеты, ключи и опыт идут от хоста клиенту.
	if _role == "host":
		var gm = root.get_node_or_null("/root/GameManager")
		if gm == null:
			_finish("GameManager autoload is missing")
			return
		gm.add_gold(7)
		gm.add_key()
		network.grant_shared_xp(1)
		_ok(network.largest_fragment > 0 and network.largest_fragment <= 1024, "bounded packets")
		var side := _first_available_direction(room_manager)
		_player_by_id(2).global_position = room_manager.current_room.get_door_spawn_position(side)
		# Ждём дольше клиента, чтобы он успел проверить награды до нашего quit().
		await create_timer(3.0).timeout
	else:
		await create_timer(1.5).timeout
		var gm = root.get_node_or_null("/root/GameManager")
		if gm == null:
			_finish("GameManager autoload is missing")
			return
		_ok(network.applied_frames > 0, "client decodes the host snapshots")
		_ok(gm.gold == 7, "client received shared gold (got %d)" % gm.gold)
		_ok(gm.get_key_count() == 1, "client received the shared key (got %d)" % gm.get_key_count())
		var local_xp: float = 0.0
		for player in get_nodes_in_group("player"):
			var xp = player.get_node_or_null("XPComponent")
			print("[probe] player=", player.name, " id=", player.get("network_id"),
				" xp=", (xp.current_xp if xp != null else -1.0),
				" remote=", player.get("network_remote"))
			if int(player.get("network_id")) == 2:
				if xp != null:
					local_xp = float(xp.current_xp)
		_ok(local_xp > 0.0, "client received shared XP (got %s)" % str(local_xp))

	# --- Переход комнаты, инициированный клиентом ---
	if _role == "client":
		await create_timer(0.5).timeout
		var direction := _first_available_direction(room_manager)
		_ok(direction != "", "client found a room to transition into")
		if direction != "":
			room_manager.transition_to_room(direction)
	var moved: bool = await _wait_until(
		func(): return room_manager.current_room_pos != start_pos, 8000)
	_ok(moved, "room transition moved the %s to a new room" % _role)
	if moved:
		var map = root.get_node_or_null("/root/MapGenerator")
		_ok(map != null and map.rooms.has(room_manager.current_room_pos),
			"%s transition target exists on the shared map" % _role)

	# --- Динамический объект и его состояние ---
	if _role == "host":
		# Ждём, пока клиент проверит переход, чтобы не обгонять его.
		await create_timer(0.5).timeout
		var room = room_manager.current_room
		if room == null:
			_finish("current room is missing")
			return
		var cell: Vector2i = room.get_random_grid_position_excluding([])
		var payload := {
			"item_id": "probe_chest",
			"value": 1,
			"rarity": "common",
			"reward_item_id": "fire",
			"grid_x": cell.x,
			"grid_y": cell.y,
		}
		network.host_feature_spawned("chest", payload, cell, "probe_chest_uid")
		network.host_feature_opened("probe_chest_uid", "fire")
		network.host_feature_loot_taken("probe_chest_uid")
		await create_timer(3.0).timeout
	else:
		await create_timer(3.0).timeout
		var room = room_manager.current_room
		var feature = room.network_find_feature("probe_chest_uid") if room != null else null
		_ok(feature != null, "client received the dynamically spawned chest")
		if feature != null:
			_ok(bool(feature.is_opened()), "client sees the chest opened by the host")
			_ok(not bool(feature.is_loot_available()), "client sees the loot taken by the host")

	# --- Общий раунд выбора навыков ---
	if _role == "host":
		await create_timer(0.5).timeout
		network.grant_shared_xp(5)
		await create_timer(1.5).timeout
		_ok(network.is_level_round_active(), "host started the level-up round")
		_choose_skill(1)
		var finished: bool = await _wait_until(
			func(): return not network.is_level_round_active(), 8000)
		_ok(finished, "host finished the level-up round after both choices")
	else:
		var opened: bool = await _wait_until(
			func(): return network.is_level_round_active(), 8000)
		_ok(opened, "client received the level-up round")
		if opened:
			await process_frame
			_choose_skill(1)
		var finished: bool = await _wait_until(
			func(): return not network.is_level_round_active(), 8000)
		_ok(finished, "client finished the level-up round")

	_ok(_player_by_id(1).get_node("SkillManager").get_skill_count() == 2, "host choice replicated")
	_ok(_player_by_id(2).get_node("SkillManager").get_skill_count() == 2, "client choice replicated")
	# --- Возрождение после победы над боссом ---
	if _role == "host":
		await create_timer(0.5).timeout
		var dead_before := 0
		for player in get_nodes_in_group("player"):
			player.set("is_dead", true)
			var health = player.get_node_or_null("HealthComponent")
			if health != null:
				health.current_health = 0
				health.set("_is_dead", true)
			dead_before += 1
		_ok(dead_before == 2, "host marked both players dead")
		network.revive_players()
		await create_timer(1.5).timeout
		var alive_after := 0
		for player in get_nodes_in_group("player"):
			if not bool(player.get("is_dead")):
				alive_after += 1
		_ok(alive_after == 2, "host revived both players after the boss")
	else:
		await create_timer(2.0).timeout
		var alive_mirrors := 0
		for player in get_nodes_in_group("player"):
			if not bool(player.get("is_dead")):
				alive_mirrors += 1
		_ok(alive_mirrors == 2, "client sees both players revived (got %d)" % alive_mirrors)

	# --- Дроп после босса: в кооперативе два предмета ---
	if _role == "host":
		await create_timer(0.5).timeout
		var room = room_manager.current_room
		if room == null:
			_finish("boss loot room is missing")
			return
		var before := _boss_loot_count(room)
		var original_domain := String(room.room_data.get("domain_type", ""))
		room.room_data["domain_type"] = "BOSS"
		room.set("_boss_loot_spawned", false)
		room.room_data["boss_loot_spawned"] = false
		room.set("_stairs_cell",
			room.nearest_floor_cell(Vector2i(room.grid_size.x / 2, room.grid_size.y / 2)))
		room._spawn_boss_loot()
		var spawned := _boss_loot_count(room) - before
		_ok(spawned == 2, "host spawned two boss loot items in co-op (got %d)" % spawned)
		room.room_data["domain_type"] = original_domain
		await create_timer(3.0).timeout
	else:
		await create_timer(2.0).timeout
		var client_loot := _boss_loot_count(room_manager.current_room)
		_ok(client_loot == 2, "client received two boss loot items (got %d)" % client_loot)

	# Повторный запуск в том же соединении.
	var previous = current_scene.get_instance_id()
	if _role == "host":
		network.host_start_game()
	var reloaded := await _wait_until(func(): return _in_game_scene() and current_scene.get_instance_id() != previous, 6000)
	_ok(reloaded and network.is_coop(), "rematch retains the connection")
	await create_timer(0.5).timeout
	_ok(not paused and get_nodes_in_group("player").size() == 2, "rematch starts with both players")
	if _role == "client":
		await create_timer(0.8).timeout
		network.reset_session()
	else:
		var solo := await _wait_until(func(): return not network.is_coop() and get_nodes_in_group("player").size() == 1, 4500)
		_ok(solo and not paused, "host continues solo when the other player exits")
	_finish("")

func _choose_skill(slot: int) -> void:
	var menu = current_scene.get_node("UI").level_up_menu
	_ok(menu.visible, "skill offer is visible")
	for i in menu._choices.size():
		if not menu._manager.has_skill(menu._choices[i].skill_id):
			menu._on_skill_selected(i)
			menu._on_slot_pressed(slot)
			break
	_ok(not menu.visible, "selecting a skill closes the offer")

## Количество предметов боссового дропа в комнате (по префиксу claim id).
func _boss_loot_count(room) -> int:
	var total := 0
	if room == null:
		return 0
	for child in room.get_children():
		if not (child is Node2D):
			continue
		if child.get("feature_kind") != "pickup":
			continue
		var payload = child.get("data")
		if payload is Dictionary and str(payload.get("item_id", "")).begins_with("boss_loot_"):
			total += 1
	return total

func _first_available_direction(room_manager) -> String:
	var map = root.get_node_or_null("/root/MapGenerator")
	if map == null:
		return ""
	var pos: Vector2i = room_manager.current_room_pos
	for direction in ["up", "down", "left", "right"]:
		var next: Vector2i = map.get_adjacent_room(pos, direction)
		if next != pos and map.rooms.has(next) and not room_manager.current_room._is_door_locked(direction):
			return direction
	return ""

func _player_by_id(network_id: int) -> Node:
	for player in get_nodes_in_group("player"):
		if int(player.get("network_id")) == network_id:
			return player
	return null

func _in_game_scene() -> bool:
	var scene := current_scene
	if scene == null:
		return false
	return String(scene.scene_file_path).ends_with("scenes/main.tscn")

func _wait_until(condition: Callable, timeout_ms: int) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if bool(condition.call()):
			return true
		await process_frame
	return bool(condition.call())

func _ok(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failed.append(message)

func _finish(error: String) -> void:
	if error != "":
		_failed.append(error)
	print("=== COOP PROBE (%s) ===" % _role)
	print("checks=", _checks, " errors=", _failed.size())
	for item in _failed:
		print("ERROR: ", item)
	if _failed.is_empty():
		print(JSON.stringify({"status": "PASS", "role": _role, "checks": _checks}))
		quit(0)
	else:
		print(JSON.stringify({"status": "FAIL", "role": _role, "errors": _failed}))
		quit(1)
