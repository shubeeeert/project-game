extends Node

# ⭐ СИГНАЛ ДЛЯ МИНИ-КАРТЫ
var next_seed: int = 0

signal room_changed(new_pos: Vector2i, room_type: String)

const EndChoiceScreenScript = preload("res://scripts/end_choice_screen.gd")
const MAIN_SCENE := "res://scenes/main.tscn"
const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"

var room_scenes: Dictionary = {
	"start": preload("res://scenes/rooms/room_start.tscn"),
	"normal": preload("res://scenes/rooms/room_normal.tscn"),
	"boss": preload("res://scenes/rooms/room_boss.tscn")
}

var current_room: Node2D = null
var current_room_pos: Vector2i = Vector2i.ZERO
var room_container: Node2D = null

## Смещение между соседними комнатами на карте (одна комната = один шаг,
## но контейнер сдвигается на размер комнаты + запас для дверей).
## Зазор между соседними комнатами на карте (28px) сверх ширины комнаты.
var room_spacing: Vector2 = Vector2(RoomGrid.ROOM_WIDTH + 28.0, 600.0)

## Сторона текущей комнаты, у которой появился игрок ("" — центр).
var current_entry_side: String = ""

## История переходов: последний элемент — комната перед текущей.
var room_history: Array[Vector2i] = []

## Экран выбора после третьего босса (создаётся по требованию).
var _end_choice_screen: CanvasLayer = null

## Защита от двойного перехода: дверь может сработать у обоих игроков,
## а клиент дополнительно присылает запрос хосту.
var _last_transition_ms: int = 0
## Клиент применяет присланную комнату и не должен отправлять её обратно.
var _network_applying_room: bool = false

func _ready() -> void:
	MapGenerator.generate_map()

## Начать новый забег. seed=0 означает «взять seed текущего времени»;
## явный seed нужен тестам и воспроизведению конкретного забега.
func start_run(seed_value: int = 0) -> void:
	_clear_end_choice_screen()
	if seed_value == 0:
		seed_value = _make_run_seed()
	if current_room != null and is_instance_valid(current_room):
		if current_room.get_parent() != null:
			current_room.get_parent().remove_child(current_room)
		current_room.queue_free()
	current_room = null
	GameManager.reset_run(seed_value)
	MapGenerator.begin_run(seed_value)
	GameManager.notify_keys_changed()
	room_history.clear()
	if room_container != null:
		_load_room_internal(MapGenerator.starting_room, "")

func _make_run_seed() -> int:
	## Не глобальный randi(): seed забега — просто метка времени.
	return int(Time.get_unix_time_from_system() * 1000.0) ^ int(Time.get_ticks_usec())

## Переход на следующий этаж. Вызывается из портала в комнате босса.
func advance_floor() -> void:
	load_floor(GameManager.current_floor + 1)

## Загрузка выбранного этажа. Используется порталом и инструментами
## разработчика: карта перегенерируется, игрок возвращается в стартовую
## комнату, предметы и характеристики при этом сохраняются.
func load_floor(value: int) -> void:
	GameManager.set_floor(value)
	MapGenerator.go_to_floor(GameManager.current_floor)
	GameManager.notify_keys_changed()
	room_history.clear()
	_heal_player_after_floor()

	if room_container != null:
		_load_room_internal(MapGenerator.starting_room, "")
	GameManager.show_message("ЭТАЖ %d" % GameManager.current_floor)

func _heal_player_after_floor() -> void:
	for player in get_tree().get_nodes_in_group("player"):
		var health = player.get_node_or_null("HealthComponent")
		if health:
			health.heal(int(ceil(float(health.max_health) * 0.25)))

## После босса третьего этажа: выбор «продолжить» или «завершить».
## Ставит дерево на паузу; экран сам обрабатывает кнопки.
func show_end_choice() -> void:
	if _end_choice_screen != null and is_instance_valid(_end_choice_screen):
		return
	_end_choice_screen = EndChoiceScreenScript.new()
	_end_choice_screen.name = "EndChoiceScreen"
	_end_choice_screen.continue_chosen.connect(_on_floor_three_continue)
	_end_choice_screen.new_run_chosen.connect(_on_floor_three_new_run)
	_end_choice_screen.menu_chosen.connect(_on_floor_three_menu)
	get_tree().root.add_child(_end_choice_screen)
	get_tree().paused = true
	var network := get_node_or_null("/root/NetworkManager")
	# В кооперативе решение принимает хост; клиент лишь ждёт его выбора.
	if network != null and network.has_method("is_client") and network.is_client() \
			and network.is_coop():
		_end_choice_screen.set_waiting_for_host()
	elif network != null and network.has_method("is_host") and network.is_host() \
			and network.is_coop():
		# Клиент тоже должен увидеть экран и встать на паузу.
		if network.has_method("host_show_end_choice"):
			network.host_show_end_choice()

func _clear_end_choice_screen() -> void:
	if _end_choice_screen != null and is_instance_valid(_end_choice_screen):
		_end_choice_screen.queue_free()
	_end_choice_screen = null

func _on_floor_three_continue() -> void:
	get_tree().paused = false
	_clear_end_choice_screen()
	# В кооперативе клиент должен снять паузу и убрать свой экран выбора,
	# прежде чем хост пришлёт комнату четвёртого этажа.
	var network := get_node_or_null("/root/NetworkManager")
	if network != null and network.has_method("host_end_choice_continue"):
		network.host_end_choice_continue()
	continue_run()

## Клиент получил выбор хоста «продолжить»: снимаем паузу и закрываем
## экран, дальше хост пришлёт состояние комнаты 4 этажа.
func network_end_choice_continue() -> void:
	network_clear_end_choice()

## Сетевое завершение забега: убираем экран выбора после третьего босса
## и снимаем паузу (клиент мог стоять на нём, когда хост вышел в меню).
func network_clear_end_choice() -> void:
	get_tree().paused = false
	_clear_end_choice_screen()

## Бесконечный режим: после третьего босса начинается этаж 4 на 60 комнат,
## затем этажи 5, 6 и дальше. Состояние забега не сбрасывается.
func continue_run() -> void:
	load_floor(4)

func _on_floor_three_new_run() -> void:
	get_tree().paused = false
	_clear_end_choice_screen()
	var network := get_node_or_null("/root/NetworkManager")
	if network != null and network.has_method("reset_session"):
		network.reset_session()
	reset_run()
	get_tree().change_scene_to_file(MAIN_SCENE)

func _on_floor_three_menu() -> void:
	get_tree().paused = false
	_clear_end_choice_screen()
	var network := get_node_or_null("/root/NetworkManager")
	if network != null and network.has_method("reset_session"):
		network.reset_session()
	reset_run()
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)

## Ключ получен: обновляем HUD и открываем соответствующую дверь,
## если она находится в текущей комнате.
func on_key_collected(lock_id: String) -> void:
	GameManager.notify_keys_changed()
	if current_room and is_instance_valid(current_room) and current_room.has_method("unlock_lock"):
		current_room.unlock_lock(lock_id)

## Сундук из случайной награды появляется в текущей комнате.
func spawn_reward_chest(global_pos: Vector2) -> void:
	if current_room == null or not is_instance_valid(current_room):
		return
	if not current_room.has_method("spawn_reward_chest_at"):
		return
	var local_pos := current_room.to_local(global_pos)
	var feature = current_room.spawn_reward_chest_at(local_pos)
	var network := get_node_or_null("/root/NetworkManager")
	if feature != null and network != null and network.has_method("is_host") \
			and network.is_host() and network.has_method("host_feature_spawned"):
		var cell: Vector2i = current_room.world_to_grid(feature.position)
		network.host_feature_spawned("chest", feature.data, cell, feature.uid)

## Единая награда за комнату, в которой были враги. roll позволяет тестам
## задавать результат детерминированно; в игре используется randf().
func grant_room_clear_reward(pos: Vector2i, roll: float = -1.0, flawless: bool = false) -> String:
	if not MapGenerator.mark_room_rewarded(pos):
		return ""
	GameManager.clear_count += 1
	var big: bool = MapGenerator.rooms.get(pos, {}).get("shape", "") == "big"
	XPComponent.award(get_tree(), XPComponent.clear_base(big, flawless))
	var prefix := ""
	if flawless:
		GameManager.flawless_count += 1
		prefix = "Без урона  +%d   ·   " % GameManager.grant_coins(5)
		preload("res://scripts/audio_event.gd").sfx(self, "coin")
	var kind := GameManager.roll_room_clear_reward(roll)
	match kind:
		"chest":
			if current_room != null and is_instance_valid(current_room):
				spawn_reward_chest(current_room.to_global(Vector2.ZERO))
			GameManager.show_message(prefix + "Награда за комнату: сундук!")
		"coins":
			var amount := GameManager.grant_coins(40)
			GameManager.show_message(prefix + "Награда за комнату: +%d монет" % amount)
		"key":
			GameManager.add_key()
			GameManager.show_message(prefix + "Награда за комнату: ключ!")
		_:
			GameManager.show_message(prefix + "Комната зачищена.")
	return kind

## Загрузить комнату.
## entry_direction — направление перехода (куда шёл игрок).
func load_room(pos: Vector2i, entry_direction: String = "") -> void:
	if room_container == null:
		push_warning("ERROR: room_container is null!")
		return

	# Стартовую комнату кладём в историю, чтобы было куда возвращаться.
	# История пополняется только первым запуском: обычные переходы
	# добавляются в transition_to_room.
	if current_room == null and room_history.is_empty():
		room_history.append(pos)

	# Игрок появляется у противоположной двери.
	var spawn_side: String = ""
	if entry_direction != "":
		spawn_side = RoomGrid.opposite_side(entry_direction)

	_load_room_internal(pos, spawn_side)

func _load_room_internal(pos: Vector2i, spawn_side: String) -> void:
	if room_container == null:
		push_warning("ERROR: room_container is null!")
		return

	# Данных нет — комнату не трогаем, иначе останемся с пустой сценой.
	var room_data = MapGenerator.get_room_data(pos)
	if room_data.is_empty():
		push_warning("ERROR: Room not found at ", pos)
		return

	var room_type = room_data["type"]
	var scene = room_scenes.get(room_type)
	if not scene:
		push_warning("ERROR: No scene for room type: ", room_type)
		return

	# Старую комнату убираем из контейнера и освобождаем.
	# remove_child до queue_free обязателен: иначе нода освобождается
	# только в конце кадра и попадает в глобальные списки дважды.
	if current_room != null and is_instance_valid(current_room):
		room_container.remove_child(current_room)
		current_room.queue_free()
	current_room = null

	current_room = scene.instantiate()
	room_container.add_child(current_room)
	_place_room(pos)

	current_room.room_position = pos
	current_room.setup(room_data)
	# Прямая загрузка арены или возврат по истории могут не иметь парного
	# входа. На боевой карте центр иногда занят ловушкой или самим боссом.
	var exits: Dictionary = room_data.get("doors",{})
	if not exits.get(spawn_side,false) and (spawn_side != "" or room_data.get("domain_type","") in ["NORMAL","BOSS"]):
		for candidate in ["up","right","down","left"]:
			if exits.get(candidate,false):
				spawn_side = candidate
				break

	current_room_pos = pos
	current_entry_side = spawn_side
	MapGenerator.current_room_pos = pos
	room_data["visited"] = true

	# ⭐ ПОМЕЧАЕМ ТЕКУЩУЮ КОМНАТУ КАК ОТКРЫТУЮ
	MapGenerator.mark_room_discovered(pos)

	# ⭐ ПОМЕЧАЕМ ВСЕХ СОСЕДЕЙ КАК ОТКРЫТЫЕ
	var directions = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
	for dir in directions:
		var neighbor_pos = pos + dir
		if MapGenerator.rooms.has(neighbor_pos):
			MapGenerator.mark_room_discovered(neighbor_pos)

	var player = get_tree().get_first_node_in_group("player")
	if player:
		_place_player(spawn_side)

	room_changed.emit(pos, room_type)
	if room_data.get("rest", false) and not MapGenerator.is_room_cleared(pos):
		_rest_party(pos)


	if not _network_applying_room:
		var network := get_node_or_null("/root/NetworkManager")
		if network != null and network.has_method("is_host") and network.is_host():
			network.host_room_loaded(pos, spawn_side)

# В тесном узле без безопасной клетки для врага группа может передохнуть.
func _rest_party(pos: Vector2i) -> void:
	MapGenerator.mark_room_cleared(pos)
	GameManager.show_message("Узел восстановления   ·   +10% здоровья")
	preload("res://scripts/audio_event.gd").sfx(self, "heal")
	for member in get_tree().get_nodes_in_group("player"):
		var hp := member.get_node_or_null("HealthComponent")
		if hp == null or hp.is_dead():
			continue
		var amount := mini(ceili(hp.max_health * 0.1), hp.max_health - hp.current_health)
		if not _network_applying_room:
			hp.heal(amount)
		SkillVisuals.heal_pulse(current_room, member.global_position, amount)

## Переносит контейнер с текущей комнатой в точку на карте.
## Камера привязана к контейнеру и «переезжает» вместе с ним.
func _place_room(pos: Vector2i) -> void:
	if room_container == null or current_room == null:
		return
	room_container.global_position = Vector2(pos) * room_spacing
	current_room.global_position = room_container.global_position

## Ставит всех игроков к двери с указанной стороны. В кооперативе оба
## участника всегда оказываются в одной комнате: второй встаёт чуть ближе
## к центру, чтобы персонажи не сливались в одну точку.
func _place_player(side: String) -> void:
	if current_room == null:
		return
	var players := get_tree().get_nodes_in_group("player")
	if players.is_empty():
		return
	var spawn_pos: Vector2 = current_room.get_center_spawn_position()
	if side != "":
		spawn_pos = current_room.get_door_spawn_position(side)
	# Порядок по сетевому id одинаков на хосте и клиенте, поэтому первый
	# игрок на обоих экранах оказывается в одной и той же точке.
	players.sort_custom(func(a, b):
		return int(a.get("network_id")) < int(b.get("network_id")))
	# Угловой вход в L-комнате не всегда направлен к центру прямоугольника.
	var inward: Vector2 = {"left":Vector2.RIGHT,"right":Vector2.LEFT,"up":Vector2.DOWN,"down":Vector2.UP}.get(side,Vector2.ZERO)
	for i in range(players.size()):
		var player = players[i]
		if player == null or not is_instance_valid(player):
			continue
		if player.has_method("cancel_dash"):
			player.cancel_dash()
		if side == "" and players.size() == 2:
			player.global_position = spawn_pos + Vector2(26.0 if i == 1 else -26.0, 0)
		else:
			player.global_position = spawn_pos + inward * (48.0 * i)
		player.set("_last_safe_position", player.global_position)
		player.set("_net_has_target", false)
		player.set("network_input", {})
		if "velocity" in player:
			player.velocity = Vector2.ZERO
		if player.has_method("apply_knockback"):
			player.apply_knockback(Vector2.ZERO)

func transition_to_room(direction: String) -> void:
	# Клиент не решает, какую комнату загружать: он лишь просит хост.
	var network := get_node_or_null("/root/NetworkManager")
	if network != null and network.has_method("is_client") and network.is_client():
		var now := Time.get_ticks_msec()
		if now - _last_transition_ms < 300:
			return
		_last_transition_ms = now
		if network.has_method("client_request_transition"):
			network.client_request_transition(direction)
		return

	var new_pos = MapGenerator.get_adjacent_room(current_room_pos, direction)
	if new_pos == current_room_pos:
		return
	# За дверью может не быть комнаты — тогда перехода не делаем.
	if not MapGenerator.rooms.has(new_pos):
		push_warning("WARNING: no room at ", new_pos, " (", direction, ")")
		return
	var now_ms := Time.get_ticks_msec()
	if now_ms - _last_transition_ms < 300:
		return
	_last_transition_ms = now_ms
	# Текущую комнату в историю — без дубликатов.
	if room_history.is_empty() or room_history[-1] != current_room_pos:
		room_history.append(current_room_pos)
	_load_room_internal(new_pos, RoomGrid.opposite_side(direction))

## Клиент загружает присланную хостом комнату и применяет состояние объектов.
func network_load_room(room_pos: Vector2i, spawn_side: String, floor_index: int,
		run_time: float, features: Array, doors_open: bool) -> void:
	if room_container == null:
		return
	if floor_index != GameManager.current_floor:
		GameManager.set_floor(floor_index)
	# Время выравниваем до генерации: от него зависит бюджет врагов этажа.
	GameManager.set_run_time(run_time)
	if MapGenerator.floor_index != floor_index:
		MapGenerator.go_to_floor(floor_index)
	if not MapGenerator.rooms.has(room_pos):
		push_warning("WARNING: network room not found: ", room_pos)
		return
	_network_applying_room = true
	_load_room_internal(room_pos, spawn_side)
	_network_applying_room = false
	_last_transition_ms = Time.get_ticks_msec()
	if current_room == null or not is_instance_valid(current_room):
		return
	if current_room.has_method("network_apply_feature_states"):
		current_room.network_apply_feature_states(features)
	if current_room.has_method("network_set_doors"):
		current_room.network_set_doors(doors_open)

## Полный сброс текущего забега (рестарт или выход в главное меню).
func reset_run() -> void:
	_clear_end_choice_screen()
	if current_room and is_instance_valid(current_room):
		if current_room.get_parent() != null:
			current_room.get_parent().remove_child(current_room)
		current_room.queue_free()
	current_room = null
	current_room_pos = Vector2i.ZERO
	current_entry_side = ""
	room_history.clear()

## Возврат в предыдущую комнату (после падения в яму).
## Игрок появляется у двери, через которую он вошёл в комнату с ямой.
func return_to_previous_room() -> bool:
	if room_history.is_empty():
		push_warning("WARNING: no previous room to return to")
		return false

	var previous_pos: Vector2i = room_history.pop_back()
	var spawn_side: String = RoomGrid.opposite_side(current_entry_side)
	_load_room_internal(previous_pos, spawn_side)
	return true

func on_enemy_died() -> void:
	if current_room and current_room.has_method("on_enemy_died"):
		GameManager.kills += 1
		current_room.on_enemy_died()
