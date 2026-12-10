extends Node2D

## Точка входа игровой сцены.
##
## Забег стартует здесь: RoomManager создаёт новый seed (или берёт явный
## --seed=N из аргументов), генерирует этаж 1 и загружает стартовую комнату.

const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")

@onready var room_container = $RoomContainer

func _ready() -> void:
	RoomManager.room_container = room_container
	# Камера статична относительно центра комнаты и не ездит за игроком.
	$Player.add_to_group("player")

	var network := get_node_or_null("/root/NetworkManager")
	var seed_value := _seed_from_args()
	if network != null and (network.is_host() or network.is_client()):
		seed_value = network.consume_start_seed()
		_setup_coop_players(network)
	else:
		$Player.network_id = 0

	RoomManager.start_run(seed_value)
	if network != null and network.is_client():
		# Хост пришлёт состояние стартовой комнаты, когда клиент уже в сцене.
		network.client_scene_ready()

	# ⭐ ОТЛАДКА: позиция игрока
	print("Player position: ", $Player.global_position)
	print("RoomContainer position: ", room_container.global_position)

## Второй игрок создаётся в той же сцене у обоих участников.
## Хост управляет своим первым игроком и симулирует второго по вводу клиента;
## клиент управляет своим первым игроком (network_id=2) и рисует зеркало хоста.
func _setup_coop_players(network: Node) -> void:
	if network.is_host():
		$Player.network_id = 1
		$Player.apply_network_tint()
		_spawn_network_player(2, false, true, "Player2")
	else:
		$Player.network_id = 2
		$Player.apply_network_tint()
		_spawn_network_player(1, true, true, "Player1Remote")

func _spawn_network_player(network_id: int, follow_snapshot: bool,
		remote: bool, node_name: String) -> Node2D:
	var player := PLAYER_SCENE.instantiate() as Node2D
	player.name = node_name
	player.set("network_id", network_id)
	player.set("network_follow_snapshot", follow_snapshot)
	player.set("network_remote", remote)
	add_child(player)
	return player

## Явный seed для воспроизведения: godot --path . -- --seed=12345
## 0 означает «взять seed текущего времени» (см. RoomManager.start_run).
func _seed_from_args() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			var raw := arg.substr("--seed=".length())
			if raw.is_valid_int():
				return int(raw)
	return 0
