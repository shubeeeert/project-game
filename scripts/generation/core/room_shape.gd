extends RefCounted

## Геометрия комнаты из блоков 13x7. Блоки — это нормальные комнаты,
## которые могут сливаться в большие фигуры:
##   normal — один блок;
##   big    — 2x2 блока;
##   long   — 2x1 или 1x2 блока;
##   l      — три блока уголком (4 ориентации).
##
## Модуль не зависит от других скриптов генерации: только чистая геометрия.
## Домен всегда описывается прямоугольной сеткой (ширина/высота кратны
## размеру блока), а клетки вне занятых блоков считаются стеной/пустотой.

const BLOCK_WIDTH: int = 13
const BLOCK_HEIGHT: int = 7
const BASE_PLAYABLE: int = (BLOCK_WIDTH - 2) * (BLOCK_HEIGHT - 2)  # 55

const SHAPE_NORMAL := "normal"
const SHAPE_BIG := "big"
const SHAPE_LONG := "long"
const SHAPE_L := "l"

const SHAPE_CLASS_COUNT: int = 8

static var _cache: Dictionary = {}

## 8 классов обученной shape-модели.
## 0 normal, 1 big, 2 long-h, 3 long-v, 4..7 L (какой угол отсутствует).
static func from_class(class_index: int) -> Dictionary:
	match clampi(class_index, 0, SHAPE_CLASS_COUNT - 1):
		0:
			return {"shape": SHAPE_NORMAL, "orientation": 0}
		1:
			return {"shape": SHAPE_BIG, "orientation": 0}
		2:
			return {"shape": SHAPE_LONG, "orientation": 0}
		3:
			return {"shape": SHAPE_LONG, "orientation": 1}
		_:
			return {"shape": SHAPE_L, "orientation": clampi(class_index - 4, 0, 3)}

static func class_of(shape: String, orientation: int) -> int:
	match shape:
		SHAPE_BIG:
			return 1
		SHAPE_LONG:
			return 2 if int(orientation) == 0 else 3
		SHAPE_L:
			return 4 + clampi(int(orientation), 0, 3)
		_:
			return 0

static func blocks_for(shape: String, orientation: int) -> Array:
	match shape:
		SHAPE_BIG:
			return [_cell(0, 0), _cell(1, 0), _cell(0, 1), _cell(1, 1)]
		SHAPE_LONG:
			if int(orientation) == 0:
				return [_cell(0, 0), _cell(1, 0)]
			return [_cell(0, 0), _cell(0, 1)]
		SHAPE_L:
			match clampi(int(orientation), 0, 3):
				1:
					return [_cell(0, 0), _cell(1, 0), _cell(1, 1)]
				2:
					return [_cell(0, 0), _cell(0, 1), _cell(1, 1)]
				3:
					return [_cell(1, 0), _cell(0, 1), _cell(1, 1)]
				_:
					return [_cell(0, 0), _cell(1, 0), _cell(0, 1)]
		_:
			return [_cell(0, 0)]

static func _cell(x: int, y: int) -> Dictionary:
	return {"x": x, "y": y}

## Разбор компактного описания комнаты. Результат кэшируется по id+форме:
## is_wall вызывается на каждую клетку интерьера, парсить блоки каждый раз дорого.
static func descriptor(room: Dictionary) -> Dictionary:
	var shape := String(room.get("shape", SHAPE_NORMAL))
	if shape == "":
		shape = SHAPE_NORMAL
	var orientation := int(room.get("orientation", 0))
	var raw_blocks: Variant = room.get("shape_blocks", [])
	if not (raw_blocks is Array) or (raw_blocks as Array).is_empty():
		raw_blocks = blocks_for(shape, orientation)
	# Ключ кэша — целое число из класса формы, ориентации и координат всех
	# блоков. Строковая сборка ключа на каждый вызов is_wall заметно дороже
	# самого поиска; при этом координаты блоков по-прежнему входят в ключ,
	# поэтому разные формы не могут переиспользовать чужую геометрию.
	var key: Variant = _geometry_key(shape, orientation, raw_blocks)
	var cached: Variant = _cache.get(key, null)
	if cached is Dictionary:
		return cached

	var blocks: Array = []
	var occupied: Dictionary = {}
	var max_x := 0
	var max_y := 0
	for value in raw_blocks:
		var c := _cell_from(value)
		var bx := int(c.x)
		var by := int(c.y)
		if bx < 0 or by < 0:
			continue
		var block_key := "%d:%d" % [bx, by]
		if occupied.has(block_key):
			continue
		occupied[block_key] = true
		blocks.append(Vector2i(bx, by))
		max_x = maxi(max_x, bx)
		max_y = maxi(max_y, by)
	if blocks.is_empty():
		blocks.append(Vector2i.ZERO)
		occupied["0:0"] = true
		max_x = 0
		max_y = 0
	blocks.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y == b.y:
			return a.x < b.x
		return a.y < b.y
	)

	var cols := max_x + 1
	var rows := max_y + 1
	var width := cols * BLOCK_WIDTH
	var height := rows * BLOCK_HEIGHT
	var playable := 0
	var wall_mask := PackedByteArray()
	wall_mask.resize(width * height)
	wall_mask.fill(0)
	var inside_mask := PackedByteArray()
	inside_mask.resize(width * height)
	inside_mask.fill(0)
	for y in range(height):
		for x in range(width):
			var index := y * width + x
			if not _is_wall_in(cols, rows, occupied, x, y):
				playable += 1
			else:
				wall_mask[index] = 1
			if occupied.has("%d:%d" % [x / BLOCK_WIDTH, y / BLOCK_HEIGHT]):
				inside_mask[index] = 1
	var result := {
		"shape": shape,
		"orientation": orientation,
		"blocks": blocks,
		"occupied": occupied,
		"block_cols": cols,
		"block_rows": rows,
		"width": width,
		"height": height,
		"playable": playable,
		"wall_mask": wall_mask,
		"inside_mask": inside_mask,
		# Дверная геометрия зависит только от формы: считаем её один раз на
		# комнату, а не на каждый вызов из генератора/валидаторов.
		"door_cells": {},
		"door_inner": {}
	}
	_cache[key] = result
	if _cache.size() > 4096:
		_cache.clear()
		_cache[key] = result
	return result

## Упаковка геометрии в целый ключ: класс формы (3 бита), ориентация (2 бита)
## и до четырёх блоков по 12 бит (6 бит на координату). Для выходящих за эти
## рамки случаев используется строковый ключ — он корректен, но медленнее.
static func _geometry_key(shape: String, orientation: int, raw_blocks: Array) -> Variant:
	var key: int = class_of(shape, orientation) | ((int(orientation) & 0x3) << 3)
	var shift := 8
	for value in raw_blocks:
		var bx := 0
		var by := 0
		if value is Dictionary:
			bx = int((value as Dictionary).get("x", 0))
			by = int((value as Dictionary).get("y", 0))
		elif value is Vector2i:
			bx = (value as Vector2i).x
			by = (value as Vector2i).y
		if bx < 0 or by < 0 or bx > 63 or by > 63 or shift + 12 > 64:
			var signature := "%s|%d|" % [shape, int(orientation)]
			for raw_value in raw_blocks:
				var raw := _cell_from(raw_value)
				signature += "%d,%d;" % [int(raw.x), int(raw.y)]
			return signature
		key |= ((bx & 0x3F) | ((by & 0x3F) << 6)) << shift
		shift += 12
	return key

static func _cell_from(value: Variant) -> Dictionary:
	if value is Dictionary:
		return {"x": int(value.get("x", 0)), "y": int(value.get("y", 0))}
	if value is Vector2i:
		return {"x": value.x, "y": value.y}
	return {"x": 0, "y": 0}

static func width(room: Dictionary) -> int:
	return int(descriptor(room)["width"])

static func height(room: Dictionary) -> int:
	return int(descriptor(room)["height"])

static func block_cols(room: Dictionary) -> int:
	return int(descriptor(room)["block_cols"])

static func block_rows(room: Dictionary) -> int:
	return int(descriptor(room)["block_rows"])

static func blocks(room: Dictionary) -> Array:
	return (descriptor(room)["blocks"] as Array).duplicate()

static func block_count(room: Dictionary) -> int:
	return (descriptor(room)["blocks"] as Array).size()

static func shape_class(room: Dictionary) -> int:
	var d := descriptor(room)
	return class_of(String(d["shape"]), int(d["orientation"]))

static func area_ratio(room: Dictionary) -> float:
	return maxf(1.0, float(descriptor(room)["playable"]) / float(BASE_PLAYABLE))

static func block_of_cell(room: Dictionary, cell_value: Variant) -> Vector2i:
	var c := _cell_from(cell_value)
	return Vector2i(int(c.x) / BLOCK_WIDTH, int(c.y) / BLOCK_HEIGHT)

static func has_block(room: Dictionary, bx: int, by: int) -> bool:
	var d := descriptor(room)
	return (d["occupied"] as Dictionary).has("%d:%d" % [bx, by])

static func is_inside(room: Dictionary, cell_value: Variant) -> bool:
	var c := _cell_from(cell_value)
	var x := int(c.x)
	var y := int(c.y)
	var d := descriptor(room)
	if x < 0 or y < 0 or x >= int(d["width"]) or y >= int(d["height"]):
		return false
	return int((d["inside_mask"] as PackedByteArray)[y * int(d["width"]) + x]) != 0

static func is_wall(room: Dictionary, cell_value: Variant) -> bool:
	var c := _cell_from(cell_value)
	var d := descriptor(room)
	var x := int(c.x)
	var y := int(c.y)
	if x < 0 or y < 0 or x >= int(d["width"]) or y >= int(d["height"]):
		return true
	return int((d["wall_mask"] as PackedByteArray)[y * int(d["width"]) + x]) != 0

static func _is_wall_in(cols: int, rows: int, occupied: Dictionary, x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= cols * BLOCK_WIDTH or y >= rows * BLOCK_HEIGHT:
		return true
	var bx := x / BLOCK_WIDTH
	var by := y / BLOCK_HEIGHT
	if not occupied.has("%d:%d" % [bx, by]):
		return true
	var lx := x % BLOCK_WIDTH
	var ly := y % BLOCK_HEIGHT
	if lx == 0 and not occupied.has("%d:%d" % [bx - 1, by]):
		return true
	if lx == BLOCK_WIDTH - 1 and not occupied.has("%d:%d" % [bx + 1, by]):
		return true
	if ly == 0 and not occupied.has("%d:%d" % [bx, by - 1]):
		return true
	if ly == BLOCK_HEIGHT - 1 and not occupied.has("%d:%d" % [bx, by + 1]):
		return true
	return false

static func cell_index(room: Dictionary, cell_value: Variant) -> int:
	var c := _cell_from(cell_value)
	return int(c.y) * width(room) + int(c.x)

static func cell_from_index(room: Dictionary, index: int) -> Dictionary:
	var w := width(room)
	return _cell(index % w, int(index / float(w)))

## Клетки внешней границы на указанной стороне. Для L-формы сторона может
## занимать только часть ребра прямоугольника — дверь ставится на занятую часть.
static func border_cells_on_side(room: Dictionary, side: String) -> Array:
	var d := descriptor(room)
	var w := int(d["width"])
	var h := int(d["height"])
	var inside_mask: PackedByteArray = d["inside_mask"]
	var cells: Array = []
	match side:
		"north":
			for x in range(w):
				if int(inside_mask[x]) != 0:
					cells.append(_cell(x, 0))
		"south":
			var row_offset := (h - 1) * w
			for x in range(w):
				if int(inside_mask[row_offset + x]) != 0:
					cells.append(_cell(x, h - 1))
		"west":
			for y in range(h):
				if int(inside_mask[y * w]) != 0:
					cells.append(_cell(0, y))
		"east":
			for y in range(h):
				if int(inside_mask[y * w + w - 1]) != 0:
					cells.append(_cell(w - 1, y))
	return cells

static func door_cell(room: Dictionary, side: String) -> Dictionary:
	var cache: Dictionary = descriptor(room)["door_cells"]
	var cached: Variant = cache.get(side, null)
	if cached is Dictionary:
		return cached
	var candidates := border_cells_on_side(room, side)
	var result := _cell(0, 0)
	if not candidates.is_empty():
		# Для north/south список отсортирован по x, для west/east — по y.
		result = candidates[candidates.size() / 2]
	cache[side] = result
	return result

static func door_inner_cells(room: Dictionary, side: String) -> Array:
	var d := descriptor(room)
	var cache: Dictionary = d["door_inner"]
	var cached: Variant = cache.get(side, null)
	if cached is Array:
		return cached
	var door := door_cell(room, side)
	var dx := int(door.get("x", 0))
	var dy := int(door.get("y", 0))
	var result: Array = []
	var h := int(d["height"])
	var w := int(d["width"])
	var inside_mask: PackedByteArray = d["inside_mask"]
	match side:
		"north":
			for y in [1, 2]:
				var row_offset: int = int(y) * w
				for x in range(dx - 1, dx + 2):
					if x >= 0 and x < w and int(inside_mask[row_offset + x]) != 0:
						result.append(_cell(x, y))
		"south":
			for y in [h - 2, h - 3]:
				var row_offset: int = int(y) * w
				for x in range(dx - 1, dx + 2):
					if x >= 0 and x < w and int(inside_mask[row_offset + x]) != 0:
						result.append(_cell(x, y))
		"west":
			for x in [1, 2]:
				for y in range(dy - 1, dy + 2):
					if y >= 0 and y < h and int(inside_mask[y * w + x]) != 0:
						result.append(_cell(x, y))
		"east":
			for x in [w - 2, w - 3]:
				for y in range(dy - 1, dy + 2):
					if y >= 0 and y < h and int(inside_mask[y * w + x]) != 0:
						result.append(_cell(x, y))
	cache[side] = result
	return result

static func entrance_cells(room: Dictionary, sides: Array) -> Array:
	var result: Array = []
	for side in sides:
		var inner := door_inner_cells(room, String(side))
		if not inner.is_empty():
			result.append(inner[0])
	return result

static func door_mask(room: Dictionary) -> int:
	var mask := 0
	for door in room.get("doors", []):
		match String(door.get("side", "")):
			"north":
				mask |= 1
			"south":
				mask |= 2
			"west":
				mask |= 4
			"east":
				mask |= 8
	return mask

static func door_cell_from_data(door: Dictionary, room: Dictionary) -> Dictionary:
	var raw: Variant = door.get("cell", null)
	if raw is Dictionary and not (raw as Dictionary).is_empty():
		return _cell_from(raw)
	return door_cell(room, String(door.get("side", "")))

## Размер игровой сетки комнаты: доменная сетка плюс рамка в одну клетку.
static func game_size(room: Dictionary) -> Vector2i:
	return Vector2i(width(room) + 2, height(room) + 2)

## Занята ли клетка игровой сетки телом комнаты. Игровая рамка в одну клетку
## и блоки, которых нет в форме, считаются пустотой/стеной.
static func game_cell_is_floor(room: Dictionary, cell_value: Variant) -> bool:
	var c := _cell_from(cell_value)
	var size := game_size(room)
	var gx := int(c.x)
	var gy := int(c.y)
	if gx < 1 or gy < 1 or gx >= size.x - 1 or gy >= size.y - 1:
		return false
	return not is_wall(room, _cell(gx - 1, gy - 1))

## Рабочая область комнаты в координатах игровой сетки: клетки формы плюс
## один ряд клеток вокруг неё (как отступ у обычной комнаты). Всё остальное
## считается пустотой/сплошной стеной.
static func workspace_cells(room: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	var floor_cells: Dictionary = {}
	var w := width(room)
	var h := height(room)
	for y in range(h):
		for x in range(w):
			var cell_value := _cell(x, y)
			if is_wall(room, cell_value):
				continue
			floor_cells["%d:%d" % [x + 1, y + 1]] = true
	for key in floor_cells:
		var parts := String(key).split(":")
		var gx := int(parts[0])
		var gy := int(parts[1])
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var nx := gx + dx
				var ny := gy + dy
				if nx < 0 or ny < 0 or nx >= w + 2 or ny >= h + 2:
					continue
				result["%d:%d" % [nx, ny]] = true
	return result
