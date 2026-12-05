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

## Размер одного блока формы на миникарте. 0.44 шага сетки оставляет
## big/L-комнате (2x2 блока) место внутри своей клетки, нормальная комната
## (1x1) выглядит заметно меньше — размеры на карте соответствуют форме.
const SHAPE_UNIT_RATIO: float = 0.44
const CONNECTION_WIDTH: float = 3.0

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
const COLOR_CONNECTION: Color = Color(0.62, 0.68, 0.75, 0.75)

const RoomShape = preload("res://scripts/generation/core/room_shape.gd")

# ⭐ СОСТОЯНИЕ
## pos → ColorRect первого блока. Словарь сохранён для HUD-проверок и
## обратной совместимости; форма комнаты хранится в _block_cells.
var _room_cells: Dictionary = {}
var _block_cells: Dictionary = {}       # pos → Array[ColorRect]
var _icon_rects: Dictionary = {}        # pos → Rect2 (габарит формы)
var _connections: Dictionary = {}       # "x:y:dir" → Line2D
var _border_cells: Array = []
var _border_rect: ColorRect = null
var _bg_rect: ColorRect = null
var _frame_rect: ColorRect = null
var _connection_layer: Node2D = null
var _border_layer: Control = null
var _room_layer: Control = null
var _difficulty_label: Label = null
var _boss_arrow: Polygon2D = null
var _effective_cell_size: float = 24.0

func _ready() -> void:
	# Настраиваем позицию и размер через код
	position = Vector2(-180, 10)
	size = MAP_SIZE

	_create_static_layers()
	RoomManager.room_changed.connect(_on_room_changed)
	if not GameManager.difficulty_changed.is_connected(_on_difficulty_changed):
		GameManager.difficulty_changed.connect(_on_difficulty_changed)
	_create_difficulty_label()
	_rebuild_map()
	_on_difficulty_changed(GameManager.get_difficulty())

	print("=== MINIMAP READY ===")

func _create_static_layers() -> void:
	_frame_rect = ColorRect.new()
	_frame_rect.name = "Frame"
	_frame_rect.color = COLOR_FRAME
	_frame_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_frame_rect)

	_bg_rect = ColorRect.new()
	_bg_rect.name = "Background"
	_bg_rect.color = COLOR_BACKGROUND
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg_rect)

	_connection_layer = Node2D.new()
	_connection_layer.name = "Connections"
	add_child(_connection_layer)

	_border_layer = Control.new()
	_border_layer.name = "Borders"
	_border_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_border_layer)

	_room_layer = Control.new()
	_room_layer.name = "Rooms"
	_room_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_room_layer)

	_update_static_layers()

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

## Миникарта показывает локальное окно вокруг текущей комнаты. Комната
## рисуется настоящим набором блоков формы: big/L занимают 2x2 блока,
## long — 2x1, поэтому их размер и ориентация видны сразу. Связи рисуются
## между дверными клетками соседних форм, а не между условными центрами.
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
	var unit: float = maxf(3.0, step * SHAPE_UNIT_RATIO)
	_effective_cell_size = unit
	var visible_rooms := _get_visible_rooms(current_pos, boss_pos, radius)
	var visible_set: Dictionary = {}
	for pos in visible_rooms:
		visible_set[pos] = true

	_remove_stale_rooms(visible_set)
	_update_static_layers()
	var center := MAP_SIZE * 0.5

	# ⭐ Обновляем блоки форм и запоминаем габариты для связей.
	for pos in visible_rooms:
		var room_data = rooms.get(pos, {})
		var cell_center := center + Vector2(pos - current_pos) * step
		var color := _color_for_room(pos, current_pos, boss_pos, room_data)
		_update_room_blocks(pos, room_data, cell_center, unit, color)

	_update_borders(current_pos, unit)

	# ⭐ Связи: каждая дверь ведёт к реальной двери соседа.
	var active: Dictionary = {}
	for pos in visible_rooms:
		var room_data = rooms.get(pos, {})
		var doors: Dictionary = room_data.get("doors", {})
		for direction in ["right", "down"]:
			if not bool(doors.get(direction, false)):
				continue
			var delta := _direction_vector(String(direction))
			var neighbor: Vector2i = pos + delta
			if not visible_set.has(neighbor) or not _icon_rects.has(neighbor):
				continue
			var neighbor_data = rooms.get(neighbor, {})
			var key := "%d:%d:%s" % [pos.x, pos.y, String(direction)]
			active[key] = true
			var from_point := door_anchor(room_data, String(direction), _icon_rects[pos])
			var to_point := door_anchor(neighbor_data, _opposite_direction(String(direction)), _icon_rects[neighbor])
			var visited: bool = bool(room_data.get("visited", false)) or bool(neighbor_data.get("visited", false))
			_update_connection(key, from_point, to_point, _connection_color(visited))
	_remove_stale_connections(active)

	_update_boss_arrow(current_pos, boss_pos, radius, center)
	_update_difficulty_label_position()

## Цвет комнаты на миникарте: босс виден всегда, остальные — как раньше.
func _color_for_room(pos: Vector2i, current_pos: Vector2i, boss_pos: Vector2i, room_data: Dictionary) -> Color:
	var room_type = room_data.get("type", "normal")
	var domain_type = String(room_data.get("domain_type", ""))
	var visited = room_data.get("visited", false)
	var is_current = (pos == current_pos)
	var is_boss = (room_type == "boss" or domain_type == "BOSS" or pos == boss_pos)
	if is_boss:
		return COLOR_BOSS
	if is_current:
		return COLOR_CURRENT
	if not visited:
		return COLOR_HIDDEN
	return _room_color(domain_type)

## Клетки, которые занимает форма комнаты, в локальных блочных координатах.
static func room_extent(room: Dictionary) -> Vector2i:
	var extent := Vector2i(1, 1)
	for value in RoomShape.blocks(room):
		var block: Vector2i = value
		extent.x = maxi(extent.x, block.x + 1)
		extent.y = maxi(extent.y, block.y + 1)
	return extent

## Прямоугольник иконки формы внутри клетки миникарты.
static func icon_rect(room: Dictionary, cell_center: Vector2, unit: float) -> Rect2:
	var extent := room_extent(room)
	var icon_size := Vector2(float(extent.x), float(extent.y)) * unit
	return Rect2(cell_center - icon_size * 0.5, icon_size)

## Мировая (экранная) точка двери на краю иконки. Дверная клетка берётся из
## payload (game-grid), поэтому для L-формы связь выходит из занятой части
## стороны, а не из середины пустого габарита.
static func door_anchor(room: Dictionary, direction: String, rect: Rect2) -> Vector2:
	var extent := room_extent(room)
	var domain_w := extent.x * RoomShape.BLOCK_WIDTH
	var domain_h := extent.y * RoomShape.BLOCK_HEIGHT
	var cell := _door_domain_cell(room, direction, domain_w, domain_h)
	var point := rect.position + Vector2(
		(float(cell.x) + 0.5) / float(domain_w) * rect.size.x,
		(float(cell.y) + 0.5) / float(domain_h) * rect.size.y
	)
	match direction:
		"up":
			point.y = rect.position.y
		"down":
			point.y = rect.position.y + rect.size.y
		"left":
			point.x = rect.position.x
		"right":
			point.x = rect.position.x + rect.size.x
	return point

static func _door_domain_cell(room: Dictionary, direction: String, domain_w: int, domain_h: int) -> Vector2i:
	var raw_cells: Variant = room.get("door_cells", {})
	if raw_cells is Dictionary and (raw_cells as Dictionary).has(direction):
		var raw: Variant = (raw_cells as Dictionary)[direction]
		if raw is Dictionary:
			return Vector2i(
				clampi(int((raw as Dictionary).get("grid_x", 1)) - 1, 0, domain_w - 1),
				clampi(int((raw as Dictionary).get("grid_y", 1)) - 1, 0, domain_h - 1)
			)
	# Старые данные без door_cells: середина соответствующей стороны.
	match direction:
		"up":
			return Vector2i(domain_w / 2, 0)
		"down":
			return Vector2i(domain_w / 2, domain_h - 1)
		"left":
			return Vector2i(0, domain_h / 2)
		"right":
			return Vector2i(domain_w - 1, domain_h / 2)
	return Vector2i(domain_w / 2, domain_h / 2)

func _update_room_blocks(pos: Vector2i, room_data: Dictionary, cell_center: Vector2, unit: float, color: Color) -> void:
	var rect := icon_rect(room_data, cell_center, unit)
	_icon_rects[pos] = rect
	var shape_blocks: Array = RoomShape.blocks(room_data)
	var existing: Array = _block_cells.get(pos, [])
	# Форма могла измениться при перегенерации этажа — пересобираем иконку.
	if existing.size() != shape_blocks.size():
		_free_room_blocks(pos)
		existing = []
		for i in range(shape_blocks.size()):
			var block := ColorRect.new()
			block.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_room_layer.add_child(block)
			existing.append(block)
		_block_cells[pos] = existing
	for i in range(shape_blocks.size()):
		var block_pos: Vector2i = shape_blocks[i]
		var block_rect := Rect2(
			rect.position + Vector2(float(block_pos.x), float(block_pos.y)) * unit,
			Vector2(unit, unit)
		)
		var cell: ColorRect = existing[i]
		cell.position = block_rect.position
		cell.size = block_rect.size
		cell.color = color
	if not existing.is_empty():
		_room_cells[pos] = existing[0]
	else:
		_room_cells.erase(pos)

func _update_borders(current_pos: Vector2i, unit: float) -> void:
	for cell in _border_cells:
		if is_instance_valid(cell):
			cell.queue_free()
	_border_cells.clear()
	_border_rect = null
	if not _icon_rects.has(current_pos):
		return
	var rect: Rect2 = _icon_rects[current_pos]
	var room_data = MapGenerator.rooms.get(current_pos, {})
	var shape_blocks: Array = RoomShape.blocks(room_data)
	for value in shape_blocks:
		var block: Vector2i = value
		var border := ColorRect.new()
		border.name = "CurrentRoomBorder"
		border.color = COLOR_BORDER
		border.mouse_filter = Control.MOUSE_FILTER_IGNORE
		border.position = rect.position + Vector2(float(block.x), float(block.y)) * unit - Vector2(border_width, border_width)
		border.size = Vector2(unit, unit) + Vector2(border_width * 2.0, border_width * 2.0)
		_border_layer.add_child(border)
		_border_cells.append(border)
		if _border_rect == null:
			_border_rect = border

func _update_connection(key: String, from_point: Vector2, to_point: Vector2, color: Color) -> void:
	var line: Line2D = _connections.get(key, null)
	if line == null or not is_instance_valid(line):
		line = Line2D.new()
		line.name = "Connection"
		line.width = CONNECTION_WIDTH
		line.antialiased = false
		_connection_layer.add_child(line)
		_connections[key] = line
	line.default_color = color
	line.points = PackedVector2Array([from_point, to_point])

func _connection_color(visited: bool) -> Color:
	var color := COLOR_CONNECTION if visited else COLOR_HIDDEN
	color.a = 0.75 if visited else 0.45
	return color

func _remove_stale_rooms(visible_set: Dictionary) -> void:
	for pos in _room_cells.keys():
		if visible_set.has(pos):
			continue
		_free_room_blocks(pos)
		_room_cells.erase(pos)
		_icon_rects.erase(pos)

func _free_room_blocks(pos: Vector2i) -> void:
	var existing: Array = _block_cells.get(pos, [])
	for cell in existing:
		if is_instance_valid(cell):
			cell.queue_free()
	_block_cells.erase(pos)

func _remove_stale_connections(active: Dictionary) -> void:
	for key in _connections.keys():
		if active.has(key):
			continue
		var line = _connections[key]
		if is_instance_valid(line):
			line.queue_free()
		_connections.erase(key)

static func _direction_vector(direction: String) -> Vector2i:
	match direction:
		"up":
			return Vector2i.UP
		"down":
			return Vector2i.DOWN
		"left":
			return Vector2i.LEFT
		"right":
			return Vector2i.RIGHT
	return Vector2i.ZERO

static func _opposite_direction(direction: String) -> String:
	match direction:
		"up":
			return "down"
		"down":
			return "up"
		"left":
			return "right"
		"right":
			return "left"
	return ""

func _update_static_layers() -> void:
	_bg_rect.position = Vector2.ZERO
	_bg_rect.size = MAP_SIZE
	_frame_rect.position = -Vector2(frame_width, frame_width)
	_frame_rect.size = MAP_SIZE + Vector2(frame_width * 2.0, frame_width * 2.0)
	# Рамка позади фона, фон позади связей и комнат.
	move_child(_frame_rect, 0)
	move_child(_bg_rect, 1)
	move_child(_connection_layer, 2)
	move_child(_border_layer, 3)
	move_child(_room_layer, 4)
	if _difficulty_label and is_instance_valid(_difficulty_label):
		move_child(_difficulty_label, get_child_count() - 1)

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
