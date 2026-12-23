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
## TAB увеличивает карту и все её элементы вдвое, не меняя положение угла.
const EXPANDED_SCALE: float = 2.0
const RIGHT_MARGIN: float = 12.0
const TOP_MARGIN: float = 10.0
const DIFFICULTY_GAP: float = 4.0
const DIFFICULTY_HEIGHT: float = 24.0

## Размер одного блока формы на миникарте. 0.44 шага сетки оставляет
## big/L-комнате (2x2 блока) место внутри своей клетки, нормальная комната
## (1x1) выглядит заметно меньше — размеры на карте соответствуют форме.
const SHAPE_UNIT_RATIO: float = 0.44
const CONNECTION_WIDTH: float = 3.0

# ⭐ ЦВЕТА
const COLOR_CURRENT: Color = Color(1.0, 1.0, 1.0, 1.0)
const COLOR_VISITED: Color = Color(0.7, 0.7, 0.7, 1.0)
const COLOR_HIDDEN: Color = Color("575173")
const COLOR_BOSS: Color = Color(0.9, 0.2, 0.2, 1.0)
const COLOR_START: Color = Color(0.35, 0.8, 0.45, 1.0)
const COLOR_TREASURE: Color = Color(0.95, 0.78, 0.25, 1.0)
const COLOR_SHOP: Color = Color(0.35, 0.6, 1.0, 1.0)
const COLOR_BORDER: Color = Color(1.0, 1.0, 1.0, 0.9)
## Полупрозрачная подложка лишь слегка затемняет мир (25%), поэтому комнаты
## и связи остаются читаемыми поверх происходящего.
const COLOR_BACKGROUND: Color = Color("100c23e5")
const COLOR_FRAME: Color = Color("67588a")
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
var _frame_rect: Panel = null
var _frame_style: StyleBoxFlat = null
var _connection_layer: Node2D = null
var _border_layer: Control = null
var _room_layer: Control = null
var _displayed_difficulty := -1
var _difficulty_label: Label = null
var _boss_arrow: Polygon2D = null
var _effective_cell_size: float = 24.0
var _markers := Control.new()
var _expanded: bool = false

func _ready() -> void:
	# Карта живёт в правом верхнем углу и не должна перехватывать клики мыши.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = MAP_SIZE

	_create_static_layers()
	RoomManager.room_changed.connect(_on_room_changed)
	if not GameManager.difficulty_changed.is_connected(_on_difficulty_changed):
		GameManager.difficulty_changed.connect(_on_difficulty_changed)
	_create_difficulty_label()
	_layout_map()
	if not get_viewport().size_changed.is_connected(_on_viewport_resized):
		get_viewport().size_changed.connect(_on_viewport_resized)
	_rebuild_map()
	_on_difficulty_changed(GameManager.get_difficulty())

	_markers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_markers.draw.connect(_mark_rooms)
	add_child(_markers)
	var mixer := get_node_or_null("/root/SoundManager")
	if mixer:
		mixer.motion_changed.connect(_pulse)
		_pulse(mixer.reduce_motion)

## TAB разворачивает карту и все её элементы вдвое. Угол и правый край
## остаются на месте, поэтому карта не уезжает за границу экрана.
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_minimap"):
		toggle_expanded()
		get_viewport().set_input_as_handled()

func is_expanded() -> bool:
	return _expanded

func toggle_expanded() -> void:
	_expanded = not _expanded
	_markers.queue_redraw()
	_layout_map()

func _on_viewport_resized() -> void:
	_layout_map()

func _layout_map() -> void:
	var viewport_size := get_viewport_rect().size
	var factor := scale_for_viewport(viewport_size, _expanded)
	# Масштабируем вокруг правого верхнего угла: правый край и верх карты
	# остаются на месте, а увеличение идёт влево и вниз.
	pivot_offset = Vector2(MAP_SIZE.x, 0.0)
	scale = Vector2(factor, factor)
	position = layout_position(viewport_size, _expanded)
	_update_difficulty_label_position()

## Высота карты с подписью сложности на экране. Сама карта масштабируется
## на TAB, а подпись под ней остаётся обычного размера.
static func content_height_for(factor: float) -> float:
	return MAP_SIZE.y * maxf(factor, 0.0) + DIFFICULTY_GAP + DIFFICULTY_HEIGHT

## На обычном экране TAB даёт ровно 2x. Если окно настолько маленькое, что
## увеличенная карта не помещается, коэффициент уменьшается до вписывания.
static func scale_for_viewport(viewport_size: Vector2, expanded: bool) -> float:
	if not expanded:
		return 1.0
	var content_height := content_height_for(EXPANDED_SCALE)
	var available_width := maxf(MAP_SIZE.x, viewport_size.x - RIGHT_MARGIN * 2.0)
	var available_height := maxf(content_height, viewport_size.y - TOP_MARGIN * 2.0)
	var by_width := available_width / MAP_SIZE.x
	var by_height := (available_height - DIFFICULTY_GAP - DIFFICULTY_HEIGHT) / MAP_SIZE.y
	return clampf(minf(EXPANDED_SCALE, minf(by_width, by_height)), 1.0, EXPANDED_SCALE)

## Позиция карты в координатах экрана. Pivot стоит в правом верхнем углу,
## поэтому позиция задаёт правый край: при любом масштабе он остаётся внутри
## экрана на расстоянии RIGHT_MARGIN.
static func layout_position(viewport_size: Vector2, expanded: bool) -> Vector2:
	var factor := scale_for_viewport(viewport_size, expanded)
	var visual_width := MAP_SIZE.x * factor
	var content_height := content_height_for(factor)
	var top := TOP_MARGIN
	if top + content_height > viewport_size.y - TOP_MARGIN:
		top = maxf(TOP_MARGIN, viewport_size.y - TOP_MARGIN - content_height)
	var right := viewport_size.x - RIGHT_MARGIN
	if right - visual_width < RIGHT_MARGIN:
		right = RIGHT_MARGIN + visual_width
	return Vector2(right - MAP_SIZE.x, top)

## Прямоугольник, который карта занимает на экране с учётом масштаба.
## Учитывает подпись сложности под картой и pivot в правом верхнем углу.
func visual_rect() -> Rect2:
	var factor := scale.x
	var left := position.x + MAP_SIZE.x * (1.0 - factor)
	return Rect2(
		Vector2(left, position.y),
		Vector2(MAP_SIZE.x * factor, content_height_for(factor))
	)

func _create_static_layers() -> void:
	# Рамка — только контур. Заливка на весь прямоугольник была бы непрозрачной
	# и скрывала мир под полупрозрачным фоном карты.
	_frame_rect = Panel.new()
	_frame_rect.name = "Frame"
	_frame_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame_style = StyleBoxFlat.new()
	_frame_style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	_frame_style.draw_center = false
	_frame_style.border_color = COLOR_FRAME
	_frame_rect.add_theme_stylebox_override("panel", _frame_style)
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
	_difficulty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_difficulty_label.add_theme_font_size_override("font_size", 11)
	_difficulty_label.add_theme_color_override("font_color", Color(0.76, 0.96, 1.0, 0.96))
	_difficulty_label.add_theme_color_override("font_outline_color", Color(0.01, 0.03, 0.06, 1.0))
	_difficulty_label.add_theme_constant_override("outline_size", 3)
	_difficulty_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_difficulty_label.add_theme_constant_override("shadow_offset_x", 1)
	_difficulty_label.add_theme_constant_override("shadow_offset_y", 1)
	_difficulty_label.text = "Сложность: 0.0"
	add_child(_difficulty_label)

func _on_difficulty_changed(value: float) -> void:
	if is_instance_valid(_difficulty_label):
		var tenth := roundi(value*10.0)
		if _displayed_difficulty == tenth:
			return
		_displayed_difficulty = tenth
		_difficulty_label.text = "Сложность: %.1f" % maxf(0.0,value)

## Подпись живёт внутри масштабируемой карты, поэтому компенсируем масштаб
## родителя обратным: шрифт и высота строки остаются обычными при любом TAB.
func _update_difficulty_label_position() -> void:
	if not (_difficulty_label and is_instance_valid(_difficulty_label)):
		return
	var factor := maxf(scale.x, 0.001)
	_difficulty_label.scale = Vector2(1.0 / factor, 1.0 / factor)
	_difficulty_label.position = Vector2(0.0, MAP_SIZE.y + DIFFICULTY_GAP / factor)
	# Ширина равна карте на экране: локальный размер умножится на 1/factor,
	# а затем на масштаб родителя.
	_difficulty_label.size = Vector2(MAP_SIZE.x * factor, DIFFICULTY_HEIGHT)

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
	_markers.queue_redraw()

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
	var border_px := maxi(1, int(round(frame_width)))
	_frame_style.border_width_left = border_px
	_frame_style.border_width_top = border_px
	_frame_style.border_width_right = border_px
	_frame_style.border_width_bottom = border_px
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

var _breathe: Tween

func _pulse(quiet: bool) -> void:
	if _breathe:
		_breathe.kill()
	_border_layer.modulate = Color.WHITE
	if not quiet:
		_breathe = _border_layer.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		_breathe.tween_property(_border_layer,"modulate",Color("40ffcf80"),.62)
		_breathe.tween_property(_border_layer,"modulate",Color.WHITE,.62)

func _mark_rooms() -> void:
	for pos in _icon_rects:
		var data: Dictionary = MapGenerator.rooms.get(pos,{})
		if data.is_empty():
			continue
		var domain := String(data.get("domain_type",""))
		var at: Vector2 = _icon_rects[pos].get_center()
		var icon: Texture2D
		if domain == "BOSS":
			icon = preload("res://sprites/abyss/frames/skull.png")
		elif data.get("visited",false):
			if domain == "TREASURE":
				icon = preload("res://sprites/abyss/frames/chest.png")
			elif domain == "SHOP":
				icon = preload("res://sprites/abyss/frames/coin.png")
			elif data.get("rest",false):
				icon = preload("res://sprites/abyss/frames/heart.png")
		if icon:
			_markers.draw_texture_rect(icon,Rect2(at-Vector2(7,7),Vector2(14,14)),false)
