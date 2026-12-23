extends Control
class_name SkillBar

# ⭐ НАСТРОЙКИ МАСШТАБА (меняются в Инспекторе)
@export var icon_size: float = 64.0
@export var icon_spacing: float = 12.0
@export var screen_margin: float = 12.0
@export var key_label_height: float = 22.0
@export var font_size: int = 16

# ⭐ ЦВЕТА (ретро 32-битный кибер-аркадный стиль)
@export var icon_color: Color = Color("110d24ee")
@export var icon_border_color: Color = Color("7d6a9c")
@export var cooldown_overlay_color: Color = Color(0.01, 0.03, 0.07, 0.74)
@export var text_color: Color = Color(0.95, 0.99, 1.0, 1.0)
@export var ready_color: Color = Color(0.95, 0.99, 1.0, 1.0)
@export var on_cooldown_color: Color = Color(0.55, 0.68, 0.78, 1.0)

# ⭐ ИКОНКИ (пока пустые, можно назначить позже)
@export var skill_icons: Array[Texture2D] = []

var _slots: Array = []
var _skill_manager: SkillManager = null

func _ready() -> void:
	_build_layout()
	call_deferred("_connect_skill_manager")

# ============================================
# ПОСТРОЕНИЕ ИНТЕРФЕЙСА
# ============================================
func _build_layout() -> void:
	# Очищаем старые элементы
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_slots.clear()
	
	var slot_count: int = SkillManager.SLOT_COUNT
	var total_width = slot_count * icon_size + (slot_count - 1) * icon_spacing
	var total_height = icon_size + key_label_height
	
	# ⭐ ПРИВЯЗКА К ПРАВОМУ НИЖНЕМУ УГЛУ
	anchor_left = 1.0
	anchor_top = 1.0
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = -total_width - screen_margin
	offset_top = -total_height - screen_margin
	offset_right = -screen_margin
	offset_bottom = -screen_margin
	
	for i in range(slot_count):
		var slot = _create_slot(i)
		_slots.append(slot)

func _create_slot(index: int) -> Dictionary:
	var slot_root = Control.new()
	slot_root.name = "SkillSlot_%d" % (index + 1)
	slot_root.size = Vector2(icon_size, icon_size + key_label_height)
	slot_root.position = Vector2(index * (icon_size + icon_spacing), 0)
	add_child(slot_root)
	
	# Тень слота
	var shadow := ColorRect.new()
	shadow.name = "Shadow"
	shadow.position = Vector2(3, 3)
	shadow.size = Vector2(icon_size, icon_size)
	shadow.color = Color(0.0, 0.0, 0.0, 0.62)
	slot_root.add_child(shadow)

	# Фон иконки
	var background = ColorRect.new()
	background.name = "Background"
	background.size = Vector2(icon_size, icon_size)
	background.color = icon_color
	slot_root.add_child(background)
	
	# Рамка (4 тонких полосы)
	var borders := _create_borders(slot_root)
	
	# Сама 32-битная пиксельная иконка навыка
	var icon = TextureRect.new()
	icon.name = "Icon"
	icon.position = Vector2(4, 4)
	icon.size = Vector2(icon_size - 8.0, icon_size - 8.0)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if index < skill_icons.size() and skill_icons[index] != null:
		icon.texture = skill_icons[index]
	slot_root.add_child(icon)

	# Замок / звезда — векторная иконка состояния слота.
	var status_icon := SkillIcon.new()
	status_icon.name = "StatusIcon"
	status_icon.size = Vector2(icon_size, icon_size)
	status_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_icon.configure_lock()
	slot_root.add_child(status_icon)

	# Затемнение поверх иконки во время кулдауна
	var overlay = ColorRect.new()
	overlay.name = "CooldownOverlay"
	overlay.size = Vector2(icon_size, icon_size)
	overlay.color = cooldown_overlay_color
	overlay.visible = false
	slot_root.add_child(overlay)
	
	# Текст кулдауна (по центру иконки)
	var cooldown_label = Label.new()
	cooldown_label.name = "CooldownLabel"
	cooldown_label.size = Vector2(icon_size, icon_size)
	cooldown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cooldown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cooldown_label.add_theme_font_size_override("font_size", font_size + 4)
	cooldown_label.add_theme_color_override("font_color", text_color)
	cooldown_label.text = ""
	slot_root.add_child(cooldown_label)
	
	# Подпись кнопки (1, 2, 3, 4) ПОД иконкой
	var key_label = Label.new()
	key_label.name = "KeyLabel"
	key_label.position = Vector2(0, icon_size + 2)
	key_label.size = Vector2(icon_size, key_label_height - 2)
	key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	key_label.add_theme_font_size_override("font_size", font_size)
	key_label.add_theme_color_override("font_color", text_color)
	key_label.text = str(index + 1)
	slot_root.add_child(key_label)

	# Бейдж уровня навыка (появляется только после получения).
	var level_label := Label.new()
	level_label.name = "LevelLabel"
	level_label.position = Vector2(icon_size - 34, 2)
	level_label.size = Vector2(32, 18)
	level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	level_label.add_theme_font_size_override("font_size", 16)
	level_label.add_theme_constant_override("outline_size",5)
	level_label.add_theme_color_override("font_outline_color",Color("190c2d"))
	level_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.45))
	level_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	level_label.text = ""
	slot_root.add_child(level_label)

	# Подпись стихий под звездой.
	var element_label := Label.new()
	element_label.name = "ElementLabel"
	element_label.position = Vector2(0, icon_size - 18)
	element_label.size = Vector2(icon_size, 16)
	element_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	element_label.add_theme_font_size_override("font_size", 11)
	element_label.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0))
	element_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	element_label.text = ""
	slot_root.add_child(element_label)

	return {
		"root": slot_root,
		"background": background,
		"borders": borders,
		"icon": icon,
		"status_icon": status_icon,
		"overlay": overlay,
		"cooldown_label": cooldown_label,
		"key_label": key_label,
		"level_label": level_label,
		"element_label": element_label
	}

func _create_borders(parent: Control) -> Array:
	var thickness = 2.0
	var size = Vector2(icon_size, icon_size)
	
	var borders = [
		[Vector2.ZERO, Vector2(size.x, thickness)],
		[Vector2(0, size.y - thickness), Vector2(size.x, thickness)],
		[Vector2.ZERO, Vector2(thickness, size.y)],
		[Vector2(size.x - thickness, 0), Vector2(thickness, size.y)]
	]
	var nodes: Array = []
	for border_data in borders:
		var border = ColorRect.new()
		border.position = border_data[0]
		border.size = border_data[1]
		border.color = icon_border_color
		parent.add_child(border)
		nodes.append(border)
	return nodes

# ============================================
# ПОДКЛЮЧЕНИЕ К ИГРОКУ
# ============================================
func _connect_skill_manager() -> void:
	var local := CombatTargets.local_player(get_tree())
	if local:
		_skill_manager = local.get_node_or_null("SkillManager")

var _retry_after := 0.0

func _process(delta: float) -> void:
	if not is_instance_valid(_skill_manager):
		_retry_after -= delta
		if _retry_after <= 0.0:
			_connect_skill_manager()
			_retry_after = .25
		return
	for i in mini(_slots.size(), _skill_manager.skill_slots.size()):
		var ui: Dictionary = _slots[i]
		var skill: Skill = _skill_manager.skill_slots[i]
		var level := skill.level if skill else 0
		if ui.get("skill") != skill or ui.get("level",-1) != level:
			ui.skill = skill
			ui.level = level
			ui.ready = false
			_set_icon(ui,skill)
		if not skill:
			continue
		var ready := skill.is_skill_ready()
		if ui.ready == ready and ready:
			continue
		if ui.ready != ready or not ui.overlay.visible:
			ui.ready = ready
			ui.overlay.visible = not ready
			ui.key_label.modulate = ready_color if ready else on_cooldown_color
			var accent: Color = ui.accent
			for border in ui.borders:
				border.color = accent if ready else accent.darkened(.55)
			if ready:
				ui.cooldown_label.text = ""
				preload("res://scripts/run_skin.gd").enter(ui.icon,0,1.32)
				continue
		var remaining := maxf(0,skill.get_current_cooldown())
		var height := roundf(icon_size * minf(1,remaining/maxf(.1,skill.cooldown)))
		ui.overlay.size.y = height
		ui.overlay.position.y = icon_size-height
		var tick := ceili(remaining*10)
		if tick != ui.get("tick",-1) or ui.cooldown_label.text == "":
			ui.tick = tick
			ui.cooldown_label.text = "%.1f" % (tick * .1)

func _set_icon(ui: Dictionary, skill: Skill) -> void:
	ui.overlay.visible = false
	ui.cooldown_label.text = ""
	ui.icon.texture = skill.icon if skill else null
	ui.status_icon.visible = not ui.icon.texture
	ui.level_label.text = str(skill.level) if skill else ""
	ui.element_label.text = ""
	ui.key_label.modulate = ready_color
	if skill:
		var element := StringName(skill.elements[0]) if not skill.elements.is_empty() else Elements.FIRE
		ui.status_icon.configure_skill(element)
		ui.accent = Elements.color(element)
		ui.key_label.add_theme_color_override("font_color",ui.accent)
	else:
		ui.status_icon.configure_lock()
		ui.key_label.add_theme_color_override("font_color",Color("ac9fcf"))
		for border in ui.borders:
			border.color = Color("695687")
