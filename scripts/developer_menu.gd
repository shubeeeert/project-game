extends CanvasLayer
class_name DeveloperMenu

## Отладочное меню (M). Открывается только при включённых инструментах
## разработчика в настройках паузы. Игра при этом ставится на паузу, а все
## изменения применяются к живым узлам сразу — удобно проверять предметы,
## врагов и формулы без перезапуска забега.

signal opened
signal closed

const DevTools = preload("res://scripts/developer_tools.gd")

const COLOR_TITLE: Color = Color(1.0, 0.88, 0.42)
const COLOR_HEADING: Color = Color(0.38, 0.92, 1.0)
const COLOR_BODY: Color = Color(0.82, 0.88, 0.95)
const COLOR_MUTED: Color = Color(0.60, 0.68, 0.80)
const COLOR_HINT: Color = Color(0.72, 0.90, 1.0)
const COLOR_WARNING: Color = Color(1.0, 0.45, 0.42)
const COLOR_SUCCESS: Color = Color(0.45, 1.0, 0.60)

var _content: VBoxContainer = null
var _status_label: Label = null
var _section_buttons: Dictionary = {}
var _current_section: String = "character"
var _floor_spin: SpinBox = null

var _player: Node2D = null
var _health: HealthComponent = null
var _stats: PlayerStats = null
var _xp: XPComponent = null
var _skills: SkillManager = null

func _ready() -> void:
	layer = 70
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	add_to_group("developer_menu")
	_build_ui()

func _unhandled_input(event: InputEvent) -> void:
	if visible:
		var is_m := false
		if event is InputEventKey and event.pressed and not event.echo:
			var key := event as InputEventKey
			is_m = key.keycode == KEY_M or key.physical_keycode == KEY_M
		if is_m or event.is_action_pressed("ui_cancel"):
			close()
			get_viewport().set_input_as_handled()
		return
	if not DevTools.is_enabled():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key := event as InputEventKey
		if key.keycode == KEY_M or key.physical_keycode == KEY_M:
			if _can_open():
				open()
			get_viewport().set_input_as_handled()

## Меню не открывается поверх выбора навыка и экрана смерти.
func _can_open() -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	var level_up := tree.get_first_node_in_group("level_up_menu")
	if level_up != null and level_up.visible:
		return false
	var player := tree.get_first_node_in_group("player")
	if player == null:
		return false
	return not bool(player.get("is_dead"))

func open() -> void:
	if visible:
		return
	var pause_menu := get_tree().get_first_node_in_group("pause_menu")
	if pause_menu != null and pause_menu.visible and pause_menu.has_method("close"):
		pause_menu.close()
	_cache_player()
	visible = true
	get_tree().paused = true
	_show_section(_current_section)
	opened.emit()

func close() -> void:
	if not visible:
		return
	visible = false
	# Если под меню осталась открытая пауза, не снимаем её паузу.
	var pause_menu := get_tree().get_first_node_in_group("pause_menu")
	if pause_menu == null or not pause_menu.visible:
		get_tree().paused = false
	closed.emit()

# ============================================
# КАРКАС
# ============================================
func _build_ui() -> void:
	var viewport := get_viewport()
	var viewport_size: Vector2 = viewport.get_visible_rect().size if viewport != null else Vector2(1920, 1080)
	var panel_size := Vector2(
		clampf(viewport_size.x * 0.74, 980.0, 1360.0),
		clampf(viewport_size.y - 80.0, 640.0, 840.0)
	)

	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.01, 0.02, 0.05, 0.84)
	add_child(dim)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.custom_minimum_size = panel_size
	panel.size = panel_size
	_style_panel(panel, Color(0.02, 0.06, 0.10, 0.98), Color(0.16, 0.78, 0.86, 0.7), 2, 16)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	margin.add_child(layout)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	layout.add_child(header)

	var title := _make_label("ИНСТРУМЕНТЫ РАЗРАБОТЧИКА", 30, COLOR_TITLE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var hint := _make_label("M / Esc — закрыть", 15, COLOR_MUTED)
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(hint)

	var close_button := _make_button("✕", close)
	close_button.custom_minimum_size = Vector2(42, 38)
	close_button.tooltip_text = "Закрыть меню (M или Esc)"
	header.add_child(close_button)

	var subtitle := _make_label("Изменения применяются сразу. Игра остаётся на паузе, пока меню открыто.", 14, COLOR_MUTED)
	layout.add_child(subtitle)
	layout.add_child(HSeparator.new())

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	layout.add_child(body)

	var sidebar := PanelContainer.new()
	sidebar.name = "Sidebar"
	sidebar.custom_minimum_size = Vector2(210, 0)
	_style_panel(sidebar, Color(0.03, 0.09, 0.14, 0.9), Color(0.10, 0.42, 0.55, 0.55), 1, 10)
	body.add_child(sidebar)

	var sidebar_margin := MarginContainer.new()
	sidebar_margin.add_theme_constant_override("margin_left", 10)
	sidebar_margin.add_theme_constant_override("margin_right", 10)
	sidebar_margin.add_theme_constant_override("margin_top", 10)
	sidebar_margin.add_theme_constant_override("margin_bottom", 10)
	sidebar.add_child(sidebar_margin)

	var sidebar_box := VBoxContainer.new()
	sidebar_box.add_theme_constant_override("separation", 6)
	sidebar_margin.add_child(sidebar_box)

	var group := ButtonGroup.new()
	for section in DevTools.SECTIONS:
		var section_id := String(section["id"])
		var button := Button.new()
		button.name = "Section_%s" % section_id
		button.text = String(section["name"])
		button.tooltip_text = String(section.get("hint", ""))
		button.toggle_mode = true
		button.button_group = group
		button.custom_minimum_size = Vector2(0, 44)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 18)
		button.pressed.connect(_show_section.bind(section_id))
		sidebar_box.add_child(button)
		_section_buttons[section_id] = button

	var sidebar_spacer := Control.new()
	sidebar_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sidebar_box.add_child(sidebar_spacer)

	var sidebar_note := _make_label("M — открыть\nEsc — закрыть", 13, COLOR_MUTED)
	sidebar_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sidebar_box.add_child(sidebar_note)

	var scroll := ScrollContainer.new()
	scroll.name = "ContentScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)

	_content = VBoxContainer.new()
	_content.name = "Content"
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 12)
	scroll.add_child(_content)

	_status_label = _make_label("Готово.", 14, COLOR_HINT)
	_status_label.name = "StatusLabel"
	layout.add_child(_status_label)

	_set_section_buttons("character")

func _style_panel(panel: PanelContainer, background: Color, border: Color, border_width: int, radius: int) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(0)
	style.set_content_margin_all(0)
	panel.add_theme_stylebox_override("panel", style)

func _make_label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label

func _make_button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(110, 38)
	button.add_theme_font_size_override("font_size", 15)
	preload("res://scripts/run_skin.gd").decorate(button)
	button.pressed.connect(callback)
	return button

# ============================================
# СЕКЦИИ
# ============================================
func _show_section(section_id: String) -> void:
	preload("res://scripts/run_skin.gd").enter(_content,0,.98)
	_current_section = section_id
	_set_section_buttons(section_id)
	_clear_content()
	_cache_player()
	match section_id:
		"character":
			_build_character_section()
		"enemies":
			_build_enemies_section()
		"items":
			_build_items_section()
		"skills":
			_build_skills_section()
		"game":
			_build_game_section()
		_:
			_build_character_section()

func _set_section_buttons(section_id: String) -> void:
	for id in _section_buttons:
		var button: Button = _section_buttons[id]
		button.button_pressed = String(id) == section_id

func _clear_content() -> void:
	if _content == null:
		return
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	_floor_spin = null

func _cache_player() -> void:
	_player = null
	_health = null
	_stats = null
	_xp = null
	_skills = null
	var tree := get_tree()
	if tree == null:
		return
	_player = tree.get_first_node_in_group("player") as Node2D
	if _player == null:
		return
	_health = _player.get_node_or_null("HealthComponent") as HealthComponent
	_stats = _player.get("stats") as PlayerStats
	_xp = _player.get_node_or_null("XPComponent") as XPComponent
	_skills = _player.get_node_or_null("SkillManager") as SkillManager

func _require_player() -> bool:
	if _player != null:
		return true
	_add_note(_content, "Игрок не найден. Откройте меню во время забега.", COLOR_WARNING)
	return false

func _add_page_title(title: String, hint: String) -> void:
	var title_label := _make_label(title, 24, COLOR_HEADING)
	_content.add_child(title_label)
	var hint_label := _make_label(hint, 14, COLOR_MUTED)
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(hint_label)

func _add_section_panel(title: String, hint: String = "") -> VBoxContainer:
	var panel := PanelContainer.new()
	_style_panel(panel, Color(0.04, 0.10, 0.15, 0.86), Color(0.10, 0.45, 0.58, 0.5), 1, 10)
	_content.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)

	if title != "":
		box.add_child(_make_label(title, 19, COLOR_HEADING))
	if hint != "":
		var hint_label := _make_label(hint, 13, COLOR_MUTED)
		hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(hint_label)
	return box

func _add_note(parent: Control, text: String, color: Color = COLOR_MUTED) -> void:
	var label := _make_label(text, 14, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)

func _add_grid(parent: Control, columns: int = 3) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 7)
	parent.add_child(grid)
	return grid

func _add_spin_row(
	grid: GridContainer,
	label_text: String,
	min_value: float,
	max_value: float,
	step: float,
	value: float,
	callback: Callable,
	suffix: String = ""
) -> SpinBox:
	var label := _make_label(label_text, 16, COLOR_BODY)
	label.custom_minimum_size = Vector2(240, 0)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	grid.add_child(label)

	var spin := SpinBox.new()
	spin.min_value = min_value
	spin.max_value = max_value
	spin.step = step
	spin.value = value
	spin.custom_minimum_size = Vector2(150, 36)
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(spin)

	grid.add_child(_make_label(suffix, 13, COLOR_MUTED))
	spin.value_changed.connect(callback)
	return spin

func _add_check_row(parent: Control, text: String, value: bool, callback: Callable) -> CheckBox:
	var check := CheckBox.new()
	check.text = text
	check.button_pressed = value
	check.add_theme_font_size_override("font_size", 15)
	check.toggled.connect(callback)
	parent.add_child(check)
	return check

func _add_buttons_row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	return row

func _add_button(row: HBoxContainer, text: String, callback: Callable) -> Button:
	var button := _make_button(text, callback)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(button)
	return button

# ============================================
# ПЕРСОНАЖ
# ============================================
func _build_character_section() -> void:
	_add_page_title("Персонаж", "Здоровье, боевые характеристики, опыт, монеты и ключи.")
	if not _require_player():
		return

	var health_box := _add_section_panel("Здоровье", "Максимум и текущее значение меняются сразу.")
	var health_grid := _add_grid(health_box)
	if _health != null:
		_add_spin_row(health_grid, "Текущее здоровье", 0, 99999, 1, _health.current_health,
			_on_health_current_changed, "hp")
		_add_spin_row(health_grid, "Максимум здоровья", 1, 99999, 1, _health.max_health,
			_on_health_max_changed, "hp")
		_add_check_row(health_box, "Бессмертие (игнорировать урон)", _health.invincible, _on_invincible_toggled)
		var health_actions := _add_buttons_row(health_box)
		_add_button(health_actions, "Вылечить", _on_heal)
		_add_button(health_actions, "Получить 10 урона", _on_test_damage)
	else:
		_add_note(health_box, "HealthComponent не найден.", COLOR_WARNING)

	var stats_box := _add_section_panel("Характеристики", "Базовые параметры атаки и передвижения.")
	if _stats != null:
		var stats_grid := _add_grid(stats_box)
		_add_spin_row(stats_grid, "Урон", 0.0, 9999.0, 0.5, _stats.damage, _on_stat_changed.bind("damage"), "ед.")
		_add_spin_row(stats_grid, "Скорость атаки", 0.1, 20.0, 0.1, _stats.attack_speed, _on_stat_changed.bind("attack_speed"), "x")
		_add_spin_row(stats_grid, "Скорость движения", 0.1, 20.0, 0.1, _stats.move_speed, _on_stat_changed.bind("move_speed"), "x")
		_add_spin_row(stats_grid, "Дальность атаки", 0.1, 20.0, 0.1, _stats.attack_range, _on_stat_changed.bind("attack_range"), "клетки")
	else:
		_add_note(stats_box, "PlayerStats не найден.", COLOR_WARNING)

	var xp_box := _add_section_panel("Опыт и уровень", "Уровень меняется без автоматической выдачи навыков.")
	if _xp != null:
		var xp_grid := _add_grid(xp_box)
		_add_spin_row(xp_grid, "Уровень", 1, 999, 1, _xp.current_level, _on_level_changed, "ур.")
		_add_spin_row(xp_grid, "Текущий опыт", 0, 999999, 0.1, _xp.current_xp, _on_xp_changed, "xp")
		var xp_actions := _add_buttons_row(xp_box)
		_add_button(xp_actions, "Сбросить опыт", _on_reset_xp)
	else:
		_add_note(xp_box, "XPComponent не найден.", COLOR_WARNING)

	var resources_box := _add_section_panel("Ресурсы", "Монеты и ключи текущего забега.")
	var resources_grid := _add_grid(resources_box)
	_add_spin_row(resources_grid, "Монеты", 0, 999999, 1, GameManager.gold, _on_gold_changed, "монет")
	_add_spin_row(resources_grid, "Ключи", 0, 999, 1, GameManager.keys, _on_keys_changed, "шт.")

func _on_health_current_changed(value: float) -> void:
	if _health == null:
		return
	_health.current_health = clampi(int(round(value)), 0, _health.max_health)
	_health.health_changed.emit(_health.current_health)

func _on_health_max_changed(value: float) -> void:
	if _health == null:
		return
	_health.max_health = maxi(1, int(round(value)))
	_health.current_health = mini(_health.current_health, _health.max_health)
	_health.health_changed.emit(_health.current_health)

func _on_invincible_toggled(enabled: bool) -> void:
	if _health != null:
		_health.invincible = enabled
	_set_status("Бессмертие: %s" % ("вкл" if enabled else "выкл"))

func _on_heal() -> void:
	if _health == null:
		return
	_health.heal(_health.max_health)
	_set_status("Здоровье восстановлено.")

func _on_test_damage() -> void:
	if _health == null:
		return
	_health.take_damage(10, true)
	_set_status("Нанесено 10 урона.")

func _on_stat_changed(value: float, key: String) -> void:
	if _stats == null:
		return
	match key:
		"damage":
			_stats.damage = maxf(0.0, value)
		"attack_speed":
			_stats.attack_speed = maxf(0.1, value)
		"move_speed":
			_stats.move_speed = maxf(0.1, value)
		"attack_range":
			_stats.attack_range = maxf(0.1, value)
	_stats.stats_changed.emit()

func _on_level_changed(value: float) -> void:
	if _xp == null:
		return
	_xp.current_level = maxi(1, int(round(value)))
	_xp.xp_gained.emit(_xp.current_xp, _xp.get_xp_to_next_level())
	_set_status("Уровень: %d" % _xp.current_level)

func _on_xp_changed(value: float) -> void:
	if _xp == null:
		return
	_xp.current_xp = maxf(0.0, snappedf(value, 0.1))
	_xp.xp_gained.emit(_xp.current_xp, _xp.get_xp_to_next_level())

func _on_reset_xp() -> void:
	if _xp == null:
		return
	_xp.current_xp = 0.0
	_xp.xp_gained.emit(_xp.current_xp, _xp.get_xp_to_next_level())
	_set_status("Опыт сброшен.")

func _on_gold_changed(value: float) -> void:
	GameManager.set_gold(int(round(value)))
	_set_status("Монеты: %d" % GameManager.gold)

func _on_keys_changed(value: float) -> void:
	GameManager.set_keys(int(round(value)))
	_set_status("Ключи: %d" % GameManager.keys)

# ============================================
# ВРАГИ
# ============================================
func _build_enemies_section() -> void:
	_add_page_title("Враги", "Спавн в текущей комнате. Новые враги сразу учитываются при зачистке.")
	var room := RoomManager.current_room
	if room == null or not is_instance_valid(room):
		_add_note(_content, "Текущая комната недоступна. Начните забег.", COLOR_WARNING)
		return

	var normal_box := _add_section_panel("Обычные враги", "Сейчас в комнате: %d" % _enemy_count())
	var normal_grid := _add_grid(normal_box, 2)
	for entry in DevTools.enemies(false):
		_add_spawn_button(normal_grid, entry)

	var boss_box := _add_section_panel("Боссы", "Босса можно призвать в любой комнате — удобно проверять атаки.")
	var boss_grid := _add_grid(boss_box, 2)
	for entry in DevTools.enemies(true):
		_add_spawn_button(boss_grid, entry)

	var actions := _add_buttons_row(_content)
	_add_button(actions, "Заспавнить 5 случайных", _spawn_random_enemies)
	_add_button(actions, "Убить всех врагов", _kill_all_enemies)

func _add_spawn_button(grid: GridContainer, entry: Dictionary) -> void:
	var enemy_id := String(entry["id"])
	var button := _make_button(String(entry["name"]), _spawn_enemy.bind(enemy_id))
	button.tooltip_text = String(entry.get("hint", ""))
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(button)

func _spawn_enemy(enemy_id: String) -> void:
	var room := RoomManager.current_room
	if room == null or not is_instance_valid(room) or not room.has_method("spawn_debug_enemy"):
		_set_status("Нет активной комнаты.", true)
		return
	var enemy = room.spawn_debug_enemy(enemy_id)
	if enemy == null:
		_set_status("Не удалось заспавнить: %s" % DevTools.enemy_name(enemy_id), true)
		return
	_set_status("Заспавнен: %s" % DevTools.enemy_name(enemy_id))
	_show_section("enemies")

func _spawn_random_enemies() -> void:
	var room := RoomManager.current_room
	if room == null or not is_instance_valid(room) or not room.has_method("spawn_debug_enemy"):
		_set_status("Нет активной комнаты.", true)
		return
	var catalog := DevTools.enemies(false)
	var spawned := 0
	for i in range(5):
		if catalog.is_empty():
			break
		var entry: Dictionary = catalog[randi() % catalog.size()]
		if room.spawn_debug_enemy(String(entry["id"])) != null:
			spawned += 1
	_set_status("Заспавнено врагов: %d" % spawned)
	_show_section("enemies")

func _kill_all_enemies() -> void:
	var killed := 0
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy.has_method("debug_kill") and not enemy.is_queued_for_deletion():
			enemy.debug_kill()
			killed += 1
	_set_status("Убито врагов: %d" % killed)
	_show_section("enemies")

func _enemy_count() -> int:
	var count := 0
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if not enemy.is_queued_for_deletion():
			count += 1
	return count

# ============================================
# ПРЕДМЕТЫ
# ============================================
func _build_items_section() -> void:
	_add_page_title("Предметы", "Выдача применяет эффект сразу и увеличивает счётчик копий.")
	if not _require_player():
		return
	var actions := _add_buttons_row(_content)
	_add_button(actions, "Случайный предмет", _give_random_item)
	for item_id in Items.ITEM_IDS:
		_add_item_row(String(item_id))

func _add_item_row(item_id: String) -> void:
	var panel := PanelContainer.new()
	_style_panel(panel, Color(0.05, 0.11, 0.16, 0.72), Color(0.10, 0.36, 0.46, 0.4), 1, 8)
	_content.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	panel.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)

	var icon := TextureRect.new()
	icon.texture = ItemSprites.texture_for(item_id)
	icon.custom_minimum_size = Vector2(32, 32)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(icon)

	var name_label := _make_label(Items.display_name(item_id), 16, COLOR_BODY)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.tooltip_text = Items.description(item_id)
	row.add_child(name_label)

	var count_label := _make_label("x%d" % _player.item_count(item_id), 14, COLOR_MUTED)
	count_label.custom_minimum_size = Vector2(52, 0)
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(count_label)

	var one_button := _make_button("Выдать", _give_item.bind(item_id, 1))
	one_button.custom_minimum_size = Vector2(96, 34)
	one_button.tooltip_text = Items.description(item_id)
	row.add_child(one_button)

	var five_button := _make_button("×5", _give_item.bind(item_id, 5))
	five_button.custom_minimum_size = Vector2(58, 34)
	row.add_child(five_button)

func _give_random_item() -> void:
	_give_item(Items.random_item_id(_player), 1)

func _give_item(item_id: String, amount: int) -> void:
	if _player == null:
		_set_status("Игрок не найден.", true)
		return
	for i in range(maxi(1, amount)):
		_player.add_item(item_id)
	_set_status("Выдано: %s ×%d" % [Items.display_name(item_id), amount])
	_show_section("items")

# ============================================
# НАВЫКИ
# ============================================
func _build_skills_section() -> void:
	_add_page_title("Навыки", "Выдача занимает первый свободный слот, повторная — повышает уровень.")
	if not _require_player():
		return
	if _skills == null:
		_add_note(_content, "SkillManager не найден.", COLOR_WARNING)
		return

	var slots_box := _add_section_panel("Слоты", "Текущие навыки в слотах 1–4.")
	for i in range(SkillManager.SLOT_COUNT):
		var skill := _skills.get_skill(i)
		var text := "Слот %d: —" % (i + 1)
		if skill != null:
			text = "Слот %d: %s (ур. %d)" % [i + 1, skill.skill_name, skill.level]
		_add_note(slots_box, text, COLOR_BODY)

	var library_box := _add_section_panel("Библиотека", "«Выдать» добавляет навык или улучшает уже изученный.")
	for skill_id in SkillLibrary.ids():
		_add_skill_row(library_box, StringName(skill_id))

	var actions := _add_buttons_row(_content)
	_add_button(actions, "Сбросить навыки", _reset_skills)

func _add_skill_row(parent: Control, skill_id: StringName) -> void:
	var preview := SkillLibrary.create(skill_id)
	var slot := _skills.slot_for_skill(skill_id)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)

	var name_label := _make_label(preview.skill_name, 16, COLOR_BODY)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.tooltip_text = preview.description
	row.add_child(name_label)

	var level_text := "не изучен"
	if slot >= 0:
		level_text = "ур. %d" % _skills.get_skill(slot).level
	var level_label := _make_label(level_text, 14, COLOR_MUTED)
	level_label.custom_minimum_size = Vector2(88, 0)
	level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(level_label)

	var button_text := "Улучшить" if slot >= 0 else "Выдать"
	var button := _make_button(button_text, _grant_skill.bind(skill_id))
	button.custom_minimum_size = Vector2(112, 34)
	row.add_child(button)

func _grant_skill(skill_id: StringName) -> void:
	if _skills == null:
		return
	var slot := _skills.slot_for_skill(skill_id)
	if slot >= 0:
		var owned := _skills.get_skill(slot)
		_skills.acquire_skill(owned, slot)
		_set_status("Навык улучшен: %s (ур. %d)" % [owned.skill_name, owned.level])
	else:
		var free_slot := _find_free_skill_slot()
		if free_slot < 0:
			_set_status("Нет свободного слота. Сбросьте навыки или улучшите изученный.", true)
			return
		var skill := SkillLibrary.create(skill_id)
		_skills.acquire_skill(skill, free_slot)
		_set_status("Навык выдан: %s (слот %d)" % [skill.skill_name, free_slot + 1])
	_show_section("skills")

func _find_free_skill_slot() -> int:
	for i in range(SkillManager.SLOT_COUNT):
		if _skills.get_skill(i) == null:
			return i
	return -1

func _reset_skills() -> void:
	if _skills == null:
		return
	for i in range(SkillManager.SLOT_COUNT):
		_skills.set_skill(i, null)
	_set_status("Навыки сброшены.")
	_show_section("skills")

# ============================================
# ИГРА
# ============================================
func _build_game_section() -> void:
	_add_page_title("Игра", "Сложность, таймер забега и генерация этажа.")
	var diff_box := _add_section_panel("Сложность",
		"Сложность растёт на 1 за минуту и на 5 за каждый следующий этаж. Ползунок перематывает таймер и перенастраивает живых врагов.")
	var diff_grid := _add_grid(diff_box)
	_add_spin_row(diff_grid, "Сложность", 0.0, 999.0, 0.1, GameManager.get_difficulty(),
		_on_difficulty_changed, "ед.")
	_add_note(diff_box, "Время забега: %s" % GameManager.format_time(GameManager.run_time))
	_add_check_row(diff_box, "Остановить таймер", not GameManager.run_active, _on_timer_stopped_toggled)

	var floor_box := _add_section_panel("Этаж",
		"Перегенерация загружает стартовую комнату выбранного этажа, не сбрасывая предметы игрока.")
	var floor_grid := _add_grid(floor_box)
	_floor_spin = _add_spin_row(floor_grid, "Номер этажа", 1, 99, 1, GameManager.current_floor, _noop, "")
	var floor_actions := _add_buttons_row(floor_box)
	_add_button(floor_actions, "Загрузить этаж", _load_floor)
	_add_button(floor_actions, "Следующий этаж", _load_next_floor)
	_add_note(floor_box, "Seed забега: %d" % GameManager.run_seed)

func _noop(_value: float) -> void:
	pass

func _on_difficulty_changed(value: float) -> void:
	# Ползунок задаёт итоговую сложность: этажный вклад уже зафиксирован,
	# поэтому перематываем только ту часть, которая зависит от времени.
	var time_part: float = maxf(0.0, value - GameManager.floor_difficulty())
	var run_time := time_part / GameManager.DIFFICULTY_PER_MINUTE * 60.0
	GameManager.set_run_time(run_time)
	var applied: float = GameManager.get_difficulty()
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy.has_method("configure_difficulty"):
			enemy.configure_difficulty(applied)
	_set_status("Сложность: %.1f" % applied)

func _on_timer_stopped_toggled(stopped: bool) -> void:
	GameManager.run_active = not stopped
	_set_status("Таймер остановлен." if stopped else "Таймер запущен.")

func _load_floor() -> void:
	if _floor_spin == null:
		return
	var floor_value := maxi(1, int(round(_floor_spin.value)))
	RoomManager.load_floor(floor_value)
	_cache_player()
	_set_status("Загружен этаж %d." % GameManager.current_floor)
	_show_section("game")

func _load_next_floor() -> void:
	if _floor_spin == null:
		return
	_floor_spin.value = GameManager.current_floor + 1
	_load_floor()

# ============================================
# СТАТУС
# ============================================
func _set_status(text: String, is_error: bool = false) -> void:
	if _status_label == null:
		return
	_status_label.text = text
	_status_label.add_theme_color_override("font_color", COLOR_WARNING if is_error else COLOR_HINT)
