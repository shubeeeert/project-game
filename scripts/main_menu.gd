extends Control
class_name MainMenu

# Путь к игровой сцене (меняется в Инспекторе)
@export_file("*.tscn") var game_scene: String = "res://scenes/main.tscn"

@export var title_text: String = "Аппараты обеспечены"
@export var about_text: String = "Аппараты обеспечены\nВерсия 0.1\n\nНеоновое подземелье с процедурными комнатами, стихиями и опасными аппаратами.\nУправление: WASD — движение, ЛКМ — атака, 1/2/3/4 — навыки, TAB — карта."
@export var button_size: Vector2 = Vector2(360, 52)
@export var font_size: int = 16

const MENU_BACKGROUND: Texture2D = preload("res://sprites/menu_background.png")

const COLOR_CYAN: Color = Color(0.24, 0.88, 0.96)
const COLOR_CYAN_DIM: Color = Color(0.10, 0.48, 0.58)
const COLOR_PANEL: Color = Color(0.02, 0.08, 0.13, 0.88)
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

	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.02, 0.05, 0.18)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var stack := Control.new()  # сюда кладём панели одну поверх другой
	stack.custom_minimum_size = Vector2(640, 560)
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

func _build_main_box() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_style_panel(panel)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)

	box.add_child(_make_title(title_text, 30))

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 34)
	box.add_child(spacer)

	box.add_child(_make_button("Одиночная игра", _on_play_pressed))
	box.add_child(_make_button("Игра по сети", func(): _show_panel(_network_menu)))
	box.add_child(_make_button("Настройки", func(): _show_panel(_settings_panel)))
	box.add_child(_make_button("Об игре", func(): _show_panel(_about_panel)))
	box.add_child(_make_button("Выйти", _on_quit_pressed))
	return panel

func _build_settings_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_style_panel(panel)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)

	box.add_child(_make_title("Настройки", 32))

	# Настройки звука (6 каналов, сохраняются в user://audio_settings.cfg)
	var sm := get_node_or_null("/root/SoundManager")
	var channels: Array = sm.VOLUME_CHANNELS if sm != null else [
		{"id": "master", "label": "Общая громкость"},
		{"id": "sfx", "label": "Звуковые эффекты"},
		{"id": "enemies", "label": "Враги"},
		{"id": "player", "label": "Игрок"},
		{"id": "ui", "label": "Интерфейс (UI)"},
		{"id": "ambient", "label": "Окружение (двери)"},
	]
	for ch in channels:
		var ch_id := String(ch["id"])
		var ch_label := String(ch["label"])
		var cur_val: float = sm.get_volume(ch_id) if sm != null else db_to_linear(AudioServer.get_bus_volume_db(0))
		var vol_label := Label.new()
		vol_label.text = "%s: %d%%" % [ch_label, int(round(cur_val * 100.0))]
		vol_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vol_label.add_theme_font_size_override("font_size", 15)
		vol_label.add_theme_color_override("font_color", COLOR_TEXT)
		box.add_child(vol_label)

		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.01
		slider.value = cur_val
		slider.custom_minimum_size = Vector2(360, 20)
		slider.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		slider.value_changed.connect(_on_channel_volume_changed.bind(ch_id, ch_label, vol_label))
		box.add_child(slider)

	# Полный экран
	var fs = CheckBox.new()
	fs.text = "Полный экран"
	fs.add_theme_font_size_override("font_size", font_size)
	fs.add_theme_color_override("font_color", COLOR_TEXT)
	fs.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	fs.button_pressed = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	fs.toggled.connect(_on_fullscreen_toggled)
	box.add_child(fs)

	box.add_child(_make_button("Назад", func(): _show_panel(_main_box)))
	return panel

func _build_about_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_style_panel(panel)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)

	box.add_child(_make_title("Об игре", 32))

	var text := Label.new()
	text.text = about_text
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(520, 180)
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text.add_theme_font_size_override("font_size", font_size - 4)
	text.add_theme_color_override("font_color", COLOR_TEXT)
	box.add_child(text)

	box.add_child(_make_button("Назад", func(): _show_panel(_main_box)))
	return panel

func _build_network_menu() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_style_panel(panel)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)

	box.add_child(_make_title("Игра по сети", 38))
	box.add_child(_make_label(
		"Хост создаёт лобби, второй игрок находит его в локальной сети\n"
		+ "или вводит IP вручную.", font_size - 6))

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
	_style_panel(panel)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)

	box.add_child(_make_title("Создание лобби", 34))
	_create_status = _make_label("", font_size - 5)
	_create_status.custom_minimum_size = Vector2(520, 120)
	_create_status.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_create_status)

	_create_start_button = _make_button("Начать игру", _on_start_game_pressed)
	_create_start_button.disabled = true
	box.add_child(_create_start_button)
	box.add_child(_make_button("Отменить", _on_cancel_network_pressed))
	return panel

func _build_join_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_style_panel(panel)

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
	_style_panel(panel)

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
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = button_size
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", COLOR_TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", COLOR_CYAN)
	b.add_theme_stylebox_override("normal", _button_style(Color(0.03, 0.18, 0.24, 0.94), COLOR_CYAN_DIM))
	b.add_theme_stylebox_override("hover", _button_style(Color(0.05, 0.30, 0.38, 0.98), COLOR_CYAN))
	b.add_theme_stylebox_override("pressed", _button_style(Color(0.02, 0.42, 0.50, 1.0), COLOR_CYAN))
	b.pressed.connect(callback)
	return b

func _button_style(bg: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(2)
	style.border_width_bottom = 4
	style.set_corner_radius_all(0)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.58)
	style.shadow_size = 3
	style.shadow_offset = Vector2(3, 3)
	style.set_content_margin_all(12)
	return style

func _style_panel(panel: PanelContainer) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_PANEL
	style.border_color = Color(0.24, 0.88, 0.98, 0.88)
	style.set_border_width_all(2)
	style.border_width_bottom = 4
	style.set_corner_radius_all(0)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
	style.shadow_size = 5
	style.shadow_offset = Vector2(4, 4)
	style.set_content_margin(SIDE_LEFT, 34)
	style.set_content_margin(SIDE_RIGHT, 34)
	style.set_content_margin(SIDE_TOP, 30)
	style.set_content_margin(SIDE_BOTTOM, 30)
	panel.add_theme_stylebox_override("panel", style)

func _show_panel(panel: Control) -> void:
	for entry in _panels:
		entry.visible = (entry == panel)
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
func _on_play_pressed() -> void:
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
		if not _network.host_start_game():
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
		button.tooltip_text = "Двойной клик — подключиться"
		button.pressed.connect(_connect_to_lobby.bind(ip, port))
		button.gui_input.connect(_on_lobby_button_gui_input.bind(ip, port))
		_lobby_list.add_child(button)

func _on_lobby_button_gui_input(event: InputEvent, ip: String, port: int) -> void:
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT and mouse.double_click:
			_connect_to_lobby(ip, port)

func _on_volume_changed(value: float) -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("set_volume"):
		sm.set_volume("master", value)
	else:
		AudioServer.set_bus_volume_db(0, linear_to_db(value))
		AudioServer.set_bus_mute(0, value <= 0.001)

func _on_channel_volume_changed(value: float, channel_id: String, label_prefix: String, label: Label) -> void:
	if label != null:
		label.text = "%s: %d%%" % [label_prefix, int(round(value * 100.0))]
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("set_volume"):
		sm.set_volume(channel_id, value)
	elif channel_id == "master":
		AudioServer.set_bus_volume_db(0, linear_to_db(value))
		AudioServer.set_bus_mute(0, value <= 0.001)

func _on_fullscreen_toggled(enabled: bool) -> void:
	if enabled:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
