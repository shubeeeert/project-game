extends CanvasLayer

## Меню паузы (Escape). Во время паузы дерево остановлено,
## поэтому узел работает в режиме PROCESS_MODE_ALWAYS.

const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"
const DevTools = preload("res://scripts/developer_tools.gd")

@export var button_size: Vector2 = Vector2(300, 52)
@export var font_size: int = 22

var _main_box: VBoxContainer
var _settings_panel: PanelContainer
var _confirm_panel: PanelContainer

func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	add_to_group("pause_menu")
	_build_ui()

# ============================================
# ПОСТРОЕНИЕ ИНТЕРФЕЙСА
# ============================================
func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var stack := Control.new()
	stack.name = "Stack"
	stack.custom_minimum_size = Vector2(500, 420)
	stack.size = Vector2(500, 420)
	center.add_child(stack)

	_main_box = _build_main_box()
	stack.add_child(_main_box)

	_settings_panel = _build_settings_panel()
	stack.add_child(_settings_panel)

	_confirm_panel = _build_confirm_panel()
	stack.add_child(_confirm_panel)

	_show_panel(_main_box)

func _build_main_box() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "MainBox"
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 16)

	var title := Label.new()
	title.text = "ПАУЗА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 44)
	box.add_child(title)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 20)
	box.add_child(spacer)

	box.add_child(_make_button("Продолжить", _on_resume_pressed))
	box.add_child(_make_button("Настройки", func(): _show_panel(_settings_panel)))
	box.add_child(_make_button("Главное меню", func(): _show_panel(_confirm_panel)))
	return box

func _build_settings_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "SettingsPanel"
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)

	var title := Label.new()
	title.text = "Настройки"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	box.add_child(title)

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
		vol_label.add_theme_font_size_override("font_size", 14)
		box.add_child(vol_label)

		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.01
		slider.value = cur_val
		slider.custom_minimum_size = Vector2(0, 20)
		slider.value_changed.connect(_on_channel_volume_changed.bind(ch_id, ch_label, vol_label))
		box.add_child(slider)

	var fs := CheckBox.new()
	fs.text = "Полный экран"
	fs.add_theme_font_size_override("font_size", font_size)
	fs.button_pressed = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	fs.toggled.connect(_on_fullscreen_toggled)
	box.add_child(fs)

	var dev_tools := CheckBox.new()
	dev_tools.name = "DeveloperToolsCheckBox"
	dev_tools.text = "Инструменты разработчика"
	dev_tools.add_theme_font_size_override("font_size", font_size)
	dev_tools.button_pressed = DevTools.is_enabled()
	dev_tools.toggled.connect(_on_developer_tools_toggled)
	box.add_child(dev_tools)

	var dev_hint := Label.new()
	dev_hint.name = "DeveloperToolsHint"
	dev_hint.text = "Клавиша M открывает меню параметров игры."
	dev_hint.add_theme_font_size_override("font_size", 14)
	dev_hint.add_theme_color_override("font_color", Color(0.62, 0.72, 0.84))
	box.add_child(dev_hint)

	box.add_child(_make_button("Назад", func(): _show_panel(_main_box)))
	return panel

func _build_confirm_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "ConfirmPanel"
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	panel.add_child(box)

	var title := Label.new()
	title.text = "Вы уверены?"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	box.add_child(title)

	var warn := Label.new()
	warn.text = "Игра не сохранится"
	warn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	warn.add_theme_font_size_override("font_size", font_size)
	box.add_child(warn)

	box.add_child(_make_button("Да, выйти", _on_confirm_menu_pressed))
	box.add_child(_make_button("Отмена", func(): _show_panel(_main_box)))
	return panel

func _make_button(text: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = button_size
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", font_size)
	b.pressed.connect(callback)
	return b

func _show_panel(panel: Control) -> void:
	_main_box.visible = (panel == _main_box)
	_settings_panel.visible = (panel == _settings_panel)
	_confirm_panel.visible = (panel == _confirm_panel)

# ============================================
# ОТКРЫТИЕ / ЗАКРЫТИЕ
# ============================================
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		# Экран смерти перекрывает паузу — там свой набор кнопок.
		var player := get_tree().get_first_node_in_group("player")
		if player != null and player.get("is_dead"):
			return
		# Меню разработчика и выбор навыка обрабатывают Esc сами.
		var dev_menu := get_tree().get_first_node_in_group("developer_menu")
		if dev_menu != null and dev_menu.visible:
			return
		var level_up := get_tree().get_first_node_in_group("level_up_menu")
		if level_up != null and level_up.visible:
			return
		if not visible:
			open()
		elif _settings_panel.visible or _confirm_panel.visible:
			_show_panel(_main_box)
		else:
			close()
		get_viewport().set_input_as_handled()

func open() -> void:
	var dev_menu := get_tree().get_first_node_in_group("developer_menu")
	if dev_menu != null and dev_menu.visible and dev_menu.has_method("close"):
		dev_menu.close()
	_show_panel(_main_box)
	visible = true
	get_tree().paused = true

func close() -> void:
	visible = false
	get_tree().paused = false

# ============================================
# ДЕЙСТВИЯ
# ============================================
func _on_resume_pressed() -> void:
	close()

func _on_confirm_menu_pressed() -> void:
	visible = false
	get_tree().paused = false
	var network := get_node_or_null("/root/NetworkManager")
	if network != null and network.has_method("reset_session"):
		network.reset_session()
	RoomManager.reset_run()
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)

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

func _on_developer_tools_toggled(enabled: bool) -> void:
	DevTools.set_enabled(enabled)
	GameManager.show_message("Инструменты разработчика: %s" % ("вкл" if enabled else "выкл"))
