extends Control
class_name Minimap

# ⭐ НАСТРОЙКИ РАЗМЕРА
@export var cell_size: float = 24.0
@export var cell_spacing: float = 3.0
@export var border_width: float = 2.0
@export var max_visible_range: int = 4
@export var frame_width: float = 2.0

const MAP_SIZE: Vector2 = Vector2(170.0, 170.0)
const MAP_MARGIN: float = 5.0
const ARROW_RADIUS: float = 62.0

# ⭐ ЦВЕТА
const COLOR_CURRENT: Color = Color(1.0, 1.0, 1.0, 1.0)
const COLOR_VISITED: Color = Color(0.7, 0.7, 0.7, 1.0)
const COLOR_HIDDEN: Color = Color(0.3, 0.3, 0.3, 1.0)
const COLOR_BOSS: Color = Color(0.9, 0.2, 0.2, 1.0)
const COLOR_START: Color = Color(0.35, 0.8, 0.45, 1.0)
const COLOR_TREASURE: Color = Color(0.95, 0.78, 0.25, 1.0)
const COLOR_SHOP: Color = Color(0.35, 0.6, 1.0, 1.0)
const COLOR_BORDER: Color = Color(1.0, 1.0, 1.0, 0.9)
const COLOR_BACKGROUND: Color = Color(0.0, 0.0, 0.0, 0.5)
const COLOR_FRAME: Color = Color(0.0, 0.0, 0.0, 1.0)

# ⭐ СОСТОЯНИЕ
var _room_cells: Dictionary = {}  # Vector2i → ColorRect
var _border_rect: ColorRect = null
var _bg_rect: ColorRect = null
var _frame_rect: ColorRect = null
var _difficulty_label: Label = null
var _boss_arrow: Polygon2D = null
var _effective_cell_size: float = 24.0

func _ready() -> void:
	# Настраиваем позицию и размер через код
	position = Vector2(-180, 10)
	size = MAP_SIZE

	RoomManager.room_changed.connect(_on_room_changed)
	if not GameManager.difficulty_changed.is_connected(_on_difficulty_changed):
		GameManager.difficulty_changed.connect(_on_difficulty_changed)
	_create_difficulty_label()
	_rebuild_map()
	_on_difficulty_changed(GameManager.get_difficulty())

	print("=== MINIMAP READY ===")

func _on_room_changed(new_pos: Vector2i, room_type: String) -> void:
	_rebuild_map()

func _create_difficulty_label() -> void:
	if _difficulty_label and is_instance_valid(_difficulty_label):
		return
	_difficulty_label = Label.new()
	_difficulty_label.name = "DifficultyLabel"
	_difficulty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_difficulty_label.add_theme_font_size_override("font_size", 16)
	_difficulty_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
	_difficulty_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_difficulty_label.add_theme_constant_override("shadow_offset_x", 1)
	_difficulty_label.add_theme_constant_override("shadow_offset_y", 1)
	_difficulty_label.text = "Сложность: 0.0"
	add_child(_difficulty_label)

func _on_difficulty_changed(value: float) -> void:
	if _difficulty_label and is_instance_valid(_difficulty_label):
		_difficulty_label.text = "Сложность: %.1f" % maxf(0.0, value)

func _update_difficulty_label_position() -> void:
	if not (_difficulty_label and is_instance_valid(_difficulty_label)):
		return
	_difficulty_label.position = Vector2(0, MAP_SIZE.y + 4)
	_difficulty_label.size = Vector2(MAP_SIZE.x, 24)

## Миникарта показывает локальное окно вокруг текущей комнаты. Так даже
## этаж на 60 комнат остаётся читаемым. Комната босса отмечается всегда,
## даже неисследованная; если она за пределами окна — рисуется стрелка.
func _rebuild_map() -> void:
	var rooms: Dictionary = MapGenerator.rooms
	if rooms.is_empty():
		return

	var current_pos: Vector2i = MapGenerator.current_room_pos
	var boss_pos: Vector2i = MapGenerator.boss_room_position
	var radius: int = maxi(2, max_visible_range)
	var window_cells: int = radius * 2 + 1
	var step: float = minf(
		cell_size + cell_spacing,
		(MAP_SIZE.x - MAP_MARGIN * 2.0) / float(window_cells)
	)
	var effective: float = maxf(2.0, step - cell_spacing)
	_effective_cell_size = effective
	var visible_rooms := _get_visible_rooms(current_pos, boss_pos, radius)

	# ⭐ ШАГ 1: Удаляем квадраты, которых больше нет в окне
	var to_remove: Array = []
	for pos in _room_cells.keys():
		if not visible_rooms.has(pos):
			to_remove.append(pos)
	for pos in to_remove:
		var cell = _room_cells[pos]
		if is_instance_valid(cell):
			remove_child(cell)
			cell.queue_free()
		_room_cells.erase(pos)

	_update_static_layers()
	var center := MAP_SIZE * 0.5
	var cell_offset := Vector2(effective, effective) * 0.5

	# ⭐ ШАГ 2: Обновляем или создаём квадраты комнат
	for pos in visible_rooms:
		var room_data = rooms.get(pos, {})
		var room_type = room_data.get("type", "normal")
		var domain_type = String(room_data.get("domain_type", ""))
		var visited = room_data.get("visited", false)
		var is_current = (pos == current_pos)
		var is_boss = (room_type == "boss" or domain_type == "BOSS" or pos == boss_pos)

		# Босс виден всегда, остальные спецкомнаты — только после посещения.
		var color: Color
		if is_boss:
			color = COLOR_BOSS
		elif is_current:
			color = COLOR_CURRENT
		elif not visited:
			color = COLOR_HIDDEN
		else:
			color = _room_color(domain_type)

		var cell_position := center + Vector2(pos - current_pos) * step - cell_offset
		if _room_cells.has(pos):
			var cell = _room_cells[pos]
			cell.color = color
			cell.size = Vector2(effective, effective)
			cell.position = cell_position
		else:
			var cell = ColorRect.new()
			cell.size = Vector2(effective, effective)
			cell.position = cell_position
			cell.color = color
			add_child(cell)
			_room_cells[pos] = cell

	# ⭐ ШАГ 3: Обводка текущей комнаты
	if _room_cells.has(current_pos):
		_update_border((_room_cells[current_pos] as ColorRect).position)
	elif _border_rect and is_instance_valid(_border_rect):
		_border_rect.visible = false

	_update_boss_arrow(current_pos, boss_pos, radius, center)
	_update_difficulty_label_position()

func _update_static_layers() -> void:
	var bg_pos := Vector2.ZERO
	if _bg_rect == null or not is_instance_valid(_bg_rect):
		_bg_rect = ColorRect.new()
		_bg_rect.name = "Background"
		_bg_rect.color = COLOR_BACKGROUND
		add_child(_bg_rect)
	_bg_rect.position = bg_pos
	_bg_rect.size = MAP_SIZE

	if _frame_rect == null or not is_instance_valid(_frame_rect):
		_frame_rect = ColorRect.new()
		_frame_rect.name = "Frame"
		_frame_rect.color = COLOR_FRAME
		add_child(_frame_rect)
	_frame_rect.position = bg_pos - Vector2(frame_width, frame_width)
	_frame_rect.size = MAP_SIZE + Vector2(frame_width * 2.0, frame_width * 2.0)

	# Рамка позади фона, фон позади комнат.
	move_child(_frame_rect, 0)
	move_child(_bg_rect, 1 if _frame_rect and is_instance_valid(_frame_rect) else 0)

func _room_color(domain_type: String) -> Color:
	match domain_type:
		"START":
			return COLOR_START
		"TREASURE":
			return COLOR_TREASURE
		"SHOP":
			return COLOR_SHOP
		"BOSS":
			return COLOR_BOSS
	return COLOR_VISITED

func _update_border(pos: Vector2) -> void:
	if _border_rect and is_instance_valid(_border_rect):
		_border_rect.visible = true
		_border_rect.position = pos - Vector2(border_width, border_width)
		_border_rect.size = Vector2(_effective_cell_size + border_width * 2, _effective_cell_size + border_width * 2)
	else:
		_border_rect = ColorRect.new()
		_border_rect.name = "CurrentRoomBorder"
		_border_rect.color = COLOR_BORDER
		_border_rect.position = pos - Vector2(border_width, border_width)
		_border_rect.size = Vector2(_effective_cell_size + border_width * 2, _effective_cell_size + border_width * 2)
		add_child(_border_rect)

func _get_visible_rooms(current_pos: Vector2i, boss_pos: Vector2i, radius: int) -> Array:
	var visible: Array = []
	var rooms: Dictionary = MapGenerator.rooms
	for pos in rooms:
		if absi(pos.x - current_pos.x) > radius or absi(pos.y - current_pos.y) > radius:
			continue
		# Босс показываем всегда, даже если комната ещё не найдена.
		if MapGenerator.is_room_discovered(pos) or pos == boss_pos:
			visible.append(pos)
	return visible

## Стрелка у края миникарты, если босс находится за пределами локального окна.
func _update_boss_arrow(current_pos: Vector2i, boss_pos: Vector2i, radius: int, center: Vector2) -> void:
	var valid := boss_pos != Vector2i(-1, -1) and MapGenerator.rooms.has(boss_pos)
	if not valid:
		_hide_boss_arrow()
		return
	var delta := boss_pos - current_pos
	if absi(delta.x) <= radius and absi(delta.y) <= radius:
		_hide_boss_arrow()
		return

	var direction := Vector2(float(delta.x), float(delta.y)).normalized()
	if direction == Vector2.ZERO:
		_hide_boss_arrow()
		return

	if _boss_arrow == null or not is_instance_valid(_boss_arrow):
		_boss_arrow = Polygon2D.new()
		_boss_arrow.name = "BossDirectionArrow"
		_boss_arrow.polygon = PackedVector2Array([
			Vector2(14, 0), Vector2(-9, -9), Vector2(-3, 0), Vector2(-9, 9)
		])
		_boss_arrow.color = COLOR_BOSS
		add_child(_boss_arrow)

	_boss_arrow.visible = true
	_boss_arrow.position = center + direction * ARROW_RADIUS
	_boss_arrow.rotation = direction.angle()
	move_child(_boss_arrow, get_child_count() - 1)

func _hide_boss_arrow() -> void:
	if _boss_arrow and is_instance_valid(_boss_arrow):
		_boss_arrow.visible = false
