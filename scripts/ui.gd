extends CanvasLayer

const RunSkin := preload("res://scripts/run_skin.gd")
var _last_second := -1

# ⭐ ССЫЛКИ НА УЗЛЫ
@onready var health_bar: HudBar = $TopLeftPanel/VBoxContainer/HealthBar
@onready var xp_bar: HudBar = $TopLeftPanel/VBoxContainer/XPBar

# ⭐ КОМПОНЕНТЫ
var health_component: HealthComponent
var xp_component: XPComponent
var level_up_menu: LevelUpMenu = null
var _skill_manager: SkillManager = null
var _player: Node2D = null
var _pending_level_ups: int = 0

# ⭐ РАЗМЕРЫ
const BAR_WIDTH: float = 274.0
const BAR_HEIGHT: float = 44.0

# ⭐ HUD ЗАБЕГА
var _floor_label: Label = null
var _gold_label: Label = null
var _keys_label: Label = null
var _timer_label: Label = null
var _message_label: Label = null
var _message_token: int = 0

# ⭐ ХАРАКТЕРИСТИКИ ИГРОКА (слева экрана)
const INVENTORY_COLUMNS: int = 4
var _stat_labels: Dictionary = {}
var _items_row: GridContainer = null

func _ready() -> void:
	var portrait := _make_hud_plaque("Portrait")
	portrait.position = Vector2(16,14)
	portrait.custom_minimum_size = Vector2(84,84)
	add_child(portrait)
	RunSkin.badge(portrait,preload("res://sprites/abyss/frames/portrait.png"),66)
	RunSkin.enter(portrait)
	
	# Инициализируем размеры полосок
	health_bar.custom_minimum_size = Vector2(BAR_WIDTH, BAR_HEIGHT)
	xp_bar.custom_minimum_size = Vector2(BAR_WIDTH, 32)
	health_bar.fill_left = Color("c1245a")
	health_bar.fill_right = Color("ff606e")
	health_bar.border_color = Color("f99190")
	xp_bar.fill_left = Color("683ab5")
	xp_bar.fill_right = Color("af89ff")
	
	add_child(preload("res://scripts/run_display.gd").new())
	_build_status_hud()
	_build_stats_panel()
	_connect_game_signals()

	# Меню выбора навыка создаём заранее: оно должно работать на паузе.
	level_up_menu = LevelUpMenu.new()
	level_up_menu.name = "LevelUpMenu"
	level_up_menu.closed.connect(_on_level_up_menu_closed)
	add_child(level_up_menu)

	# ⭐ ОТКЛАДЫВАЕМ поиск игрока
	call_deferred("_initialize_components")

	# Кооператив: меню уровня открывается у обоих, пауза снимается только
	# после выбора каждого игрока.
	var network := get_node_or_null("/root/NetworkManager")
	if network != null:
		if network.has_signal("level_up_requested"):
			network.level_up_requested.connect(_on_network_level_up_requested)
		if network.has_signal("level_up_round_finished"):
			network.level_up_round_finished.connect(_on_network_level_round_finished)

func _make_hud_plaque(plaque_name: String) -> PanelContainer:
	var plaque := PanelContainer.new()
	plaque.name = plaque_name
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color("100c23de")
	style.border_color = Color("65567f")
	style.set_border_width_all(2)
	style.border_width_bottom = 3
	style.set_corner_radius_all(0)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.52)
	style.shadow_size = 3
	style.shadow_offset = Vector2(2, 2)
	style.set_content_margin(SIDE_LEFT, 10)
	style.set_content_margin(SIDE_RIGHT, 12)
	style.set_content_margin(SIDE_TOP, 7)
	style.set_content_margin(SIDE_BOTTOM, 7)
	plaque.add_theme_stylebox_override("panel", style)
	return plaque

# ============================================
# HUD ЗАБЕГА: ЭТАЖ / МОНЕТЫ / КЛЮЧИ / ТАЙМЕР / СООБЩЕНИЯ
# ============================================
func _build_status_hud() -> void:
	var plaque := _make_hud_plaque("StatusPlaque")
	plaque.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	plaque.offset_left = 14
	plaque.offset_top = -110
	plaque.offset_right = 182
	plaque.offset_bottom = -14
	add_child(plaque)

	var panel := VBoxContainer.new()
	panel.name = "StatusPanel"
	panel.add_theme_constant_override("separation", 9)
	plaque.add_child(panel)

	_floor_label = _make_status_label("Этаж 1")
	_floor_label.add_theme_color_override("font_color", Color(0.48, 0.94, 1.0, 1.0))
	_gold_label = _make_status_label("Монеты: 0")
	_gold_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.34, 1.0))
	_keys_label = _make_status_label("Ключи: 0")
	_keys_label.add_theme_color_override("font_color", Color(0.86, 0.72, 1.0, 1.0))
	panel.add_child(_floor_label)
	panel.add_child(_gold_label)
	panel.add_child(_keys_label)
	for entry in [[_gold_label,preload("res://sprites/abyss/frames/coin.png")],[_keys_label,preload("res://sprites/abyss/frames/key.png")]]:
		var icon := TextureRect.new()
		icon.texture = entry[1]
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.size = Vector2(29,29)
		icon.position = Vector2(0,-5)
		entry[0].add_child(icon)

	_timer_label = _make_status_label(GameManager.format_time(0.0))
	_timer_label.name = "RunTimerLabel"
	_timer_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_timer_label.offset_left = -160
	_timer_label.offset_top = 18
	_timer_label.offset_right = 160
	_timer_label.offset_bottom = 36
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_label.add_theme_font_size_override("font_size", 22)
	add_child(_timer_label)

	_message_label = Label.new()
	_message_label.name = "MessageLabel"
	_message_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_message_label.offset_left = -535
	_message_label.offset_top = 82
	_message_label.offset_right = 535
	_message_label.offset_bottom = 106
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message_label.add_theme_font_size_override("font_size", 22)
	_message_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.55, 1.0))
	_message_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_message_label.add_theme_constant_override("shadow_offset_x", 2)
	_message_label.add_theme_constant_override("shadow_offset_y", 2)
	add_child(_message_label)
	RoomManager.room_changed.connect(func(_pos, _kind):
		_message_label.text = ""
		_message_token += 1
	)

# ============================================
# ХАРАКТЕРИСТИКИ ИГРОКА: «Характеристика - Показатель»
# ============================================
func _build_stats_panel() -> void:
	var plaque := _make_hud_plaque("StatsPlaque")
	plaque.set_anchors_preset(Control.PRESET_TOP_LEFT)
	plaque.offset_left = 16
	plaque.offset_top = 114
	plaque.offset_right = 310
	plaque.offset_bottom = 214
	add_child(plaque)

	var panel := VBoxContainer.new()
	panel.name = "StatsPanel"
	panel.add_theme_constant_override("separation", 3)
	plaque.add_child(panel)

	for key in ["damage", "attack_speed", "move_speed", "attack_range"]:
		var label := _make_status_label("")
		label.add_theme_font_size_override("font_size", 16)
		label.add_theme_color_override("font_color",Color("d9ccfe"))
		panel.add_child(label)
		_stat_labels[key] = label

	_items_row = GridContainer.new()
	_items_row.name = "ItemsRow"
	_items_row.columns = INVENTORY_COLUMNS
	_items_row.add_theme_constant_override("h_separation", 6)
	_items_row.add_theme_constant_override("v_separation", 4)
	panel.add_child(_items_row)

func _refresh_stats() -> void:
	var player = CombatTargets.local_player(get_tree())
	if player == null or player.stats == null:
		return
	var s = player.stats
	if _stat_labels.has("damage"):
		_stat_labels["damage"].text = "Урон        %.2f" % s.damage
		_stat_labels["attack_speed"].text = "Темп        %.2f" % s.attack_speed
		_stat_labels["move_speed"].text = "Бег         %.2f" % s.move_speed
		_stat_labels["attack_range"].text = "Дальность   %.2f" % s.attack_range

func _on_item_added(_item_id: String, _count: int) -> void:
	var player = CombatTargets.local_player(get_tree())
	if player:
		_refresh_items(player)
		RunSkin.enter(_items_row,0,1.08)

## Иконки собранных предметов с количеством копий; описание — в подсказке.
func _refresh_items(player) -> void:
	if _items_row == null:
		return
	for child in _items_row.get_children():
		child.free()
	for item_id in Items.ITEM_IDS:
		var count := int(player.items.get(item_id, 0))
		if count <= 0:
			continue
		var slot := HBoxContainer.new()
		slot.add_theme_constant_override("separation", 2)
		var icon := TextureRect.new()
		icon.texture = ItemSprites.texture_for(item_id)
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.custom_minimum_size = Vector2(32, 32)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_STOP
		icon.mouse_entered.connect(_on_inventory_item_hovered.bind(icon, item_id, count))
		icon.mouse_exited.connect(_on_inventory_item_unhovered.bind(icon))
		slot.add_child(icon)
		var count_label := _make_status_label("x%d" % count)
		count_label.add_theme_font_size_override("font_size", 14)
		count_label.add_theme_color_override("font_color", Items.rarity_color(Items.rarity(item_id)))
		count_label.visible = count > 1
		slot.add_child(count_label)
		_items_row.add_child(slot)

## Инвентарь использует то же окно описания, что и магазин.
func _on_inventory_item_hovered(icon: Control, item_id: String, count: int) -> void:
	var tooltip := get_node_or_null("/root/ItemTooltip")
	if tooltip != null:
		tooltip.show_item(icon, item_id, -1, count)

func _on_inventory_item_unhovered(icon: Control) -> void:
	var tooltip := get_node_or_null("/root/ItemTooltip")
	if tooltip != null:
		tooltip.hide_for(icon)

func _make_status_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Color(0.94, 0.98, 1.0, 0.98))
	label.add_theme_color_override("font_outline_color", Color(0.01, 0.03, 0.06, 1.0))
	label.add_theme_constant_override("outline_size", 3)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	return label

func _connect_game_signals() -> void:
	GameManager.floor_changed.connect(_on_floor_changed)
	GameManager.gold_changed.connect(_on_gold_changed)
	GameManager.keys_changed.connect(_on_keys_changed)
	GameManager.run_time_changed.connect(_on_run_time_changed)
	GameManager.message_shown.connect(_on_message_shown)

	_on_floor_changed(GameManager.current_floor)
	_on_gold_changed(GameManager.gold)
	_on_keys_changed(GameManager.get_key_count())
	_on_run_time_changed(GameManager.run_time)

func _on_floor_changed(floor_index: int) -> void:
	if _floor_label:
		_floor_label.text = "Этаж %d" % maxi(1, floor_index)

func _on_gold_changed(total: int) -> void:
	if _gold_label:
		RunSkin.enter(_gold_label,0,1.12)
		_gold_label.text = "   %d" % maxi(0, total)

func _on_keys_changed(count: int) -> void:
	if _keys_label:
		RunSkin.enter(_keys_label,0,1.12)
		_keys_label.text = "   %d" % maxi(0, count)

func _on_run_time_changed(elapsed: float) -> void:
	if _timer_label and _last_second != int(elapsed):
		_last_second = int(elapsed)
		_timer_label.text = "%02d:%02d" % [int(elapsed)/60,int(elapsed)%60]

func _on_message_shown(text: String) -> void:
	if _message_label == null:
		return
	_message_token += 1
	_message_label.text = text
	RunSkin.enter(_message_label,0,1.07)
	var token := _message_token
	get_tree().create_timer(3.0).timeout.connect(_clear_message.bind(token))

func _clear_message(token: int) -> void:
	if token != _message_token or _message_label == null:
		return
	_message_label.text = ""

func _initialize_components() -> void:
	# Находим компоненты игрока
	var player = CombatTargets.local_player(get_tree())
	if not player:
		push_warning("❌ Player not found! Retrying...")
		# ⭐ Пробуем снова через 0.1 секунду
		await get_tree().create_timer(0.1).timeout
		_initialize_components()
		return
	
	_player = player as Node2D
	if player.get("network_id") == 2:
		$Portrait.get_child(0).texture = RunSkin.hero_icon(true)
	_skill_manager = player.get_node_or_null("SkillManager") as SkillManager

	# Подключаем HealthComponent
	health_component = player.get_node_or_null("HealthComponent")
	if health_component:
		health_component.health_changed.connect(_update_health_bar)
		_update_health_bar(health_component.current_health)
	else:
		push_warning("❌ HealthComponent not found")
	
	# Подключаем XPComponent
	xp_component = player.get_node_or_null("XPComponent")
	if xp_component:
		xp_component.xp_gained.connect(_update_xp_bar)
		xp_component.level_up.connect(_on_level_up)
		_update_xp_bar(xp_component.current_xp, xp_component.get_xp_to_next_level())
	else:
		push_warning("❌ XPComponent not found")

	# Подключаем характеристики и предметы игрока
	if player.stats:
		player.stats.stats_changed.connect(_refresh_stats)
		_refresh_stats()
	if player.has_signal("item_added"):
		player.item_added.connect(_on_item_added)
		_refresh_items(player)

func _update_health_bar(current_health: int) -> void:
	if not health_component:
		push_warning("⚠️ _update_health_bar: health_component is null")
		return
	
	var max_health = health_component.max_health
	health_bar.set_values(float(current_health), float(max_health))
	health_bar.set_title("ЗДОРОВЬЕ")


func _update_xp_bar(current_xp: float, xp_to_next: int) -> void:
	if not xp_component:
		push_warning("⚠️ _update_xp_bar: xp_component is null")
		return
	xp_bar.set_values(current_xp, float(xp_to_next), "LVL %d" % xp_component.get_level())


func _on_level_up(new_level: int) -> void:
	preload("res://scripts/audio_event.gd").sfx(self, "level_up")
	if xp_component != null:
		xp_bar.set_values(xp_component.current_xp,
			float(xp_component.get_xp_to_next_level()), "LVL %d" % new_level)

	# ⭐ Визуальный эффект повышения уровня (мигание полоски)
	var tween = create_tween()
	tween.tween_property(xp_bar, "modulate", Color.YELLOW, 0.1)
	tween.tween_property(xp_bar, "modulate", Color.WHITE, 0.2)

	var network := get_node_or_null("/root/NetworkManager")
	if network != null and network.is_coop():
		# Уровень общий: меню выбора получают оба игрока.
		if network.is_client():
			return
		_pending_level_ups += 1
		if not network.is_level_round_active():
			network.host_begin_level_round()
		call_deferred("_try_show_level_up_menu")
		return

	# Один вызов add_xp может дать несколько уровней — показываем меню по очереди.
	_pending_level_ups += 1
	call_deferred("_try_show_level_up_menu")


func _try_show_level_up_menu() -> void:
	if _pending_level_ups <= 0 or level_up_menu == null or level_up_menu.visible:
		return
	var network := get_node_or_null("/root/NetworkManager")
	if network != null and network.is_coop() and not network.is_level_round_active():
		return
	if _skill_manager == null or _player == null:
		var player = CombatTargets.local_player(get_tree())
		if player != null:
			_player = player as Node2D
			if _skill_manager == null:
				_skill_manager = player.get_node_or_null("SkillManager") as SkillManager
	if _skill_manager == null:
		return
	level_up_menu.show_offer(_skill_manager, _player)


func _on_level_up_menu_closed() -> void:
	var network := get_node_or_null("/root/NetworkManager")
	if network != null and network.is_coop():
		if network.is_client() and _skill_manager != null:
			network.submit_loadout(_skill_manager.export_loadout())
		network.notify_level_up_menu_closed()
		return
	if _pending_level_ups > 0:
		_pending_level_ups -= 1
	call_deferred("_try_show_level_up_menu")

## Хост прислал событие «новый уровень»: клиент открывает своё меню.
func _on_network_level_up_requested(new_level: int) -> void:
	_pending_level_ups += 1
	if xp_component != null:
		xp_bar.set_values(xp_component.current_xp,
			float(xp_component.get_xp_to_next_level()), "LVL %d" % new_level)
	call_deferred("_refresh_player_components")
	call_deferred("_try_show_level_up_menu")

## Оба игрока выбрали навыки: закрываем раунд и, если остались уровни,
## хост запускает следующий.
func _on_network_level_round_finished() -> void:
	if _pending_level_ups > 0:
		_pending_level_ups -= 1
	var network := get_node_or_null("/root/NetworkManager")
	if network != null and network.is_host() and _pending_level_ups > 0 \
			and not network.is_level_round_active():
		network.host_begin_level_round()
	call_deferred("_try_show_level_up_menu")

## После сетевого события скиллов/уровня перечитываем компоненты локального
## игрока: на клиенте смена сцены могла произойти раньше UI.
func _refresh_player_components() -> void:
	var player := CombatTargets.local_player(get_tree())
	if player == null or player == _player:
		return
	_player = player as Node2D
	_skill_manager = player.get_node_or_null("SkillManager") as SkillManager
