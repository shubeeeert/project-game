extends "res://scripts/generation/interior/interior_generator.gd"

## Базовый детерминированный генератор интерьера для комнат любой формы.
##
## Обычные специальные комнаты (START/BOSS/SHOP/TREASURE) остаются на старой
## планировке 13x7. Для NORMAL-комнат (включая big/long/L) блоки 13x7
## собираются в общую сетку, а препятствия расставляются логическим пассом
## ObstacleLayout по целевым классам плотности.
##
## Учитель используется офлайн при экспорте обучающей выборки и как fallback
## для ИИ-генератора. Все решения детерминированы переданным RNG.

const RoomShape = preload("res://scripts/generation/core/room_shape.gd")
const ObstacleLayout = preload("res://scripts/generation/interior/obstacle_layout.gd")

func algorithm_id() -> String:
	return "teacher_interior"

func generate(input: Dictionary) -> Dictionary:
	var room: Dictionary = input.get("room", {})
	var template: RefCounted = input.get("template")
	var rng: RefCounted = input.get("rng")
	if room.is_empty() or template == null:
		return room
	var room_type := String(room.get("type", "NORMAL"))
	var shape := String(RoomShape.descriptor(room)["shape"])
	# Спецкомнаты всегда normal по форме и сохраняют старую ручную планировку.
	if shape == RoomShape.SHAPE_NORMAL and room_type != "NORMAL":
		return super.generate(input)
	return _generate_shaped(room, template, rng, input)

func _generate_shaped(room: Dictionary, template: RefCounted, rng: RefCounted, input: Dictionary) -> Dictionary:
	var desc := RoomShape.descriptor(room)
	var width := int(desc["width"])
	var height := int(desc["height"])
	var grid := _blank_grid(width, height)
	var blocks: Array = desc["blocks"]
	for block in blocks:
		var bx := int(block.x)
		var by := int(block.y)
		_copy_template_block(grid, template.grid, bx, by)
	_open_seams(grid, desc)
	_apply_block_type_layout(grid, room)
	_prepare_shape_doors(grid, room)

	var room_type := String(room.get("type", "NORMAL"))
	var rng_for_layout: RefCounted = rng
	if rng_for_layout == null:
		rng_for_layout = input.get("rng")
	_layout_obstacles(grid, room, input, rng_for_layout)
	room["interior"] = {"tiles": grid, "width": width, "height": height}
	room["template_id"] = String(template.id)

	var metadata := _build_metadata(grid, room, room_type)
	room["zones"] = metadata["zones"]
	room["spawn_points"] = metadata["spawn_points"]
	if room.get("tags", []).is_empty():
		room["tags"] = template.tags.duplicate()
	return room

## Виртуальный шаг раскладки. ИИ-генератор переопределяет его и применяет
## модель плотности вместо детерминированной раскладки учителя.
func _layout_obstacles(grid: Array, room: Dictionary, _input: Dictionary, rng: RefCounted) -> void:
	var block_targets: Array = ObstacleLayout.layout_blocks(room)
	var layout_stats: Dictionary = ObstacleLayout.apply(grid, room, block_targets, rng)
	room["layout_blocks"] = block_targets
	room["layout_algorithm"] = "teacher_layout"
	room["teacher_layout"] = layout_stats

# ============================================================
# СБОРКА БЛОКОВ
# ============================================================
func _blank_grid(width: int, height: int) -> Array:
	var grid: Array = []
	for y in range(height):
		var row: Array = []
		for x in range(width):
			row.append(Types.TILE_WALL)
		grid.append(row)
	return grid

func _copy_template_block(grid: Array, source: Array, bx: int, by: int) -> void:
	var offset_x := bx * RoomShape.BLOCK_WIDTH
	var offset_y := by * RoomShape.BLOCK_HEIGHT
	for y in range(RoomShape.BLOCK_HEIGHT):
		for x in range(RoomShape.BLOCK_WIDTH):
			var tile := Types.TILE_WALL
			if y < source.size() and x < (source[y] as Array).size():
				tile = int(source[y][x])
			# Препятствия шаблона заменяются логической раскладкой блока.
			if tile == Types.TILE_OBSTACLE or tile == Types.TILE_PIT or tile == Types.TILE_SPIKE:
				tile = Types.TILE_FLOOR
			grid[offset_y + y][offset_x + x] = tile

func _open_seams(grid: Array, desc: Dictionary) -> void:
	var occupied: Dictionary = desc["occupied"]
	for block in desc["blocks"]:
		var bx := int(block.x)
		var by := int(block.y)
		var base_x := bx * RoomShape.BLOCK_WIDTH
		var base_y := by * RoomShape.BLOCK_HEIGHT
		# Открываем весь общий шов, включая угловые клетки стыка четырёх
		# блоков. Раньше углы оставались стенами и в центре big-комнаты
		# возникал столб 2x2, который вместе с препятствиями отрезал углы.
		if occupied.has("%d:%d" % [bx + 1, by]):
			var seam_x := base_x + RoomShape.BLOCK_WIDTH - 1
			for y in range(RoomShape.BLOCK_HEIGHT):
				_open_seam_cell(grid, desc, seam_x, base_y + y)
				_open_seam_cell(grid, desc, seam_x + 1, base_y + y)
		if occupied.has("%d:%d" % [bx, by + 1]):
			var seam_y := base_y + RoomShape.BLOCK_HEIGHT - 1
			for x in range(RoomShape.BLOCK_WIDTH):
				_open_seam_cell(grid, desc, base_x + x, seam_y)
				_open_seam_cell(grid, desc, base_x + x, seam_y + 1)

## Клетка шва открывается только если она входит в фигуру комнаты: внешняя
## рамка и пустые квадранты L-формы остаются стенами.
func _open_seam_cell(grid: Array, desc: Dictionary, x: int, y: int) -> void:
	var width := int(desc["width"])
	var height := int(desc["height"])
	if x < 0 or y < 0 or x >= width or y >= height:
		return
	var wall_mask: PackedByteArray = desc["wall_mask"]
	if int(wall_mask[y * width + x]) != 0:
		return
	grid[y][x] = Types.TILE_FLOOR

func _apply_block_type_layout(grid: Array, room: Dictionary) -> void:
	var room_type := String(room.get("type", "NORMAL"))
	var width: int = grid[0].size()
	var height: int = grid.size()
	match room_type:
		"START":
			_clear_tiles(grid, [Types.TILE_OBSTACLE, Types.TILE_SPIKE, Types.TILE_PIT, Types.TILE_ITEM_PEDESTAL])
		"BOSS":
			_clear_tiles(grid, [Types.TILE_OBSTACLE, Types.TILE_SPIKE, Types.TILE_PIT])
			_set_tile(grid, Types.cell(width / 2, height / 2), Types.TILE_FLOOR)
		"SHOP":
			_clear_tiles(grid, [Types.TILE_SPIKE, Types.TILE_PIT])
			_set_tile(grid, Types.cell(width / 4, height / 3), Types.TILE_ITEM_PEDESTAL)
			_set_tile(grid, Types.cell(width * 3 / 4, height / 3), Types.TILE_ITEM_PEDESTAL)
		"TREASURE":
			_clear_tiles(grid, [Types.TILE_OBSTACLE, Types.TILE_SPIKE, Types.TILE_PIT])
			_set_tile(grid, Types.cell(width / 2, height / 2), Types.TILE_ITEM_PEDESTAL)
		_:
			pass

func _clear_tiles(grid: Array, tiles: Array) -> void:
	var lookup: Dictionary = {}
	for tile in tiles:
		lookup[int(tile)] = true
	for y in range(grid.size()):
		var row: Array = grid[y]
		for x in range(row.size()):
			if lookup.has(int(row[x])):
				row[x] = Types.TILE_FLOOR

# ============================================================
# ДВЕРИ
# ============================================================
func _prepare_shape_doors(grid: Array, room: Dictionary) -> void:
	for door in room.get("doors", []):
		var cell_value := RoomShape.door_cell_from_data(door, room)
		var locked := String(door.get("state", "OPEN")) == "LOCKED"
		_set_tile(grid, cell_value, Types.TILE_LOCKED_DOOR if locked else Types.TILE_DOOR)
		for inner in RoomShape.door_inner_cells(room, String(door.get("side", ""))):
			var tile := int(_tile(grid, inner))
			if tile in [Types.TILE_WALL, Types.TILE_OBSTACLE, Types.TILE_PIT, Types.TILE_SPIKE, Types.TILE_ITEM_PEDESTAL, Types.TILE_SPAWN_POINT]:
				_set_tile(grid, inner, Types.TILE_FLOOR)

# ============================================================
# ЗОНЫ И ТОЧКИ СПАВНА
# ============================================================
func _build_metadata(grid: Array, room: Dictionary, room_type: String) -> Dictionary:
	var entrance: Array = []
	var width: int = grid[0].size() if not grid.is_empty() else 0
	var height: int = grid.size()
	var entrance_mask := PackedByteArray()
	if width > 0 and height > 0:
		entrance_mask.resize(width * height)
		entrance_mask.fill(0)
	for door in room.get("doors", []):
		for inner in RoomShape.door_inner_cells(room, String(door.get("side", ""))):
			if int(_tile(grid, inner)) != Types.TILE_WALL:
				var c := Types.cell_from(inner)
				entrance.append(c)
				entrance_mask[int(c.y) * width + int(c.x)] = 1
	var reward: Array = []
	var hazard: Array = []
	var combat: Array = []
	var points: Array = []
	var center := Types.cell(width / 2, height / 2)
	if room_type == "BOSS":
		points.append({"kind": "boss", "cell": center})
	elif room_type == "SHOP":
		points.append({"kind": "npc", "cell": _first_floor_near(grid, center)})
	for y in range(height):
		var row: Array = grid[y]
		for x in range(row.size()):
			var tile := int(row[x])
			var cell_value := Types.cell(x, y)
			if tile == Types.TILE_ITEM_PEDESTAL:
				reward.append(cell_value)
			if tile == Types.TILE_SPIKE or tile == Types.TILE_PIT:
				hazard.append(cell_value)
			if tile == Types.TILE_FLOOR and int(entrance_mask[y * width + x]) == 0:
				combat.append(cell_value)
	if room_type == "NORMAL" and points.is_empty():
		points.append({"kind": "enemy", "cell": _first_floor_near(grid, center)})
	return {
		"zones": {
			"entrance": entrance,
			"combat": combat,
			"reward": reward,
			"hazard": hazard
		},
		"spawn_points": points
	}

func _first_floor_near(grid: Array, cell_value: Dictionary) -> Dictionary:
	var c := Types.cell_from(cell_value)
	if int(_tile(grid, c)) == Types.TILE_FLOOR:
		return c
	var width: int = grid[0].size() if not grid.is_empty() else 0
	var height: int = grid.size()
	for radius in range(1, maxi(width, height)):
		for y in range(int(c.y) - radius, int(c.y) + radius + 1):
			for x in range(int(c.x) - radius, int(c.x) + radius + 1):
				if x < 0 or y < 0 or x >= width or y >= height:
					continue
				if int(grid[y][x]) == Types.TILE_FLOOR:
					return Types.cell(x, y)
	return c

# ============================================================
# УТИЛИТЫ СЕТКИ
# ============================================================
func _tile(grid: Array, cell_value: Variant) -> int:
	var c := Types.cell_from(cell_value)
	if grid.is_empty():
		return Types.TILE_WALL
	var y := int(c.y)
	var x := int(c.x)
	if y < 0 or y >= grid.size():
		return Types.TILE_WALL
	if not (grid[y] is Array) or x < 0 or x >= grid[y].size():
		return Types.TILE_WALL
	return int(grid[y][x])

func _set_tile(grid: Array, cell_value: Variant, tile: int) -> void:
	var c := Types.cell_from(cell_value)
	var y := int(c.y)
	var x := int(c.x)
	if y < 0 or y >= grid.size():
		return
	if not (grid[y] is Array) or x < 0 or x >= grid[y].size():
		return
	grid[y][x] = int(tile)
