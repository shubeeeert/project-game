extends Node

## Сетевой кооператив на двух игроков.
##
## Схема host-authoritative: хост симулирует комнату, врагов, урон и награды,
## клиент присылает только ввод и проигрывает присланные снапшоты. Карта у
## обоих генерируется по одному seed, а динамические объекты (сундуки, дроп
## босса) хост присылает отдельными событиями.
##
## Автозагрузка. Все игровые системы обращаются к ней через
## /root/NetworkManager и проверяют is_coop() / is_host() / is_client().

signal lobbies_changed(entries: Array)
signal lobby_state_changed
signal lobby_joined
signal connection_failed(reason: String)
signal game_started
signal session_ended(reason: String)
signal level_up_requested(new_level: int)
signal level_up_round_finished

enum Mode { NONE, HOST, CLIENT }

const GAME_PORT: int = 24565
const DISCOVERY_PORT: int = 24566
const DISCOVERY_REQUEST: String = "ILLTRY_DISCOVER_V2"
const SNAPSHOT_INTERVAL: float = 0.033
const INPUT_INTERVAL: float = 0.016
const DISCOVERY_INTERVAL: float = 0.8
const LOBBY_TIMEOUT_MS: int = 3500
const MAIN_SCENE: String = "res://scenes/main.tscn"
const MENU_SCENE: String = "res://scenes/main_menu.tscn"

var _mode: int = Mode.NONE
var _lobby_active: bool = false
var _game_started: bool = false
var _client_connected: bool = false
var _client_peer_id: int = 0
var _client_name: String = ""

## Seed текущего сетевого забега. main.gd забирает его при старте сцены.
var start_seed: int = 0

## Хост/клиент для LAN-обнаружения лобби.
var _discovery_host: PacketPeerUDP = null
var _discovery_client: PacketPeerUDP = null
var _discovery_timer: float = 0.0
var _lan_lobbies: Dictionary = {}

var _lobby_name: String = ""

# Комната меняется надёжным сообщением. Кадры из предыдущей комнаты
# или незаконченные серии фрагментов никогда не применяются к новой.
const FRAGMENT_BYTES := 1024
const MAX_FRAME := 524288
var _room_epoch := 0
var _frame_id := 0
var _parts: Dictionary = {}
var _last_input_ms := 0
var _loadout_received := false
var action_serial := 0
var applied_frames := 0
var largest_fragment := 0
var _snapshot_timer: float = 0.0
var _input_timer: float = 0.0
var _last_sent_move: Vector2 = Vector2.ZERO

## Раунд выбора навыков: пауза держится, пока не выберут оба игрока.
var _level_round_active: bool = false
var _host_level_chosen: bool = false
var _client_level_chosen: bool = false

## Защита от повторного применения синхронизированных значений.
var _syncing_shared: bool = false

func _ready() -> void:
	# Сетевые события должны доходить и на паузе (меню уровня).
	process_mode = Node.PROCESS_MODE_ALWAYS
	_lobby_name = _default_player_name()

	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

	var game_manager := get_node_or_null("/root/GameManager")
	if game_manager != null:
		game_manager.gold_changed.connect(_on_gold_changed)
		game_manager.keys_changed.connect(_on_keys_changed)

func _process(delta: float) -> void:
	_poll_discovery(delta)

	if not _game_started or get_tree().current_scene == null:
		return
	if _mode == Mode.HOST and _client_peer_id > 0:
		if _last_input_ms > 0 and Time.get_ticks_msec() - _last_input_ms > 250:
			var remote := _player_by_network_id(2)
			if remote:
				remote.network_input = {"aim": remote.aim_direction}
			_last_input_ms = 0
		_snapshot_timer -= delta
		if _snapshot_timer <= 0.0:
			_snapshot_timer = SNAPSHOT_INTERVAL
			_send_snapshot()
	elif _mode == Mode.CLIENT and _client_connected:
		var cur_move := Vector2(Input.get_axis("a", "d"), Input.get_axis("w", "s"))
		_input_timer -= delta
		if _input_timer <= 0.0 or cur_move != _last_sent_move:
			_input_timer = INPUT_INTERVAL
			_last_sent_move = cur_move
			_send_input()

# ============================================
# СОСТОЯНИЕ
# ============================================
func is_coop() -> bool:
	if not _game_started or _mode == Mode.NONE:
		return false
	if _mode == Mode.HOST:
		return _client_peer_id > 0
	return _client_connected

func is_host() -> bool:
	return _mode == Mode.HOST

func is_client() -> bool:
	return _mode == Mode.CLIENT

func has_lobby_client() -> bool:
	return _mode == Mode.HOST and _client_peer_id > 0

func is_lobby_active() -> bool:
	return _lobby_active

func lobby_name() -> String:
	return _lobby_name

func client_name() -> String:
	return _client_name

func local_ip() -> String:
	for address in IP.get_local_addresses():
		if address.count(".") == 3 and not address.begins_with("127."):
			return address
	return "127.0.0.1"

func consume_start_seed() -> int:
	return start_seed

func _default_player_name() -> String:
	var name := OS.get_environment("USERNAME")
	if name == "":
		name = OS.get_environment("USER")
	if name == "":
		name = "Игрок"
	return name

func _make_seed() -> int:
	return int(Time.get_unix_time_from_system() * 1000.0) ^ int(Time.get_ticks_usec())

# ============================================
# ЛОББИ
# ============================================
func host_lobby() -> bool:
	reset_session()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(GAME_PORT, 1)
	if err != OK:
		emit_signal("connection_failed", "Не удалось открыть сервер (порт %d занят)." % GAME_PORT)
		return false
	multiplayer.multiplayer_peer = peer
	_mode = Mode.HOST
	_lobby_active = true
	_start_discovery_host()
	lobby_state_changed.emit()
	return true

func join_lobby(address: String, port: int = GAME_PORT) -> bool:
	var host := address.strip_edges()
	if host == "":
		host = "127.0.0.1"
	reset_session()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(host, port)
	if err != OK:
		emit_signal("connection_failed", "Не удалось подключиться к %s:%d." % [host, port])
		return false
	multiplayer.multiplayer_peer = peer
	_mode = Mode.CLIENT
	_lobby_active = true
	return true

func host_start_game(map_code: int = 0) -> bool:
	if not is_host() or not has_lobby_client():
		return false
	start_seed = map_code if map_code != 0 else _make_seed()
	_game_started = true
	_lobby_active = false
	_stop_discovery()
	rpc("_client_start_game", start_seed)
	call_deferred("_enter_game_scene")
	return true

func client_scene_ready() -> void:
	if is_client() and _client_connected:
		rpc_id(1, "_server_client_scene_ready")

func reset_session() -> void:
	_room_epoch = 0
	_frame_id = 0
	_parts.clear()
	applied_frames = 0
	action_serial = 0
	largest_fragment = 0
	_last_input_ms = 0
	_stop_discovery()
	var peer := multiplayer.multiplayer_peer
	if peer != null:
		peer.close()
	multiplayer.multiplayer_peer = null
	_mode = Mode.NONE
	_lobby_active = false
	_game_started = false
	_client_connected = false
	_client_peer_id = 0
	_client_name = ""
	start_seed = 0
	_level_round_active = false
	_host_level_chosen = false
	_client_level_chosen = false
	if get_tree() != null:
		get_tree().paused = false

func leave_lobby() -> void:
	reset_session()

func _enter_game_scene() -> void:
	if get_tree() != null:
		_level_round_active = false
		_loadout_received = false
		_host_level_chosen = false
		_client_level_chosen = false
		_parts.clear()
		get_tree().paused = false
		get_tree().change_scene_to_file(MAIN_SCENE)

func request_pause(enabled: bool) -> void:
	if not is_coop():
		return
	if is_client():
		rpc_id(1, "_request_party_pause", enabled, _room_epoch)
	elif _set_party_pause(enabled):
		rpc_id(_client_peer_id, "_client_party_pause", enabled)

@rpc("any_peer", "call_remote", "reliable")
func _request_party_pause(enabled: bool, epoch: int) -> void:
	if is_host() and multiplayer.get_remote_sender_id() == _client_peer_id and epoch == _room_epoch:
		request_pause(enabled)

@rpc("authority", "call_remote", "reliable")
func _client_party_pause(enabled: bool) -> void:
	if is_client() and is_coop():
		_set_party_pause(enabled)

func _set_party_pause(enabled: bool) -> bool:
	var menu := get_tree().get_first_node_in_group("pause_menu")
	if not menu or _level_round_active or menu.visible == enabled:
		return false
	# Не снимаем остановку игры у других экранов, например после поражения.
	if get_tree().paused and not menu.visible:
		return false
	menu.display_pause(enabled)
	return true

func _return_to_menu(reason: String) -> void:
	if get_tree() == null:
		return
	var was_playing := _game_started
	var room_manager := get_node_or_null("/root/RoomManager")
	if room_manager != null and room_manager.has_method("network_clear_end_choice"):
		room_manager.network_clear_end_choice()
	reset_session()
	session_ended.emit(reason)
	if was_playing and get_tree().current_scene != null:
		var scene_path := String(get_tree().current_scene.scene_file_path)
		if scene_path != MENU_SCENE:
			get_tree().change_scene_to_file(MENU_SCENE)

func _on_peer_connected(peer_id: int) -> void:
	if not is_host():
		return
	# Один напарник: второй клиент не подключаем.
	if _client_peer_id != 0 and _client_peer_id != peer_id:
		return
	_client_peer_id = peer_id
	lobby_state_changed.emit()

func _on_peer_disconnected(peer_id: int) -> void:
	if is_host() and peer_id == _client_peer_id:
		_client_peer_id = 0
		_client_connected = false
		_client_name = ""
		# Клиент мог отключиться во время общего выбора навыков: пауза
		# больше некому снимать, поэтому раунд завершаем принудительно.
		_level_round_active = false
		_host_level_chosen = false
		_client_level_chosen = false
		if get_tree() != null:
			var pause := get_tree().get_first_node_in_group("pause_menu")
			if not pause or not pause.visible:
				get_tree().paused = false
		lobby_state_changed.emit()
		if _game_started:
			var gm := get_node_or_null("/root/GameManager")
			if gm != null:
				gm.show_message("Напарник отключился. Продолжаем в одиночку.")
			_despawn_network_player(2)

func _on_connected_to_server() -> void:
	if _mode != Mode.CLIENT:
		return
	_client_connected = true
	_lobby_active = true
	lobby_joined.emit()
	rpc_id(1, "_server_client_joined", _lobby_name)

func _on_connection_failed() -> void:
	reset_session()
	emit_signal("connection_failed", "Не удалось подключиться к лобби.")
	# Вызывающий экран уже мог закрыться — состояние сброшено.

func _on_server_disconnected() -> void:
	if _mode != Mode.CLIENT:
		return
	_return_to_menu("Соединение с хостом потеряно.")

# ============================================
# LAN-ОБНАРУЖЕНИЕ
# ============================================
func start_lan_discovery() -> void:
	_stop_discovery()
	_lan_lobbies.clear()
	_discovery_client = PacketPeerUDP.new()
	var err := _discovery_client.bind(0, "0.0.0.0")
	if err != OK:
		_discovery_client = null
		emit_signal("connection_failed", "Не удалось запустить поиск лобби в локальной сети.")
		return
	_discovery_client.set_broadcast_enabled(true)
	_discovery_timer = 0.0
	lobbies_changed.emit([])

func stop_lan_discovery() -> void:
	if _discovery_client != null:
		_discovery_client.close()
	_discovery_client = null
	_lan_lobbies.clear()
	lobbies_changed.emit([])

func _start_discovery_host() -> void:
	_discovery_host = PacketPeerUDP.new()
	var err := _discovery_host.bind(DISCOVERY_PORT, "0.0.0.0")
	if err != OK:
		_discovery_host = null

func _stop_discovery() -> void:
	if _discovery_host != null:
		_discovery_host.close()
		_discovery_host = null
	if _discovery_client != null:
		_discovery_client.close()
		_discovery_client = null
	_lan_lobbies.clear()
	_discovery_timer = 0.0

func _poll_discovery(delta: float) -> void:
	if _discovery_host != null:
		while _discovery_host.get_available_packet_count() > 0:
			var packet := _discovery_host.get_packet()
			var from_ip := _discovery_host.get_packet_ip()
			var from_port := _discovery_host.get_packet_port()
			if packet.get_string_from_utf8() != DISCOVERY_REQUEST:
				continue
			var reply := {
				"name": _lobby_name,
				"port": GAME_PORT,
				"players": 2 if _client_peer_id > 0 else 1,
				"max_players": 2,
			}
			_discovery_host.set_dest_address(from_ip, from_port)
			_discovery_host.put_packet(JSON.stringify(reply).to_utf8_buffer())

	if _discovery_client == null:
		return
	var changed := false
	_discovery_timer -= delta
	if _discovery_timer <= 0.0:
		_discovery_timer = DISCOVERY_INTERVAL
		_discovery_client.set_dest_address("255.255.255.255", DISCOVERY_PORT)
		_discovery_client.put_packet(DISCOVERY_REQUEST.to_utf8_buffer())

	while _discovery_client.get_available_packet_count() > 0:
		var packet := _discovery_client.get_packet()
		var from_ip := _discovery_client.get_packet_ip()
		if from_ip == "":
			continue
		var parsed: Variant = JSON.parse_string(packet.get_string_from_utf8())
		if not (parsed is Dictionary):
			continue
		var entry := {
			"ip": from_ip,
			"name": String((parsed as Dictionary).get("name", "Лобби")),
			"port": int((parsed as Dictionary).get("port", GAME_PORT)),
			"players": int((parsed as Dictionary).get("players", 1)),
			"last_seen": Time.get_ticks_msec(),
		}
		_lan_lobbies[from_ip] = entry
		changed = true

	var now := Time.get_ticks_msec()
	for key in _lan_lobbies.keys():
		var entry: Dictionary = _lan_lobbies[key]
		if now - int(entry.get("last_seen", 0)) > LOBBY_TIMEOUT_MS:
			_lan_lobbies.erase(key)
			changed = true
	if changed:
		lobbies_changed.emit(_discovery_entries())

func _discovery_entries() -> Array:
	var entries: Array = _lan_lobbies.values()
	entries.sort_custom(func(a, b): return String(a.get("name", "")) < String(b.get("name", "")))
	return entries

# ============================================
# RPC: ВХОД В ИГРУ
# ============================================
@rpc("any_peer", "call_remote", "reliable")
func _server_client_joined(player_name: String) -> void:
	if not is_host():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0 or sender != _client_peer_id:
		return
	_client_name = player_name.strip_edges()
	if _client_name == "":
		_client_name = "Игрок 2"
	lobby_state_changed.emit()

@rpc("authority", "call_remote", "reliable")
func _client_start_game(seed_value: int) -> void:
	if not is_client():
		return
	start_seed = int(seed_value)
	_game_started = true
	_lobby_active = false
	_stop_discovery()
	game_started.emit()
	call_deferred("_enter_game_scene")

@rpc("any_peer", "call_remote", "reliable")
func _server_client_scene_ready() -> void:
	if not is_host():
		return
	if multiplayer.get_remote_sender_id() != _client_peer_id:
		return
	_send_room_state()

# ============================================
# RPC: ВВОД И ДЕЙСТВИЯ КЛИЕНТА
# ============================================
@rpc("any_peer", "call_remote", "unreliable_ordered")
func _server_receive_input(x: float, y: float, aim: Vector2) -> void:
	if not is_host():
		return
	if multiplayer.get_remote_sender_id() != _client_peer_id:
		return
	var player := _player_by_network_id(2)
	if player == null:
		return
	if not is_finite(x) or not is_finite(y) or not aim.is_finite():
		return
	_last_input_ms = Time.get_ticks_msec()
	player.network_input = {
		"x": clampf(x, -1.0, 1.0),
		"y": clampf(y, -1.0, 1.0),
		"aim": aim.normalized() if aim.length_squared() > 0.0001 else Vector2.RIGHT,
	}

@rpc("any_peer", "call_remote", "reliable")
func _server_client_attack(aim: Vector2, epoch: int) -> void:
	if not is_host() or epoch != _room_epoch:
		return
	if multiplayer.get_remote_sender_id() != _client_peer_id:
		return
	var player := _player_by_network_id(2)
	if player == null:
		return
	if not aim.is_finite() or get_tree().paused:
		return
	if aim.length_squared() > 0.0001:
		player.aim_direction = aim.normalized()
		player.network_input["aim"] = player.aim_direction
	if player.has_method("start_attack"):
		player.start_attack()

@rpc("any_peer", "call_remote", "reliable")
func _server_client_skill(slot_index: int, aim: Vector2, epoch: int, serial: int) -> void:
	if not is_host():
		return
	if multiplayer.get_remote_sender_id() != _client_peer_id:
		return
	var player := _player_by_network_id(2)
	if player == null:
		return
	action_serial = serial
	if epoch != _room_epoch or not aim.is_finite() or get_tree().paused:
		return
	if aim.length_squared() > 0.0001:
		player.aim_direction = aim.normalized()
		player.network_input["aim"] = player.aim_direction
	var manager := player.get_node_or_null("SkillManager")
	if manager != null:
		manager.use_skill(slot_index)

func send_dodge(direction: Vector2) -> void:
	if is_client():
		action_serial += 1
		rpc_id(1, "_request_dodge", direction, _room_epoch, action_serial)
	elif is_host() and _client_peer_id > 0:
		rpc_id(_client_peer_id, "_mirror_dodge", direction)

@rpc("any_peer", "call_remote", "reliable")
func _request_dodge(direction: Vector2, epoch: int, serial: int) -> void:
	if not is_host() or multiplayer.get_remote_sender_id() != _client_peer_id:
		return
	action_serial = serial
	if epoch != _room_epoch:
		return
	var player := _player_by_network_id(2)
	if player and direction.is_finite() and not get_tree().paused:
		player.try_dodge(direction)

@rpc("authority", "call_remote", "reliable")
func _mirror_dodge(direction: Vector2) -> void:
	var player := _player_by_network_id(1)
	if player and is_client():
		SkillVisuals.wind_gust(player.get_parent(), player.global_position, direction)
		SoundManager.play("dash")

func client_send_attack(aim: Vector2) -> void:
	if is_client() and _client_connected:
		rpc_id(1, "_server_client_attack", aim, _room_epoch)

func client_send_skill(slot_index: int, aim: Vector2 = Vector2.ZERO) -> void:
	if is_client() and _client_connected:
		action_serial += 1
		rpc_id(1, "_server_client_skill", slot_index, aim, _room_epoch, action_serial)

func client_request_transition(direction: String) -> void:
	if is_client() and _client_connected:
		rpc_id(1, "_server_client_transition", direction, _room_epoch)

@rpc("any_peer", "call_remote", "reliable")
func _server_client_transition(direction: String, epoch: int) -> void:
	if not is_host():
		return
	if multiplayer.get_remote_sender_id() != _client_peer_id:
		return
	var room_manager := get_node_or_null("/root/RoomManager")
	if room_manager == null or epoch != _room_epoch or get_tree().paused:
		return
	var room = room_manager.current_room
	var player := _player_by_network_id(2)
	if not is_instance_valid(room) or not room.doors_opened or not player or player.is_dead:
		return
	if not room.doors.get(direction, {}).get("exists", false) or room._is_door_locked(direction):
		return
	# Допуск на задержку ввода. Контакт с дверью также обрабатывает сам хост.
	if player.global_position.distance_to(room.get_door_spawn_position(direction)) <= 150.0:
		room_manager.transition_to_room(direction)

func host_broadcast_attack(player_id: int, aim: Vector2) -> void:
	if is_host() and _client_peer_id > 0:
		rpc("_client_remote_attack", player_id, aim)

@rpc("authority", "call_remote", "reliable")
func _client_remote_attack(player_id: int, aim: Vector2) -> void:
	if not is_client():
		return
	var player := _player_by_network_id(player_id)
	if player == null or not player.has_method("start_attack"):
		return
	if aim.length_squared() > 0.0001:
		player.aim_direction = aim.normalized()
	player.start_attack()

func host_broadcast_skill(player_id: int, slot_index: int, aim: Vector2 = Vector2.ZERO) -> void:
	if is_host() and _client_peer_id > 0:
		rpc_id(_client_peer_id, "_client_remote_skill", player_id, slot_index, aim)

@rpc("authority", "call_remote", "reliable")
func _client_remote_skill(player_id: int, slot_index: int, aim: Vector2 = Vector2.ZERO) -> void:
	if not is_client():
		return
	var player := _player_by_network_id(player_id)
	if player == null:
		return
	if aim.length_squared() > 0.0001:
		player.aim_direction = aim.normalized()
	var manager := player.get_node_or_null("SkillManager")
	if manager != null and manager.has_method("network_use"):
		manager.network_use(slot_index)

# ============================================
# RPC: СНАПШОТЫ
# ============================================
func _send_snapshot() -> void:
	if not is_host() or _client_peer_id <= 0 or not is_instance_valid(RoomManager.current_room) or not RoomManager.current_room.is_inside_tree():
		return
	var players: Array = []
	for node in get_tree().get_nodes_in_group("player"):
		if not (node is Node2D) or not node.has_method("network_state"):
			continue
		if int(node.get("network_id")) <= 0:
			continue
		players.append(node.network_state())

	var enemies: Array = []
	var projectiles: Array = []
	var doors_open := true
	var room_manager := get_node_or_null("/root/RoomManager")
	if room_manager != null:
		var room = room_manager.current_room
		if room != null and is_instance_valid(room):
			if room.has_method("network_enemy_states"):
				enemies = room.network_enemy_states()
			if room.has_method("network_projectile_states"):
				projectiles = room.network_projectile_states()
			if "doors_opened" in room:
				doors_open = bool(room.doors_opened)
	if _room_epoch == 0:
		return
	var raw := var_to_bytes({
		"score": Vector3i(GameManager.kills,GameManager.clear_count,GameManager.flawless_count),
		"players": players,
		"enemies": enemies,
		"projectiles": projectiles,
		"doors_open": doors_open,
	})

	var packet := raw.compress(FileAccess.COMPRESSION_ZSTD)
	_frame_id += 1
	var count := ceili(float(packet.size()) / FRAGMENT_BYTES)
	for i in count:
		var part := packet.slice(i * FRAGMENT_BYTES, (i + 1) * FRAGMENT_BYTES)
		largest_fragment = maxi(largest_fragment, part.size())
		rpc_id(_client_peer_id, "_receive_frame", _room_epoch, _frame_id, i, count, raw.size(), part)

@rpc("authority", "call_remote", "unreliable", 1)
func _receive_frame(epoch: int, seq: int, index: int, count: int, size: int, part: PackedByteArray) -> void:
	if not is_client() or epoch != _room_epoch or seq <= _frame_id:
		return
	if index < 0 or index >= count or count > 512 or size < 1 or size > MAX_FRAME or part.size() > FRAGMENT_BYTES:
		return
	if not _parts.has(seq):
		_parts[seq] = {}
	var frame: Dictionary = _parts[seq]
	frame[index] = part
	for old in _parts.keys():
		if old < seq - 3:
			_parts.erase(old)
	if frame.size() != count:
		return
	var packet := PackedByteArray()
	for i in count:
		packet.append_array(frame[i])
	_parts.erase(seq)
	var data: Variant = bytes_to_var(packet.decompress(size, FileAccess.COMPRESSION_ZSTD))
	if data is Dictionary:
		_frame_id = seq
		applied_frames += 1
		_client_apply_snapshot(data)

func _client_apply_snapshot(payload: Dictionary) -> void:
	if not is_client() or not is_instance_valid(RoomManager.current_room) or not RoomManager.current_room.is_inside_tree():
		return
	if payload.has("score"):
		var score: Vector3i = payload.score
		GameManager.kills = score.x
		GameManager.clear_count = score.y
		GameManager.flawless_count = score.z
	var players: Array = payload.get("players", [])
	for state in players:
		if not (state is Dictionary):
			continue
		var player := _player_by_network_id(int((state as Dictionary).get("id", 0)))
		if player != null and player.has_method("network_apply_state"):
			player.network_apply_state(state)

	var room_manager := get_node_or_null("/root/RoomManager")
	if room_manager == null:
		return
	var room = room_manager.current_room
	if room == null or not is_instance_valid(room):
		return
	if room.has_method("network_apply_enemies"):
		room.network_apply_enemies(payload.get("enemies", []))
	if room.has_method("network_apply_projectiles"):
		room.network_apply_projectiles(payload.get("projectiles", []))
	if room.has_method("network_set_doors"):
		room.network_set_doors(bool(payload.get("doors_open", true)))

func _send_input() -> void:
	var player := _player_by_network_id(2)
	if player == null or not is_instance_valid(player):
		return
	var movement := Input.get_vector("a","d","w","s") if player.get("_window_focused") != false else Vector2.ZERO
	var aim: Vector2 = player.aim_direction
	rpc_id(1, "_server_receive_input", movement.x, movement.y, aim)

func _player_by_network_id(network_id: int) -> Node2D:
	for node in get_tree().get_nodes_in_group("player"):
		if node is Node2D and int(node.get("network_id")) == network_id:
			return node as Node2D
	return null

func _despawn_network_player(network_id: int) -> void:
	var player := _player_by_network_id(network_id)
	if player != null:
		player.queue_free()

# ============================================
# RPC: КОМНАТЫ И ОБЪЕКТЫ
# ============================================
func host_room_loaded(room_pos: Vector2i, spawn_side: String) -> void:
	if not is_host() or _client_peer_id <= 0:
		return
	var features: Array = []
	var doors_open := true
	var room_manager := get_node_or_null("/root/RoomManager")
	if room_manager != null:
		var room = room_manager.current_room
		if room != null and is_instance_valid(room):
			if room.has_method("network_feature_states"):
				features = room.network_feature_states()
			if "doors_opened" in room:
				doors_open = bool(room.doors_opened)
	_room_epoch += 1
	rpc("_client_load_room", {
		"epoch": _room_epoch,
		"floor": int(GameManager.current_floor),
		"time": float(GameManager.run_time),
		"pos": room_pos,
		"side": spawn_side,
		"features": features,
		"doors_open": doors_open,
	})

func _send_room_state() -> void:
	var room_manager := get_node_or_null("/root/RoomManager")
	if room_manager == null or room_manager.current_room == null:
		return
	host_room_loaded(room_manager.current_room_pos, room_manager.current_entry_side)

@rpc("authority", "call_remote", "reliable")
func _client_load_room(payload: Dictionary) -> void:
	if not is_client():
		return
	var room_manager := get_node_or_null("/root/RoomManager")
	if room_manager == null:
		return
	_room_epoch = int(payload["epoch"])
	_parts.clear()
	room_manager.network_load_room(
		payload.get("pos", Vector2i.ZERO),
		String(payload.get("side", "")),
		int(payload.get("floor", 1)),
		float(payload.get("time", 0.0)),
		payload.get("features", []),
		bool(payload.get("doors_open", true))
	)

func host_end_choice_continue() -> void:
	if not is_host() or _client_peer_id <= 0:
		return
	rpc("_client_end_choice_continue")

@rpc("authority", "call_remote", "reliable")
func _client_end_choice_continue() -> void:
	if not is_client():
		return
	var room_manager := get_node_or_null("/root/RoomManager")
	if room_manager != null and room_manager.has_method("network_end_choice_continue"):
		room_manager.network_end_choice_continue()

## Хост открыл экран выбора после третьего босса: клиент показывает такой же
## экран в режиме ожидания и встаёт на паузу.
func host_show_end_choice() -> void:
	if not is_host() or _client_peer_id <= 0:
		return
	rpc("_client_show_end_choice")

@rpc("authority", "call_remote", "reliable")
func _client_show_end_choice() -> void:
	if not is_client():
		return
	var room_manager := get_node_or_null("/root/RoomManager")
	if room_manager != null and room_manager.has_method("show_end_choice"):
		room_manager.show_end_choice()

func host_feature_opened(uid: String, item_id: String) -> void:
	if is_host() and _client_peer_id > 0:
		rpc("_client_feature_opened", uid, item_id)

@rpc("authority", "call_remote", "reliable")
func _client_feature_opened(uid: String, item_id: String) -> void:
	if not is_client():
		return
	var room = _current_room()
	if room != null and room.has_method("network_feature_opened"):
		room.network_feature_opened(uid, item_id)

func host_feature_loot_taken(uid: String) -> void:
	if is_host() and _client_peer_id > 0:
		rpc("_client_feature_loot_taken", uid)

@rpc("authority", "call_remote", "reliable")
func _client_feature_loot_taken(uid: String) -> void:
	if not is_client():
		return
	var room = _current_room()
	if room != null and room.has_method("network_feature_loot_taken"):
		room.network_feature_loot_taken(uid)

func host_feature_removed(uid: String) -> void:
	if is_host() and _client_peer_id > 0:
		rpc("_client_feature_removed", uid)

@rpc("authority", "call_remote", "reliable")
func _client_feature_removed(uid: String) -> void:
	if not is_client():
		return
	var room = _current_room()
	if room != null and room.has_method("network_feature_removed"):
		room.network_feature_removed(uid)

func host_feature_spawned(kind: String, data: Dictionary, cell: Vector2i, uid: String) -> void:
	if is_host() and _client_peer_id > 0:
		rpc("_client_feature_spawned", kind, data, cell, uid)

@rpc("authority", "call_remote", "reliable")
func _client_feature_spawned(kind: String, data: Dictionary, cell: Vector2i, uid: String) -> void:
	if not is_client():
		return
	var room = _current_room()
	if room != null and room.has_method("network_spawn_feature"):
		room.network_spawn_feature(kind, data, cell, uid)

func host_unlock_lock(lock_id: String) -> void:
	if is_host() and _client_peer_id > 0 and lock_id != "":
		rpc("_client_unlock_lock", lock_id)

@rpc("authority", "call_remote", "reliable")
func _client_unlock_lock(lock_id: String) -> void:
	if not is_client():
		return
	var room = _current_room()
	if room != null and room.has_method("network_open_lock"):
		room.network_open_lock(lock_id)

func _current_room():
	var room_manager := get_node_or_null("/root/RoomManager")
	if room_manager == null:
		return null
	return room_manager.current_room

# ============================================
# ОБЩИЕ НАГРАДЫ
# ============================================
func grant_shared_xp(amount: float, fixed := false) -> void:
	if not is_host() or not is_coop() or amount <= 0:
		return
	var reward := amount if fixed else XPComponent.scaled_xp_for(amount, GameManager.get_difficulty())
	for node in get_tree().get_nodes_in_group("player"):
		var xp := node.get_node_or_null("XPComponent")
		if xp != null:
			xp.add_xp(reward, true)
			if _client_peer_id > 0 and node == _player_by_network_id(2):
				rpc("_client_shared_xp", xp.current_level, xp.current_xp)

@rpc("authority", "call_remote", "reliable")
func _client_shared_xp(level: int, remaining: float) -> void:
	if not is_client():
		return
	var player := _player_by_network_id(2)
	if player != null:
		var xp := player.get_node_or_null("XPComponent")
		if xp != null:
			xp.set_network_state(level, remaining)

func revive_players() -> void:
	if not is_host():
		return
	for node in get_tree().get_nodes_in_group("player"):
		if node.has_method("network_revive"):
			node.network_revive()

func _on_gold_changed(total: int) -> void:
	if _syncing_shared or not is_host() or not is_coop():
		return
	rpc("_client_set_gold", total)

@rpc("authority", "call_remote", "reliable")
func _client_set_gold(total: int) -> void:
	var gm := get_node_or_null("/root/GameManager")
	if gm == null:
		return
	_syncing_shared = true
	gm.set_gold(total)
	_syncing_shared = false

func _on_keys_changed(count: int) -> void:
	if _syncing_shared or not is_host() or not is_coop():
		return
	rpc("_client_set_keys", count)

@rpc("authority", "call_remote", "reliable")
func _client_set_keys(count: int) -> void:
	var gm := get_node_or_null("/root/GameManager")
	if gm == null:
		return
	_syncing_shared = true
	gm.set_keys(count)
	_syncing_shared = false

# ============================================
# ОБЩИЙ УРОВЕНЬ И МЕНЮ НАВЫКОВ
# ============================================
func is_level_round_active() -> bool:
	return _level_round_active

func host_begin_level_round() -> void:
	if not is_host() or not is_coop() or _level_round_active:
		return
	_loadout_received = false
	_level_round_active = true
	_host_level_chosen = false
	_client_level_chosen = false
	var level := 1
	var player := _player_by_network_id(1)
	if player != null:
		var xp := player.get_node_or_null("XPComponent")
		if xp != null:
			level = int(xp.current_level)
	rpc("_client_level_up_requested", level)

@rpc("authority", "call_remote", "reliable")
func _client_level_up_requested(new_level: int) -> void:
	if not is_client():
		return
	_loadout_received = false
	_level_round_active = true
	_client_level_chosen = false
	level_up_requested.emit(new_level)

func submit_loadout(loadout: Array) -> void:
	if is_client() and _client_connected:
		rpc_id(1, "_server_submit_loadout", loadout)

@rpc("any_peer", "call_remote", "reliable")
func _server_submit_loadout(loadout: Array) -> void:
	if not is_host():
		return
	if multiplayer.get_remote_sender_id() != _client_peer_id:
		return
	var player := _player_by_network_id(2)
	if player == null:
		return
	var manager := player.get_node_or_null("SkillManager")
	if manager == null or not _level_round_active or _loadout_received:
		return
	if manager.valid_upgrade(loadout):
		manager.apply_loadout(loadout)
		_loadout_received = true
	else:
		rpc_id(_client_peer_id, "_client_apply_loadout", 2, manager.export_loadout())

func notify_level_up_menu_closed() -> void:
	if not is_coop():
		return
	if is_host():
		_host_level_chosen = true
		_broadcast_host_loadout()
		_maybe_finish_level_round()
	else:
		rpc_id(1, "_server_level_menu_closed")

func _broadcast_host_loadout() -> void:
	var player := _player_by_network_id(1)
	if player == null or _client_peer_id <= 0:
		return
	var manager := player.get_node_or_null("SkillManager")
	if manager != null and manager.has_method("export_loadout"):
		rpc("_client_apply_loadout", 1, manager.export_loadout())

@rpc("authority", "call_remote", "reliable")
func _client_apply_loadout(player_id: int, loadout: Array) -> void:
	if not is_client():
		return
	var player := _player_by_network_id(player_id)
	if player == null:
		return
	var manager := player.get_node_or_null("SkillManager")
	if manager != null and manager.has_method("apply_loadout"):
		manager.apply_loadout(loadout)

@rpc("any_peer", "call_remote", "reliable")
func _server_level_menu_closed() -> void:
	if not is_host():
		return
	if multiplayer.get_remote_sender_id() != _client_peer_id:
		return
	_client_level_chosen = true
	_maybe_finish_level_round()

func _maybe_finish_level_round() -> void:
	if not is_host() or not _level_round_active:
		return
	if not _host_level_chosen or not _client_level_chosen:
		return
	_level_round_active = false
	_host_level_chosen = false
	_client_level_chosen = false
	if get_tree() != null:
		get_tree().paused = false
	rpc("_client_level_round_finished")
	level_up_round_finished.emit()

@rpc("authority", "call_remote", "reliable")
func _client_level_round_finished() -> void:
	if not is_client():
		return
	_level_round_active = false
	_client_level_chosen = false
	if get_tree() != null:
		get_tree().paused = false
	level_up_round_finished.emit()
