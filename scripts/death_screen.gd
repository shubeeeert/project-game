extends CanvasLayer

## Экран смерти: появляется, когда игрок погибает.

const RunSkin := preload("res://scripts/run_skin.gd")
var _summary: Label
var _again: Button
var _same_seed: Button

const RESTART_SCENE := "res://scenes/main.tscn"
const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"

var _player_connected: bool = false
var _wipe_check_timer: float = 0.0

func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()
	call_deferred("_connect_player")

## В кооперативе смерть одного игрока не завершает забег, но если погибли
## оба — продолжать невозможно. Проверяем это опросом: клиентское зеркало
## здоровья приходит снапшотом и не испускает died.
func _process(delta: float) -> void:
	var network := get_node_or_null("/root/NetworkManager")
	var coop: bool = network != null and network.has_method("is_coop") and network.is_coop()
	if visible:
		# Гонка с возрождением после босса: если кто-то снова жив, экран
		# поражения больше не нужен.
		if coop and _any_player_alive():
			hide()
			get_tree().paused = false
		return
	if not coop:
		return
	_wipe_check_timer -= delta
	if _wipe_check_timer > 0.0:
		return
	_wipe_check_timer = 0.2
	if _any_player_alive():
		return
	var players := get_tree().get_nodes_in_group("player")
	if players.is_empty():
		return
	GameManager.stop_run_timer()
	_show_results()

func _any_player_alive() -> bool:
	for player in get_tree().get_nodes_in_group("player"):
		if not bool(player.get("is_dead")):
			return true
	return false

# ============================================
# ИНТЕРФЕЙС
# ============================================
func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color("0c031cea")
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var box := VBoxContainer.new()
	box.name = "Box"
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 24)
	center.add_child(box)
	RunSkin.badge(box,preload("res://sprites/abyss/frames/skull.png"),144)

	var title := Label.new()
	title.name = "Title"
	title.text = "ВЫ ПОГИБЛИ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color("ff5175"))
	box.add_child(title)

	_summary = Label.new()
	_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary.add_theme_color_override("font_color", Color("e0d4ff"))
	_summary.add_theme_font_size_override("font_size", 18)
	_summary.add_theme_constant_override("line_spacing",10)
	box.add_child(_summary)
	_again = _action(box,"Новый забег",_on_restart_pressed)
	_same_seed = _action(box,"Повторить карту",_retry)
	_action(box,"Главное меню",_on_menu_pressed)

func _action(box: Control, text: String, fn: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.custom_minimum_size = Vector2(510,60)
	button.add_theme_font_size_override("font_size",19)
	RunSkin.decorate(button)
	button.pressed.connect(fn)
	box.add_child(button)
	return button

func _show_results() -> void:
	RunSkin.enter($Center/Box, .08, .84)
	var net = get_node("/root/NetworkManager")
	var coop: bool = net.is_coop()
	_same_seed.visible = not coop
	_again.disabled = coop and net.is_client()
	_again.text = ("Ожидание хоста" if _again.disabled else "Ещё раз вдвоём") if coop else "Новый забег"
	_summary.text = "Этаж %d   ·   %02d:%02d   ·   Монеты %d\nКод карты   %d" % [
		GameManager.current_floor, int(GameManager.run_time)/60, int(GameManager.run_time)%60,
		GameManager.gold, GameManager.run_seed]
	_summary.text += "\n" + GameManager.score_text()
	show()
	get_tree().paused = true
	if not _again.disabled:
		_again.grab_focus()

func _retry() -> void:
	RoomManager.next_seed = GameManager.run_seed
	_on_restart_pressed()

# ============================================
# ПОДКЛЮЧЕНИЕ К ИГРОКУ
# ============================================
func _connect_player() -> void:
	if _player_connected:
		return
	var player := CombatTargets.local_player(get_tree())
	if player == null:
		await get_tree().create_timer(0.2).timeout
		_connect_player()
		return
	var health: HealthComponent = player.get_node_or_null("HealthComponent")
	if health and not health.died.is_connected(_on_player_died):
		health.died.connect(_on_player_died)
	_player_connected = true

func _on_player_died() -> void:
	# В кооперативе смерть не завершает забег: погибший ждёт победы над
	# боссом, после которой возрождается с сохранёнными предметами.
	var network := get_node_or_null("/root/NetworkManager")
	if network != null and network.has_method("is_coop") and network.is_coop():
		return
	GameManager.stop_run_timer()
	_show_results()

# ============================================
# ДЕЙСТВИЯ
# ============================================
func _on_restart_pressed() -> void:
	var network := get_node_or_null("/root/NetworkManager")
	if network and network.is_coop():
		if network.is_host():
			network.host_start_game()
		return
	get_tree().paused = false
	if network != null and network.has_method("reset_session"):
		network.reset_session()
	# Новый забег стартует в main.gd после смены сцены.
	RoomManager.reset_run()
	get_tree().change_scene_to_file(RESTART_SCENE)

func _on_menu_pressed() -> void:
	get_tree().paused = false
	var network := get_node_or_null("/root/NetworkManager")
	if network != null and network.has_method("reset_session"):
		network.reset_session()
	RoomManager.reset_run()
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)
