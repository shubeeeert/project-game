extends Control
class_name MainMenu
const RunSkin := preload("res://scripts/run_skin.gd")

# Путь к игровой сцене (меняется в Инспекторе)
@export_file("*.tscn") var game_scene: String = "res://scenes/main.tscn"

@export var title_text: String = "Аппараты обеспечены"
@export_multiline var about_text := "Пробейся к ядру заражённого компьютера. Собирай ключи и открывай сундуки. Три этажа отделяют тебя от выбора — уйти или спуститься ещё глубже.\n\nWASD    Движение\nЛКМ     Один клик — один взмах\nПробел  Уклонение\n1–4     Способности\nTab     Карта этажа\nEsc     Пауза"
@export var button_size: Vector2 = Vector2(426, 58)
@export var font_size: int = 19

const MENU_BACKGROUND: Texture2D = preload("res://sprites/abyss/cover.png")

const COLOR_CYAN: Color = Color("59ffe0")
const COLOR_CYAN_DIM: Color = Color("685893")
const COLOR_PANEL: Color = Color("120c26f4")
const COLOR_TEXT: Color = Color(0.88, 0.97, 1.0)

var _main_box: PanelContainer
var _settings_panel: PanelContainer
var _about_panel: PanelContainer

# Сетевые экраны: создание лобби, поиск лобби и ожидание подключения.
var _network_menu: PanelContainer
var _create_panel: PanelContainer
var _join_panel: PanelContainer
var _join_wait_panel: PanelContainer
var _create_status: Label
var _create_start_button: Button
var _lobby_list: VBoxContainer
var _join_status: Label
var _wait_status: Label
var _network_status: Label
var _manual_ip_edit: LineEdit
var _manual_port_edit: LineEdit
var _panels: Array[Control] = []
var _network: Node = null

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_network = get_node_or_null("/root/NetworkManager")
	_build_ui()
	SoundManager.music("menu")
	if "--audit-game" in OS.get_cmdline_user_args():
		var audit := preload("res://scripts/build_audit.gd").new()
		get_tree().root.add_child.call_deferred(audit)
		return
	_connect_network()
	_show_panel(_main_box)

# ============================================
# ПОСТРОЕНИЕ ИНТЕРФЕЙСА
# ============================================
func _build_ui() -> void:
	var background := TextureRect.new()
	background.texture = MENU_BACKGROUND
	background.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	background.add_child(preload("res://scripts/menu_sky.gd").new())

	var shade := ColorRect.new()
	shade.color = Color(0.04, 0.01, 0.10, 0.05)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.anchor_right = 0.48
	add_child(center)

	var stack := Control.new()  # сюда кладём панели одну поверх другой
	stack.custom_minimum_size = Vector2(692, 708)
	center.add_child(stack)

	_main_box = _build_main_box()
	stack.add_child(_main_box)
	_panels.append(_main_box)

	_settings_panel = _build_settings_panel()
	stack.add_child(_settings_panel)
	_panels.append(_settings_panel)

	_about_panel = _build_about_panel()
	stack.add_child(_about_panel)
	_panels.append(_about_panel)

	_network_menu = _build_network_menu()
	stack.add_child(_network_menu)
	_panels.append(_network_menu)

	_create_panel = _build_create_panel()
	stack.add_child(_create_panel)
	_panels.append(_create_panel)

	_join_panel = _build_join_panel()
	stack.add_child(_join_panel)
	_panels.append(_join_panel)

	_join_wait_panel = _build_join_wait_panel()
	stack.add_child(_join_wait_panel)
	_panels.append(_join_wait_panel)

var _seed_input: LineEdit
var _host_seed: LineEdit

func _build_main_box() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 13)
	panel.add_child(box)

	var title := VBoxContainer.new()
	title.add_theme_constant_override("separation", -5)
	box.add_child(title)
	var words := title_text.to_upper().split(" ", false, 1)
	for i in words.size():
		var line := _make_title(words[i], 81 if i == 0 else 65)
		line.add_theme_color_override("font_color", Color("fff5ed") if i == 0 else COLOR_CYAN)
		line.add_theme_color_override("font_shadow_color", Color("943778") if i == 0 else Color("185372"))
		line.add_theme_constant_override("shadow_offset_x", 0)
		line.add_theme_constant_override("shadow_offset_y", 8)
		line.add_theme_constant_override("shadow_outline_size", 0)
		title.add_child(line)
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.custom_minimum_size.y = 54
	bar.add_theme_constant_override("separation", 14)
	box.add_child(bar)
	for i in 5:
		var chip := ColorRect.new()
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		chip.custom_minimum_size = [Vector2(150,3), Vector2(6,6), Vector2(12,12), Vector2(6,6), Vector2(150,3)][i]
		chip.color = [COLOR_CYAN_DIM,COLOR_CYAN,Color("ff548f"),COLOR_CYAN,COLOR_CYAN_DIM][i]
		bar.add_child(chip)

	var start := _make_button("Новый забег", _on_play_pressed)
	start.add_theme_stylebox_override("normal", RunSkin.frame(COLOR_CYAN, Color("258781")))
	start.add_theme_stylebox_override("hover", RunSkin.frame(Color("b6fff1"), Color("4ccab7")))
	start.add_theme_color_override("font_focus_color", Color("150d2a"))
	start.add_theme_color_override("font_color", Color("150d2a"))
	start.add_theme_color_override("font_hover_color", Color("150d2a"))
	box.add_child(start)
	box.add_child(_make_button("Игра по сети", func(): _show_panel(_network_menu)))
	box.add_child(_make_button("Настройки", func(): _show_panel(_settings_panel)))
	box.add_child(_make_button("Как играть", func(): _show_panel(_about_panel)))
	box.add_child(_make_button("Выход", _on_quit_pressed))

	_seed_input = LineEdit.new()
	_seed_input.placeholder_text = "Код карты  /  случайный"
	_seed_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_seed_input.max_length = 19
	_seed_input.custom_minimum_size = Vector2(426, 46)
	_seed_input.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_seed_input.add_theme_font_size_override("font_size", 16)
	_seed_input.add_theme_color_override("font_placeholder_color", Color("b0a7d8"))
	_seed_input.add_theme_stylebox_override("normal", RunSkin.frame(Color("120c26aa"),Color("534070")))
	_seed_input.text_submitted.connect(func(_value): _on_play_pressed())
	box.add_child(_seed_input)
	return panel

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if _create_panel.visible or _join_wait_panel.visible or _join_panel.visible:
			_on_cancel_network_pressed()
		elif _network_menu.visible:
			_on_network_back_pressed()
		elif _about_panel.visible or _settings_panel.visible:
			_show_panel(_main_box)
		elif _main_box.visible and _seed_input.has_focus():
			_seed_input.release_focus()

func _build_settings_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	RunSkin.panel_style(panel)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 9)
	panel.add_child(box)

	box.add_child(_make_title("Настройки", 32))

	preload("res://scripts/mixer_panel.gd").populate(box, get_node_or_null("/root/SoundManager"))

	box.add_child(_make_button("Назад", func(): _show_panel(_main_box)))
	return panel

func _build_about_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	RunSkin.panel_style(panel)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)

	box.add_child(_make_title("Как играть", 32))

	var sections := about_text.split("\n\n",false,1)
	var story := _make_label(sections[0],17)
	story.add_theme_constant_override("line_spacing",10)
	box.add_child(story)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation",24)
	grid.add_theme_constant_override("v_separation",9)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(grid)
	if sections.size() > 1:
		for entry in sections[1].split("\n",false):
			var pair := entry.split("  ",false,1)
			if pair.size() != 2:
				continue
			var key := Label.new()
			key.text = pair[0]
			key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			key.add_theme_font_size_override("font_size",16)
			key.add_theme_color_override("font_color",COLOR_CYAN)
			key.add_theme_stylebox_override("normal",RunSkin.frame(Color("322052"),COLOR_CYAN_DIM))
			grid.add_child(key)
			var action := Label.new()
			action.text = pair[1].strip_edges()
			action.add_theme_font_size_override("font_size",17)
			action.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			grid.add_child(action)

	box.add_child(_make_button("Назад", func(): _show_panel(_main_box)))
	return panel

func _build_network_menu() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	RunSkin.panel_style(panel)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)

	var team := HBoxContainer.new()
	team.alignment = BoxContainer.ALIGNMENT_CENTER
	team.add_theme_constant_override("separation",10)
	box.add_child(team)
	RunSkin.badge(team,RunSkin.hero_icon(false),112)
	var link := Label.new()
	link.text = "+"
	link.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	link.add_theme_font_size_override("font_size",28)
	link.add_theme_color_override("font_color",COLOR_CYAN)
	team.add_child(link)
	RunSkin.badge(team,RunSkin.hero_icon(true),112)
	box.add_child(_make_title("Игра по сети", 38))
	box.add_child(_make_label(
		"Хост создаёт лобби, второй игрок находит его в локальной сети\n"
		+ "или вводит IP вручную.", font_size - 4))

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 12)
	box.add_child(spacer)

	box.add_child(_make_button("Создать", _on_create_lobby_pressed))
	box.add_child(_make_button("Присоединиться", _on_join_pressed))
	box.add_child(_make_button("Назад", _on_network_back_pressed))

	_network_status = _make_label("", font_size - 7)
	_network_status.add_theme_color_override("font_color", Color(1.0, 0.65, 0.5))
	box.add_child(_network_status)
	return panel

func _build_create_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	RunSkin.panel_style(panel)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)

	box.add_child(_make_title("Создание лобби", 34))
	_create_status = _make_label("", font_size - 5)
	_create_status.custom_minimum_size = Vector2(520, 120)
	_create_status.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_create_status)

	_host_seed = LineEdit.new()
	_host_seed.max_length = 19
	_host_seed.placeholder_text = "Код карты  /  случайный"
	_host_seed.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_host_seed.add_theme_font_size_override("font_size", 17)
	_host_seed.custom_minimum_size = Vector2(480, 52)
	_host_seed.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_host_seed)

	_create_start_button = _make_button("Начать игру", _on_start_game_pressed)
	_create_start_button.disabled = true
	box.add_child(_create_start_button)
	box.add_child(_make_button("Отменить", _on_cancel_network_pressed))
	return panel

func _build_join_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	RunSkin.panel_style(panel)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	box.add_child(_make_title("Присоединиться", 34))
	box.add_child(_make_label("Доступные лобби в локальной сети:", font_size - 6))

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(540, 150)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)

	_lobby_list = VBoxContainer.new()
	_lobby_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lobby_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_lobby_list)

	box.add_child(_make_label("Или подключиться по IP:", font_size - 6))
	var manual_row := HBoxContainer.new()
	manual_row.alignment = BoxContainer.ALIGNMENT_CENTER
	manual_row.add_theme_constant_override("separation", 8)
	box.add_child(manual_row)

	_manual_ip_edit = LineEdit.new()
	_manual_ip_edit.placeholder_text = "192.168.1.10"
	_manual_ip_edit.text = "127.0.0.1"
	_manual_ip_edit.custom_minimum_size = Vector2(200, 42)
	_manual_ip_edit.add_theme_font_size_override("font_size", font_size - 4)
	_manual_ip_edit.text_submitted.connect(func(_text: String): _on_manual_connect_pressed())
	manual_row.add_child(_manual_ip_edit)

	_manual_port_edit = LineEdit.new()
	_manual_port_edit.placeholder_text = "24565"
	_manual_port_edit.text = "24565"
	_manual_port_edit.custom_minimum_size = Vector2(90, 42)
	_manual_port_edit.add_theme_font_size_override("font_size", font_size - 4)
	_manual_port_edit.text_submitted.connect(func(_text: String): _on_manual_connect_pressed())
	manual_row.add_child(_manual_port_edit)

	var connect_button := _make_button("Подключиться", _on_manual_connect_pressed)
	connect_button.custom_minimum_size = Vector2(170, 42)
	manual_row.add_child(connect_button)

	_join_status = _make_label("", font_size - 6)
	_join_status.add_theme_color_override("font_color", Color(1.0, 0.65, 0.5))
	box.add_child(_join_status)

	box.add_child(_make_button("Назад", _on_cancel_network_pressed))
	return panel

func _build_join_wait_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	RunSkin.panel_style(panel)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 18)
	panel.add_child(box)

	box.add_child(_make_title("Подключение", 34))
	_wait_status = _make_label("Подключение к лобби...", font_size - 4)
	_wait_status.custom_minimum_size = Vector2(520, 130)
	_wait_status.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_wait_status)
	box.add_child(_make_button("Отменить", _on_cancel_network_pressed))
	return panel

func _make_title(text: String, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", COLOR_TEXT)
	label.add_theme_color_override("font_shadow_color", Color(0.10, 0.85, 1.0, 0.85))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 0)
	label.add_theme_constant_override("shadow_outline_size", 10)
	return label

func _make_label(text: String, size: int = 0) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(520, 0)
	label.add_theme_font_size_override("font_size", size if size > 0 else font_size)
	label.add_theme_color_override("font_color", COLOR_TEXT)
	return label

func _make_button(text: String, callback: Callable) -> Button:
	return RunSkin.button(text,callback,button_size,font_size)

func _show_panel(panel: Control) -> void:
	for entry in _panels:
		entry.visible = (entry == panel)
	RunSkin.enter(panel)
	var first := panel.find_children("*", "Button", true, false)
	if panel == _main_box:
		for i in first.size():
			RunSkin.enter(first[i],.045 * i, .88)
	if not first.is_empty() and not first[0].disabled:
		first[0].grab_focus.call_deferred()
	# Поиск лобби работает только на экране присоединения.
	if panel == _join_panel:
		if _network != null and _network.has_method("start_lan_discovery"):
			_network.start_lan_discovery()
	else:
		if _network != null and _network.has_method("stop_lan_discovery"):
			_network.stop_lan_discovery()

# ============================================
# ДЕЙСТВИЯ
# ============================================
func _valid_code(field: LineEdit) -> bool:
	var code := field.text.strip_edges()
	if code.is_empty() or (code.is_valid_int() and int(code) != 0 and str(int(code)) == code):
		return true
	field.grab_focus()
	field.placeholder_text = "Нужно целое число, кроме 0"
	field.text = ""
	SoundManager.play("ui_error")
	return false

func _on_play_pressed() -> void:
	if not _valid_code(_seed_input):
		return
	RoomManager.next_seed = int(_seed_input.text.strip_edges())
	# Сама генерация произойдёт в main.gd при старте забега.
	# RoomManager и MapGenerator — автозагрузки, поэтому состояние
	# переживает смену сцены и его нужно сбросить вручную.
	if _network != null and _network.has_method("reset_session"):
		_network.reset_session()
	RoomManager.reset_run()
	get_tree().change_scene_to_file(game_scene)

func _on_quit_pressed() -> void:
	get_tree().quit()

# ============================================
# СЕТЕВОЕ МЕНЮ
# ============================================
func _connect_network() -> void:
	if _network == null:
		return
	if _network.has_signal("lobbies_changed"):
		_network.connect("lobbies_changed", _on_lobbies_changed)
	if _network.has_signal("lobby_state_changed"):
		_network.connect("lobby_state_changed", _refresh_create_state)
	if _network.has_signal("lobby_joined"):
		_network.connect("lobby_joined", _on_lobby_joined)
	if _network.has_signal("connection_failed"):
		_network.connect("connection_failed", _on_connection_failed)
	if _network.has_signal("session_ended"):
		_network.connect("session_ended", _on_session_ended)

func _on_create_lobby_pressed() -> void:
	if _network == null or not _network.has_method("host_lobby"):
		return
	if _network_status != null:
		_network_status.text = ""
	if _network.host_lobby():
		_host_seed.text = _seed_input.text
		_show_panel(_create_panel)
		_refresh_create_state()
	else:
		_show_panel(_network_menu)

func _on_join_pressed() -> void:
	if _network == null:
		return
	if _join_status != null:
		_join_status.text = ""
	_show_panel(_join_panel)

func _on_network_back_pressed() -> void:
	if _network != null and _network.has_method("leave_lobby"):
		_network.leave_lobby()
	_show_panel(_main_box)

func _on_cancel_network_pressed() -> void:
	if _network != null and _network.has_method("leave_lobby"):
		_network.leave_lobby()
	_show_panel(_network_menu)

func _on_start_game_pressed() -> void:
	if _network != null and _network.has_method("host_start_game"):
		if not _valid_code(_host_seed):
			return
		if not _network.host_start_game(int(_host_seed.text.strip_edges())):
			_refresh_create_state()

func _refresh_create_state() -> void:
	if _create_status == null or _network == null:
		return
	var ip := "127.0.0.1"
	if _network.has_method("local_ip"):
		ip = _network.local_ip()
	var has_client := false
	if _network.has_method("has_lobby_client"):
		has_client = _network.has_lobby_client()
	var joined_name := ""
	if _network.has_method("client_name"):
		joined_name = _network.client_name()
	_create_start_button.disabled = not has_client
	if has_client:
		_create_status.text = "Ваш IP: %s:%d\nИгрок подключился: %s\nМожно начинать игру." % [
			ip, 24565, joined_name if joined_name != "" else "Игрок 2"]
	else:
		_create_status.text = (
			"Ваш IP: %s:%d\nОжидание второго игрока...\n\n"
			+ "Скажите напарнику этот IP или найдите лобби в локальной сети."
		) % [ip, 24565]

func _on_lobby_joined() -> void:
	if _wait_status != null:
		_wait_status.text = "Подключено к лобби.\nОжидание, пока хост начнёт игру..."

func _on_connection_failed(reason: String) -> void:
	if _network_status != null:
		_network_status.text = reason
	if _join_status != null:
		_join_status.text = reason
	if _join_wait_panel != null and _join_wait_panel.visible:
		_show_panel(_join_panel)
	elif _create_panel != null and _create_panel.visible:
		_show_panel(_network_menu)

func _on_session_ended(reason: String) -> void:
	if _network_status != null:
		_network_status.text = reason

func _connect_to_lobby(ip: String, port: int = 24565) -> void:
	if _network == null or not _network.has_method("join_lobby"):
		return
	# Двойной клик приходит после первого нажатия: не начинаем подключение
	# повторно, пока идёт ожидание ответа хоста.
	if _join_wait_panel != null and _join_wait_panel.visible:
		return
	if ip.strip_edges() == "":
		if _join_status != null:
			_join_status.text = "Введите IP хоста."
		return
	if _wait_status != null:
		_wait_status.text = "Подключение к %s:%d..." % [ip, port]
	_show_panel(_join_wait_panel)
	if not _network.join_lobby(ip, port):
		if _join_status != null:
			_join_status.text = "Не удалось подключиться к %s:%d." % [ip, port]
		_show_panel(_join_panel)

func _on_manual_connect_pressed() -> void:
	var host := ""
	if _manual_ip_edit != null:
		host = _manual_ip_edit.text.strip_edges()
	var port := 24565
	if _manual_port_edit != null and _manual_port_edit.text.strip_edges().is_valid_int():
		port = int(_manual_port_edit.text.strip_edges())
	if host.contains(":"):
		var parts := host.split(":", false, 1)
		host = parts[0].strip_edges()
		if parts.size() > 1 and parts[1].strip_edges().is_valid_int():
			port = int(parts[1].strip_edges())
	if port <= 0 or port > 65535:
		port = 24565
	_connect_to_lobby(host, port)

func _on_lobbies_changed(entries: Array) -> void:
	if _lobby_list == null:
		return
	for child in _lobby_list.get_children():
		_lobby_list.remove_child(child)
		child.queue_free()
	if entries.is_empty():
		var empty := _make_label("Лобби не найдено. Поиск обновляется автоматически...", font_size - 8)
		empty.custom_minimum_size = Vector2(500, 52)
		_lobby_list.add_child(empty)
		return
	for raw in entries:
		if not (raw is Dictionary):
			continue
		var entry: Dictionary = raw
		var ip := String(entry.get("ip", ""))
		if ip == "":
			continue
		var port := int(entry.get("port", 24565))
		var title := String(entry.get("name", "Лобби"))
		var players := int(entry.get("players", 1))
		var max_players := int(entry.get("max_players", 2))
		var button := _make_button("%s   •   %d/%d   •   %s" % [
			title, players, max_players, ip], func(): pass)
		button.custom_minimum_size = Vector2(520, 46)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", font_size - 6)
		RunSkin.decorate(button)
		button.tooltip_text = "Подключиться"
		button.pressed.connect(_connect_to_lobby.bind(ip, port))
		_lobby_list.add_child(button)
