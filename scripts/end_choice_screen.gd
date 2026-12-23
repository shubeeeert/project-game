extends CanvasLayer
const RunSkin := preload("res://scripts/run_skin.gd")

## Экран после победы над боссом третьего этажа.
##
## Предлагает продолжить бесконечный забег с 4 этажа (сохраняя предметы,
## уровень, монеты, ключи и сложность) или завершить игру.
## Завершение показывает итоги забега и кнопки нового забега/меню.

signal continue_chosen
signal new_run_chosen
signal menu_chosen

const MAIN_SCENE := "res://scenes/main.tscn"
const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"

var continue_button: Button = null
var end_button: Button = null
var new_run_button: Button = null
var menu_button: Button = null

var _choice_box: VBoxContainer = null
var _end_box: VBoxContainer = null
var _stats_label: Label = null
var _subtitle_label: Label = null

func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	show_choice()

# ============================================
# ИНТЕРФЕЙС
# ============================================
func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color("08041bdd")
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.name = "Panel"
	RunSkin.panel_style(panel)
	center.add_child(panel)

	var root_box := VBoxContainer.new()
	root_box.name = "RootBox"
	root_box.add_theme_constant_override("separation", 18)
	panel.add_child(root_box)

	_choice_box = VBoxContainer.new()
	_choice_box.name = "ChoiceBox"
	_choice_box.add_theme_constant_override("separation", 16)
	root_box.add_child(_choice_box)
	RunSkin.badge(_choice_box,preload("res://sprites/abyss/frames/quantum_heart.png"),138)

	var title := _make_title("ЭТАЖ 3 ПРОЙДЕН", Color(1.0, 0.82, 0.35))
	_choice_box.add_child(title)

	var subtitle := _make_subtitle(
		"Продолжить бесконечный забег с 4 этажа (60 комнат), сохранив предметы,\n" +
		"уровень, монеты и сложность? Или завершить забег и посмотреть итоги?"
	)
	_subtitle_label = subtitle
	_choice_box.add_child(subtitle)

	continue_button = _make_button("ПРОДОЛЖИТЬ")
	continue_button.name = "ContinueButton"
	continue_button.pressed.connect(_on_continue_pressed)
	_choice_box.add_child(continue_button)

	end_button = _make_button("ЗАВЕРШИТЬ ИГРУ")
	end_button.name = "EndButton"
	end_button.pressed.connect(_on_end_pressed)
	_choice_box.add_child(end_button)

	_end_box = VBoxContainer.new()
	_end_box.name = "EndBox"
	_end_box.add_theme_constant_override("separation", 16)
	_end_box.visible = false
	root_box.add_child(_end_box)
	RunSkin.badge(_end_box,preload("res://sprites/abyss/frames/vampiric_crown.png"),126)

	_end_box.add_child(_make_title("ЗАБЕГ ЗАВЕРШЁН", Color(0.55, 0.95, 0.65)))
	_stats_label = _make_subtitle("")
	_end_box.add_child(_stats_label)

	new_run_button = _make_button("НОВЫЙ ЗАБЕГ")
	new_run_button.name = "NewRunButton"
	new_run_button.pressed.connect(_on_new_run_pressed)
	_end_box.add_child(new_run_button)

	menu_button = _make_button("ГЛАВНОЕ МЕНЮ")
	menu_button.name = "MenuButton"
	menu_button.pressed.connect(_on_menu_pressed)
	_end_box.add_child(menu_button)

func _make_title(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 52)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 3)
	return label

func _make_subtitle(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(840, 0)
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color(0.82, 0.85, 0.95, 0.95))
	return label

func _make_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(420, 54)
	button.add_theme_font_size_override("font_size", 24)
	RunSkin.decorate(button)
	return button

# ============================================
# СТРАНИЦЫ
# ============================================
func show_choice() -> void:
	if _choice_box != null:
		_choice_box.visible = true
		RunSkin.enter(_choice_box)
		continue_button.grab_focus()
	if _end_box != null:
		_end_box.visible = false
	if continue_button != null:
		continue_button.disabled = false
	if end_button != null:
		end_button.disabled = false

## Кооператив: решение принимает хост. Клиент видит экран, но кнопки
## недоступны, чтобы выборы участников не разошлись.
func set_waiting_for_host() -> void:
	if _subtitle_label != null:
		_subtitle_label.text = "Выбор делает хост.\nИгра продолжится автоматически."
	if continue_button != null:
		continue_button.disabled = true
	if end_button != null:
		end_button.disabled = true

func show_end_page() -> void:
	if _choice_box != null:
		_choice_box.visible = false
	if _end_box != null:
		_end_box.visible = true
		RunSkin.enter(_end_box)
	if _stats_label != null:
		_stats_label.text = _run_stats_text() + "\n" + GameManager.score_text().replace("   ·   ","\n")
		_stats_label.add_theme_constant_override("line_spacing",7)
		new_run_button.grab_focus()

func _run_stats_text() -> String:
	var level := 1
	var player := CombatTargets.local_player(get_tree())
	if player != null:
		var xp := player.get_node_or_null("XPComponent")
		if xp != null:
			level = int(xp.get("current_level"))
	var difficulty_percent := int(round(GameManager.difficulty * 10.0))
	return "Уровень: %d\nВремя: %s\nМонеты: %d\nКлючи: %d\nСложность: +%d%%" % [
		level,
		GameManager.format_time(GameManager.run_time),
		GameManager.gold,
		GameManager.keys,
		difficulty_percent,
	]

# ============================================
# ДЕЙСТВИЯ
# ============================================
func _on_continue_pressed() -> void:
	continue_button.disabled = true
	end_button.disabled = true
	continue_chosen.emit()

func _on_end_pressed() -> void:
	GameManager.stop_run_timer()
	show_end_page()

func _on_new_run_pressed() -> void:
	new_run_button.disabled = true
	menu_button.disabled = true
	new_run_chosen.emit()

func _on_menu_pressed() -> void:
	new_run_button.disabled = true
	menu_button.disabled = true
	menu_chosen.emit()
