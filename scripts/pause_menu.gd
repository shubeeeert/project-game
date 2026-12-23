extends CanvasLayer

## Меню паузы (Escape). Во время паузы дерево остановлено,
## поэтому узел работает в режиме PROCESS_MODE_ALWAYS.

const RunSkin := preload("res://scripts/run_skin.gd")
var _run_info: Label
var _ai_info: Label
const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"
const DevTools = preload("res://scripts/developer_tools.gd")

@export var button_size: Vector2 = Vector2(424, 58)
@export var font_size: int = 19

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
	dim.color = Color("09051cdd")
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_main_box = _build_main_box()
	center.add_child(_main_box)
	_settings_panel = _build_settings_panel()
	center.add_child(_settings_panel)
	_confirm_panel = _build_confirm_panel()
	center.add_child(_confirm_panel)
	for panel in [_settings_panel, _confirm_panel]:
		RunSkin.panel_style(panel)
		panel.custom_minimum_size.x = 630
	_show_panel(_main_box)

func _build_main_box() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "MainBox"
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 16)

	var badge := TextureRect.new()
	badge.texture = preload("res://sprites/abyss/frames/portrait.png")
	badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge.custom_minimum_size.y = 112
	box.add_child(badge)
	var title := Label.new()
	title.text = "ПАУЗА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 44)
	title.add_theme_color_override("font_color", RunSkin.COLOR_CYAN)
	box.add_child(title)
	_run_info = Label.new()
	_run_info.add_theme_font_size_override("font_size", 16)
	_run_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_run_info.add_theme_color_override("font_color",Color("d4c3f4"))
	box.add_child(_run_info)
	_ai_info = Label.new()
	_ai_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ai_info.add_theme_font_size_override("font_size", 14)
	_ai_info.add_theme_color_override("font_color", Color("9ef5dc"))
	box.add_child(_ai_info)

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
	box.add_theme_constant_override("separation", 9)
	panel.add_child(box)

	var title := Label.new()
	title.text = "Настройки"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	box.add_child(title)

	preload("res://scripts/mixer_panel.gd").populate(box, get_node_or_null("/root/SoundManager"))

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
	dev_tools.visible = OS.is_debug_build()
	dev_hint.visible = OS.is_debug_build()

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
	return RunSkin.button(text,callback,button_size,font_size)

func _show_panel(panel: Control) -> void:
	_main_box.visible = (panel == _main_box)
	_settings_panel.visible = (panel == _settings_panel)
	_confirm_panel.visible = (panel == _confirm_panel)
	RunSkin.enter(panel)
	var buttons := panel.find_children("*","Button",true,false)
	if not buttons.is_empty() and visible:
		buttons[0].grab_focus.call_deferred()

# ============================================
# ОТКРЫТИЕ / ЗАКРЫТИЕ
# ============================================
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		# Экран смерти перекрывает паузу — там свой набор кнопок.
		var player := CombatTargets.local_player(get_tree())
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
			if get_tree().paused:
				return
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
	_request_pause(true)

func close() -> void:
	_request_pause(false)

func _request_pause(enabled: bool) -> void:
	var net = get_node_or_null("/root/NetworkManager")
	if net and net.is_coop():
		net.request_pause(enabled)
	else:
		display_pause(enabled)

func display_pause(enabled: bool) -> void:
	if enabled:
		_show_panel(_main_box)
		var game = get_node("/root/GameManager")
		var local := CombatTargets.local_player(get_tree())
		if local and local.get("network_id") == 2:
			_main_box.get_child(0).texture = RunSkin.hero_icon(true)
		_run_info.text = "Этаж %d   ·   Код карты %d" % [game.current_floor,game.run_seed]
		_run_info.text += "\n\n" + game.score_text()
		var stats: Dictionary = get_node("/root/MapGenerator").get_generation_summary()
		if stats.ai_structure and stats.ai_shape and stats.ai_interiors > 0 and stats.enemy_scores > 0:
			_ai_info.text = "ИИ   ·   Комнат на этаже %d   ·   Оценено клеток %d" % [stats.room_count,stats.enemy_scores]
		else:
			_ai_info.text = "Резервная генерация"
	visible = enabled
	get_tree().paused = enabled
	if enabled:
		_main_box.find_children("*","Button",true,false)[0].grab_focus()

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

func _on_developer_tools_toggled(enabled: bool) -> void:
	DevTools.set_enabled(enabled)
	GameManager.show_message("Инструменты разработчика: %s" % ("вкл" if enabled else "выкл"))
