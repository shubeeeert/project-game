extends RefCounted

## Выбор клеток для врагов/ловушек по обученной политике размещения.
##
## Модель `enemy` оценивает каждую доступную клетку (уже отфильтрованную
## по безопасности зоны входа и достижимости), после чего выбор идёт
## детерминированно: score + небольшое возмущение из переданного RNG.
## Интерфейс совместим с CellPicker.pick(), поэтому EntityPlacer не знает,
## обычный это выбор или ИИ.

const Types = preload("res://scripts/generation/core/generation_types.gd")
const Runtime = preload("res://scripts/generation/ai/ai_model_runtime.gd")
const CellPicker = preload("res://scripts/generation/entities/cell_picker.gd")

# Порядок совпадает с индексами обученной модели: START=0, NORMAL=1,
# TREASURE=2, BOSS=3, SHOP=4.
const ROOM_TYPES: Array = Types.ROOM_TYPES

var _cells: Array = []
var evaluations := 0
var _scores: Dictionary = {}
var _width: int = Types.WIDTH
var _height: int = Types.HEIGHT

static func build(room: Dictionary, safe: Dictionary, reachable: Variant, allowed_tiles: Array, rng: RefCounted, difficulty: float) -> RefCounted:
	var picker = CellPicker.build(room, safe, reachable, allowed_tiles, null)
	var ai = load("res://scripts/generation/ai/ai_cell_picker.gd").new()
	ai._width = picker._width
	ai._height = picker._height
	if not Runtime.is_available() or Runtime.output_size("enemy") != 1 or Runtime.input_size("enemy") != 8:
		ai._cells = (picker._cells as Array).duplicate()
		if rng != null:
			rng.shuffle(ai._cells)
		return ai
	# Признаки комнаты вычисляются один раз, а не для каждой клетки:
	# это hottest path генерации врагов.
	var grid: Array = room.get("interior", {}).get("tiles", [])
	var type_index: int = ROOM_TYPES.find(String(room.get("type", "NORMAL")))
	if type_index < 0:
		type_index = 1
	var doors: Array = room.get("doors", [])
	var width: int = picker._width
	var height: int = picker._height
	var entrances: Array[Vector4i] = []
	for door in doors:
		# Расстояние до прямоугольника совпадает с минимумом манхэттенских
		# расстояний до его клеток. Неполные проёмы считаем по клеткам.
		var cells := Types.door_inner_cells_for(room, String(door.get("side", "")))
		if cells.is_empty():
			continue
		var left := width
		var top := height
		var right := -1
		var bottom := -1
		for c in cells:
			left = mini(left,c.x)
			right = maxi(right,c.x)
			top = mini(top,c.y)
			bottom = maxi(bottom,c.y)
		if (right - left + 1) * (bottom - top + 1) == cells.size():
			entrances.append(Vector4i(left,top,right,bottom))
		else:
			for c in cells:
				entrances.append(Vector4i(c.x,c.y,c.x,c.y))

	# Признаки enemy_features. Один буфер на комнату, в том числе для
	# большой арены. Шум от RNG добавляем после фактического прогноза.
	var features := PackedFloat32Array()
	features.resize(8)
	features[0] = type_index / 10.0
	features[1] = clampf(difficulty / 3.0, 0.0, 1.0)
	features[4] = doors.size() / 4.0
	var max_x := float(maxi(width - 1, 1))
	var max_y := float(maxi(height - 1, 1))
	# Вклад препятствий в окрестности 3×3. Каждую стену/ловушку учитываем
	# один раз на сетку вместо повторного обхода соседей у каждой кандидатуры.
	var density := PackedByteArray()
	density.resize(width*height)
	for row_index in height:
		var row: Array = grid[row_index]
		for column in row.size():
			var tile := int(row[column])
			if tile != Types.TILE_OBSTACLE and tile != Types.TILE_SPIKE and tile != Types.TILE_PIT:
				continue
			for ny in range(maxi(0,row_index-1),mini(height,row_index+2)):
				var offset := ny*width
				for nx in range(maxi(0,column-1),mini(width,column+2)):
					density[offset+nx] += 1
	var scored: Array[Vector2] = []
	for index in picker._cells:
		var cell_index: int = index
		var x := cell_index % width
		var y := cell_index / width
		features[2] = x / max_x
		features[3] = y / max_y
		var nearest := 12
		for e in entrances:
			var dx := maxi(0, maxi(e.x-x, x-e.z))
			var dy := maxi(0, maxi(e.y-y, y-e.w))
			nearest = mini(nearest, dx + dy)
		features[5] = nearest / 12.0
		features[6] = _tile_class(int(grid[y][x])) / 4.0
		features[7] = density[cell_index] / 9.0
		var score := Runtime.forward_enemy_score(features)
		if rng != null:
			score += rng.next_float() * 0.08
		scored.append(Vector2(-score, cell_index))
	# Сортировка встроенного типа по убыванию оценки, при равенстве по номеру клетки.
	scored.sort()
	var ranked: Array = []
	var scores: Dictionary = {}
	for entry in scored:
		var idx := int(entry.y)
		ranked.append(idx)
		scores[idx] = -entry.x
	ai.evaluations = ranked.size()
	ai._cells = ranked
	ai._scores = scores
	return ai

func pick(_rng: RefCounted, occupied: Dictionary, min_distance: int = 2) -> Dictionary:
	# Ранжируем только безопасные достижимые клетки. После каждой выдачи
	# к прогнозу добавляем небольшой бонус за свободное пространство.
	# При тесной раскладке сохраняем максимально возможную дистанцию.
	var best := -1
	var best_value := -INF
	var best_spacing := -1
	var scanned := 0
	var used: Array[Vector2i] = []
	for key in occupied:
		var other := Types.key_index(key)
		if other >= 0:
			used.append(Vector2i(other % _width, other / _width))
	for i in _cells.size():
		var idx := int(_cells[i])
		if occupied.has(idx):
			continue
		var cell := Vector2i(idx % _width, idx / _width)
		var gap := 5
		var aligned := 0
		for other in used:
			var d := (cell - other).abs()
			gap = mini(gap, maxi(d.x,d.y))
			if d.x == 0 or d.y == 0:
				aligned += 1
		var spacing := mini(min_distance, gap)
		var score := float(_scores.get(idx, 0.0)) + 0.045 * gap - 0.035 * aligned
		if spacing > best_spacing or (spacing == best_spacing and score > best_value):
			best = i
			best_value = score
			best_spacing = spacing
		# В больших комнатах сравниваем максимум 12 подходящих кандидатов.
		if gap >= min_distance:
			scanned += 1
			if scanned == 12 or occupied.is_empty():
				break
	if best < 0:
		return {}
	var chosen := int(_cells[best])
	_cells.remove_at(best)
	return _cell_from_index(chosen)

func remaining() -> int:
	return _cells.size()

func _cell_from_index(index: int) -> Dictionary:
	return Types.cell(index % _width, int(index / float(_width)))

static func _tile_class(tile: int) -> int:
	match tile:
		Types.TILE_FLOOR:
			return 1
		Types.TILE_OBSTACLE:
			return 2
		Types.TILE_SPIKE, Types.TILE_PIT:
			return 3
		Types.TILE_ITEM_PEDESTAL:
			return 4
		_:
			return 0
