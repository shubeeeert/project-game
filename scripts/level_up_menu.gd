extends CanvasLayer
class_name LevelUpMenu
const RunSkin := preload("res://scripts/run_skin.gd")

## Ретро 32-битное меню выбора навыка при повышении уровня.
## Три горизонтальные карточки с крупными пиксельными иконками стихий,
## сравнением характеристик и визуальной панелью 4 слотов снизу.

signal closed

var _manager: SkillManager = null
var _choices: Array = []
var _selected: Skill = null
var _user: Node = null

var _panel: PanelContainer = null
var _title: Label = null
var _hint: Label = null
var _cards: Array = []
var _slot_buttons: Array = []

const COLOR_UPGRADE: Color = Color(0.35, 1.0, 0.56)
const COLOR_OLD: Color = Color(0.58, 0.68, 0.78)
const COLOR_TITLE: Color = Color(1.0, 0.88, 0.36)
const COLOR_BODY: Color = Color(0.84, 0.92, 0.98)
const COLOR_HINT: Color = Color("67ffdf")
const COLOR_WARNING: Color = Color(1.0, 0.42, 0.40)

const SHORT_DESCRIPTIONS: Dictionary = {
	SkillLibrary.FIREBALL: "Поджигающий шар огня со взрывом по площади",
	SkillLibrary.FIRE_BIND: "1 с огненного щита-пузыря + путы (+15% радиус/ур.)",
	SkillLibrary.ICE_SLASH: "Широкий ледяной взмах на 3 клетки с обморожением",
	SkillLibrary.ICE_LANCE: "Стремительный рывок-копьё с отскоком при ударе",
	SkillLibrary.WIND_DASH: "Рывок на 4 клетки сквозь врагов + 1 с неуязвимости",
	SkillLibrary.TORNADO: "Вихрь, затягивающий и уносящий врагов вперёд",
	SkillLibrary.EARTH_PULSE: "Сейсмическая волна камней вокруг игрока",
	SkillLibrary.EARTH_WALL: "Стена-щит: блокирует пули и сбивает врагов",
}


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	visible = false
	add_to_group("level_up_menu")
	_build()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var keys: Array = ["1", "2", "3", "4"]
	if _manager != null and not _manager.skill_keys.is_empty():
		keys = _manager.skill_keys
	for i in range(mini(keys.size(), SkillManager.SLOT_COUNT)):
		if not event.is_action_pressed(StringName(keys[i])):
			continue
		get_viewport().set_input_as_handled()
		if _selected == null:
			_set_hint("Сначала выберите карточку навыка, затем нажмите 1–4.", COLOR_WARNING)
			return
		_assign_selected_to_slot(i)
		return


func _build() -> void:
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.01, 0.025, 0.055, 0.84)
	add_child(dim)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.custom_minimum_size = Vector2(1300, 764)
	_style_panel(_panel)
	center.add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	_panel.add_child(margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 14)
	margin.add_child(layout)

	# Верхняя аркадная шапка
	var header_box := VBoxContainer.new()
	header_box.add_theme_constant_override("separation", 6)
	layout.add_child(header_box)

	_title = _make_label("НОВЫЙ УРОВЕНЬ!", 28, COLOR_TITLE)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header_box.add_child(_title)

	_hint = _make_label("Выберите навык.", 15, COLOR_HINT)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header_box.add_child(_hint)

	# Тонкая неоновая разделительная полоса
	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(0, 2)
	divider.color = Color(0.24, 0.88, 0.98, 0.65)
	layout.add_child(divider)

	# 3 горизонтальные ретро-карточки навыков с крупными пиксельными иконками
	var cards_row := HBoxContainer.new()
	cards_row.name = "CardsRow"
	cards_row.add_theme_constant_override("separation", 16)
	cards_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(cards_row)

	for i in range(3):
		var card := _build_skill_card(i)
		cards_row.add_child(card["button"])
		_cards.append(card)

	# Нижний док выбора слота [1..4] с превью текущих иконок
	var dock_label := _make_label("АКТИВНЫЕ СЛОТЫ  [ 1 • 2 • 3 • 4 ]", 14, Color(0.62, 0.84, 0.94))
	dock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(dock_label)

	var slots_row := HBoxContainer.new()
	slots_row.name = "SlotsRow"
	slots_row.add_theme_constant_override("separation", 12)
	slots_row.alignment = BoxContainer.ALIGNMENT_CENTER
	layout.add_child(slots_row)

	for i in range(SkillManager.SLOT_COUNT):
		var slot_data := _build_slot_button(i)
		slots_row.add_child(slot_data["button"])
		_slot_buttons.append(slot_data)


func _build_skill_card(index: int) -> Dictionary:
	var button := Button.new()
	button.name = "SkillChoice_%d" % (index + 1)
	button.custom_minimum_size = Vector2(370, 466)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.text = ""
	button.add_child(preload("res://scripts/button_trim.gd").new())
	button.pressed.connect(_on_skill_selected.bind(index))

	var inner := MarginContainer.new()
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_theme_constant_override("margin_left", 12)
	inner.add_theme_constant_override("margin_right", 12)
	inner.add_theme_constant_override("margin_top", 10)
	inner.add_theme_constant_override("margin_bottom", 10)
	button.add_child(inner)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 8)
	inner.add_child(vbox)

	# Верхняя строка: бейдж стихии + уровень
	var top_bar := HBoxContainer.new()
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(top_bar)

	var elem_badge := _make_label("ОГОНЬ", 13, Color.WHITE)
	elem_badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(elem_badge)

	var level_badge := _make_label("НОВЫЙ", 13, COLOR_UPGRADE)
	level_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top_bar.add_child(level_badge)

	# Центр: рамка с крупной 64x64 пиксельной иконкой навыка!
	var icon_center := CenterContainer.new()
	icon_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(icon_center)

	var icon_socket := PanelContainer.new()
	icon_socket.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_socket.custom_minimum_size = Vector2(104, 104)
	icon_center.add_child(icon_socket)

	var icon_pad := CenterContainer.new()
	icon_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_socket.add_child(icon_pad)

	var icon_rect := TextureRect.new()
	icon_rect.name = "SkillIcon"
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_rect.custom_minimum_size = Vector2(84, 84)
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_pad.add_child(icon_rect)

	# Название навыка
	var name_label := _make_label("Навык", 18, COLOR_TITLE)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(name_label)

	# Описание + статы
	var desc_label := _make_label("", 16, COLOR_BODY)
	desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.custom_minimum_size = Vector2(0, 94)
	vbox.add_child(desc_label)

	var stats_panel := PanelContainer.new()
	stats_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var st_box := StyleBoxFlat.new()
	st_box.bg_color = Color("0a0719db")
	st_box.border_color = Color("584675")
	st_box.set_border_width_all(1)
	st_box.set_corner_radius_all(0)
	st_box.set_content_margin_all(8)
	stats_panel.add_theme_stylebox_override("panel", st_box)
	vbox.add_child(stats_panel)

	var stats_info := RichTextLabel.new()
	stats_info.name = "Info"
	stats_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_info.bbcode_enabled = false
	stats_info.scroll_active = false
	stats_info.fit_content = true
	stats_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stats_panel.add_child(stats_info)

	# Нижний индикатор действия
	var action_label := _make_label("ВЫБРАТЬ", 14, COLOR_HINT)
	action_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(action_label)

	return {
		"button": button,
		"elem_badge": elem_badge,
		"level_badge": level_badge,
		"icon_socket": icon_socket,
		"icon_rect": icon_rect,
		"name_label": name_label,
		"desc_label": desc_label,
		"stats_info": stats_info,
		"action_label": action_label,
	}


func _build_slot_button(index: int) -> Dictionary:
	var button := Button.new()
	button.name = "SlotChoice_%d" % (index + 1)
	button.custom_minimum_size = Vector2(288, 76)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.text = ""
	button.add_child(preload("res://scripts/button_trim.gd").new())
	button.pressed.connect(_on_slot_pressed.bind(index))

	var hbox := HBoxContainer.new()
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.offset_left = 8
	hbox.offset_right = -8
	hbox.offset_top = 6
	hbox.offset_bottom = -6
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 8)
	button.add_child(hbox)

	var key_label := _make_label("[%d]" % (index + 1), 13, COLOR_TITLE)
	key_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hbox.add_child(key_label)

	var icon_rect := TextureRect.new()
	icon_rect.name = "SlotIcon"
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_rect.custom_minimum_size = Vector2(36, 36)
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hbox.add_child(icon_rect)

	var text_col := VBoxContainer.new()
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.alignment = BoxContainer.ALIGNMENT_CENTER
	text_col.add_theme_constant_override("separation", 2)
	hbox.add_child(text_col)

	var title_lbl := _make_label("Свободен", 13, Color.WHITE)
	title_lbl.clip_text = true
	text_col.add_child(title_lbl)

	var sub_lbl := _make_label("Клавиша %d" % (index + 1), 11, COLOR_OLD)
	sub_lbl.clip_text = true
	text_col.add_child(sub_lbl)

	return {
		"button": button,
		"icon_rect": icon_rect,
		"title_lbl": title_lbl,
		"sub_lbl": sub_lbl,
	}


func _style_panel(panel: PanelContainer) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("130e27fc")
	style.border_color = Color("8171aa")
	style.set_border_width_all(3)
	style.border_width_bottom = 5
	style.set_corner_radius_all(0)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.78)
	style.shadow_size = 6
	style.shadow_offset = Vector2(5, 5)
	panel.add_theme_stylebox_override("panel", style)


func _card_style(bg: Color, border: Color, border_w: int = 2) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(border_w)
	st.border_width_bottom = border_w + 2
	st.set_corner_radius_all(0)
	st.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	st.shadow_size = 3
	st.shadow_offset = Vector2(3, 3)
	return st


func _make_label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.01, 0.03, 0.06, 1.0))
	label.add_theme_constant_override("outline_size", 3)
	return label


func _set_hint(text: String, color: Color) -> void:
	_hint.text = text
	_hint.add_theme_color_override("font_color", color)


func show_offer(manager: SkillManager, user: Node = null) -> void:
	_manager = manager
	_user = user
	_choices = manager.get_offer() if manager != null else []
	if _choices.is_empty():
		return
	_selected = null
	visible = true
	if get_tree() != null:
		get_tree().paused = true
	_refresh()
	RunSkin.enter(_panel)
	for i in mini(_choices.size(),_cards.size()):
		RunSkin.enter(_cards[i].button,.055 * (i+1),.85)
	_cards[0].button.grab_focus()

func _refresh() -> void:
	if _selected == null:
		_set_hint("Выберите навык и нажмите 1–4. Для улучшения нажмите на знакомую карточку.", COLOR_HINT)
	else:
		_set_hint("Выберите свободный слот [1–4] для «%s»." % _selected.skill_name, COLOR_TITLE)

	for i in range(_cards.size()):
		var card: Dictionary = _cards[i]
		var button: Button = card["button"]
		if i >= _choices.size():
			button.visible = false
			continue
		button.visible = true
		_render_card(card, _choices[i])

	for i in range(_slot_buttons.size()):
		var slot_data: Dictionary = _slot_buttons[i]
		var button: Button = slot_data["button"]
		var icon_rect: TextureRect = slot_data["icon_rect"]
		var title_lbl: Label = slot_data["title_lbl"]
		var sub_lbl: Label = slot_data["sub_lbl"]

		var current: Skill = _manager.get_skill(i) if _manager != null else null
		icon_rect.texture = current.icon if current != null else preload("res://sprites/abyss/frames/lock.png")

		if _manager == null or _selected == null:
			button.disabled = false
			if current != null:
				title_lbl.text = current.skill_name
				title_lbl.add_theme_color_override("font_color", Elements.blend(current.elements).lightened(0.25))
				sub_lbl.text = "Ур. %d" % current.level
				sub_lbl.add_theme_color_override("font_color", COLOR_OLD)
			else:
				title_lbl.text = "Свободен"
				title_lbl.add_theme_color_override("font_color", COLOR_HINT)
				sub_lbl.text = "Пустой слот"
				sub_lbl.add_theme_color_override("font_color", COLOR_OLD)
			continue

		if current != null:
			if current.skill_id == _selected.skill_id:
				button.disabled = false
				title_lbl.text = current.skill_name
				title_lbl.add_theme_color_override("font_color", COLOR_UPGRADE)
				sub_lbl.text = "Ур. %d → %d" % [current.level, current.level + 1]
				sub_lbl.add_theme_color_override("font_color", COLOR_UPGRADE)
			else:
				button.disabled = true
				title_lbl.text = current.skill_name
				title_lbl.add_theme_color_override("font_color", COLOR_OLD)
				sub_lbl.text = "ЗАНЯТ"
				sub_lbl.add_theme_color_override("font_color", COLOR_WARNING)
		else:
			var duplicate_upgrade: bool = _manager.has_skill(_selected.skill_id)
			button.disabled = duplicate_upgrade
			title_lbl.text = "Назначить сюда" if not duplicate_upgrade else "Улучшение"
			title_lbl.add_theme_color_override("font_color", COLOR_UPGRADE if not duplicate_upgrade else COLOR_OLD)
			sub_lbl.text = "Клавиша %d" % (i + 1)
			sub_lbl.add_theme_color_override("font_color", COLOR_HINT)


func _render_card(card: Dictionary, skill: Skill) -> void:
	var button: Button = card["button"]
	var elem_badge: Label = card["elem_badge"]
	var level_badge: Label = card["level_badge"]
	var icon_socket: PanelContainer = card["icon_socket"]
	var icon_rect: TextureRect = card["icon_rect"]
	var name_label: Label = card["name_label"]
	var desc_label: Label = card["desc_label"]
	var info: RichTextLabel = card["stats_info"]
	var action_label: Label = card["action_label"]

	var elem_color: Color = Elements.blend(skill.elements)
	var is_selected: bool = (_selected == skill)

	var owned: Skill = null
	if _manager != null:
		var slot := _manager.slot_for_skill(skill.skill_id)
		if slot >= 0:
			owned = _manager.get_skill(slot)

	var preview_level: int = (owned.level + 1) if owned != null else 1
	var preview: Skill = skill.duplicate() as Skill
	preview.level = preview_level
	var new_multiplier: float = preview.damage_multiplier()
	var new_damage: int = preview.damage_for(_user)

	# Стиль карточки с подсветкой стихии и рамкой выбранной карточки
	var bg_normal := Color("170d2a").lerp(elem_color, 0.08)
	var bg_hover := Color("32204c").lerp(elem_color, 0.18)
	var border_normal := COLOR_TITLE if is_selected else elem_color.lerp(Color(0.24, 0.86, 0.98), 0.3)
	var border_hover := Color(1.0, 0.94, 0.55) if is_selected else elem_color.lightened(0.35)
	button.add_theme_stylebox_override("normal", _card_style(bg_normal, border_normal, 3 if is_selected else 2))
	button.add_theme_stylebox_override("hover", _card_style(bg_hover, border_hover, 3))
	button.add_theme_stylebox_override("pressed", _card_style(bg_hover, COLOR_TITLE, 3))
	button.add_theme_stylebox_override("focus", _card_style(bg_hover, border_hover, 3))
	button.tooltip_text = _short_description(skill)

	# Стиль рамки иконки
	var sock := StyleBoxFlat.new()
	sock.bg_color = Color(0.015, 0.035, 0.06, 1.0)
	sock.border_color = COLOR_TITLE if is_selected else elem_color
	sock.set_border_width_all(2)
	sock.set_corner_radius_all(0)
	icon_socket.add_theme_stylebox_override("panel", sock)

	# Назначение 32-битной пиксельной иконки навыка
	var tex: Texture2D = skill.icon
	if tex == null:
		var fallback_path := "res://sprites/abyss/frames/%s.png" % String(skill.skill_id)
		if ResourceLoader.exists(fallback_path):
			tex = load(fallback_path)
	icon_rect.texture = tex

	elem_badge.text = Elements.display_list(skill.elements).to_upper()
	elem_badge.add_theme_color_override("font_color", elem_color.lightened(0.2))

	if owned != null:
		level_badge.text = "УР.%d → %d" % [owned.level, preview_level]
		level_badge.add_theme_color_override("font_color", COLOR_UPGRADE)
	else:
		level_badge.text = "НОВЫЙ"
		level_badge.add_theme_color_override("font_color", COLOR_TITLE)

	name_label.text = skill.skill_name
	desc_label.text = _short_description(skill)

	info.clear()
	var show_old: bool = owned != null
	var old_damage_text: String = ""
	if show_old:
		old_damage_text = "%s (%d)" % [_percent(owned.damage_multiplier()), owned.damage_for(_user)]
	_render_stat_line(info, "Урон", old_damage_text, "%s (%d)" % [_percent(new_multiplier), new_damage], show_old)
	info.newline()

	var new_radius: float = preview.radius_cells()
	if new_radius > 0.0:
		var old_radius_text: String = _cells(owned.radius_cells()) if show_old else ""
		_render_stat_line(info, "Радиус", old_radius_text, _cells(new_radius), show_old)
		info.newline()

	_push_style(info, COLOR_OLD, 10)
	info.add_text("Перезарядка: %s с" % String.num(preview.cooldown, 1))
	_pop_style(info)
	if not show_old:
		info.newline()
		info.newline()
		_push_style(info, elem_color, 10)
		info.add_text(_reaction_tip(skill))
		_pop_style(info)

	if owned != null:
		action_label.text = "[ УЛУЧШИТЬ ]"
		action_label.add_theme_color_override("font_color", COLOR_UPGRADE)
	elif is_selected:
		action_label.text = "[ ВЫБРАНО  ·  1–4 ]"
		action_label.add_theme_color_override("font_color", COLOR_TITLE)
	else:
		action_label.text = "[ ВЫБРАТЬ НАВЫК ]"
		action_label.add_theme_color_override("font_color", COLOR_HINT)


func _reaction_tip(skill: Skill) -> String:
	if Elements.has(skill.elements, Elements.FIRE):
		return "По обмороженной цели урон удваивается."
	if Elements.has(skill.elements, Elements.ICE):
		return "По горящей цели урон удваивается."
	if Elements.has(skill.elements, Elements.WIND):
		return "После льда замораживает цель на 1 с."
	return "Гасит горение. Сначала используйте огонь и лёд."

func _short_description(skill: Skill) -> String:
	var text: String = String(SHORT_DESCRIPTIONS.get(skill.skill_id, ""))
	return text if not text.is_empty() else skill.flavor


func _render_stat_line(info: RichTextLabel, label: String, old_value: String, new_value: String,
		show_old: bool) -> void:
	if show_old:
		_push_style(info, COLOR_OLD, 10)
		info.add_text("%s: %s" % [label, old_value])
		_pop_style(info)
		info.add_text(" → ")
		_push_style(info, COLOR_UPGRADE, 12)
		info.add_text(new_value)
		_pop_style(info)
	else:
		_push_style(info, COLOR_BODY, 10)
		info.add_text("%s: " % label)
		_pop_style(info)
		_push_style(info, COLOR_UPGRADE, 12)
		info.add_text(new_value)
		_pop_style(info)


func _push_style(info: RichTextLabel, color: Color, font_size: int) -> void:
	info.push_color(color)
	info.push_font_size(font_size + 5)


func _pop_style(info: RichTextLabel) -> void:
	info.pop()
	info.pop()


func _percent(value: float) -> String:
	return "%d%%" % int(roundf(value * 100.0))


func _cells(value: float) -> String:
	return "%s кл." % String.num(value, 1)


func _on_skill_selected(index: int) -> void:
	if index < 0 or index >= _choices.size():
		return
	var skill: Skill = _choices[index]
	_selected = skill
	RunSkin.enter(_cards[index].icon_rect,0.0,1.22)

	if _manager != null:
		var slot := _manager.slot_for_skill(skill.skill_id)
		if slot >= 0:
			if _manager.acquire_skill(skill, slot):
				close()
			return

	_refresh()


func _on_slot_pressed(index: int) -> void:
	_assign_selected_to_slot(index)


func _assign_selected_to_slot(index: int) -> bool:
	if _manager == null or _selected == null:
		return false
	if index < 0 or index >= _manager.skill_slots.size():
		return false

	var current: Skill = _manager.get_skill(index)
	if current != null and current.skill_id != _selected.skill_id:
		_set_hint("Слот %d занят (%s). Выберите свободный слот 1–4." % [
			index + 1, current.skill_name,
		], COLOR_WARNING)
		return false

	if _manager.acquire_skill(_selected, index):
		close()
		return true
	_set_hint("Не удалось назначить «%s» в слот %d." % [_selected.skill_name, index + 1],
		COLOR_WARNING)
	return false


func close() -> void:
	visible = false
	if get_tree() != null:
		var network := get_node_or_null("/root/NetworkManager")
		if network != null and network.has_method("is_coop") and network.is_coop():
			get_tree().paused = true
		else:
			get_tree().paused = false
	closed.emit()
