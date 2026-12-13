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
var _cursor: int = 0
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
	var entrance_xy: Array = []
	for door in doors:
		# Тренировочные признаки используют все клетки проёма, а не только
		# первую, поэтому runtime должен видеть тот же набор.
		for inner in Types.door_inner_cells_for(room, String(door.get("side", ""))):
			var c: Dictionary = Types.cell_from(inner)
			entrance_xy.append(Vector2i(int(c.x), int(c.y)))
	var scratch := PackedFloat32Array()
	scratch.resize(8)
	var context: Array = [grid, type_index, doors.size(), entrance_xy, scratch, ai._width, ai._height]
	var scored: Array = []
	for index in picker._cells:
		var cell_index: int = int(index)
		var x: int = cell_index % ai._width
		var y: int = int(cell_index / float(ai._width))
		var score: float = _score(context, x, y, difficulty)
		if rng != null:
			score += rng.next_float() * 0.08
		scored.append({"index": cell_index, "score": score})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["score"]) > float(b["score"])
	)
	for entry in scored:
		ai._cells.append(int(entry["index"]))
	return ai

func pick(_rng: RefCounted, occupied: Dictionary, min_distance: int = 2) -> Dictionary:
	# Идём строго по убыванию AI-оценки, НЕ меняя порядок списка swap-pop'ом
	# (раньше _drop() подставлял на место 0 самую худшую клетку из хвоста).
	var fallback: int = -1
	var scan: int = _cursor
	while scan < _cells.size():
		var index: int = int(_cells[scan])
		if occupied.has(index):
			if scan == _cursor:
				_cursor += 1
			scan += 1
			continue
		if _distance_ok(index, occupied, min_distance):
			if scan == _cursor:
				_cursor += 1
			else:
				_cells.remove_at(scan)
			return _cell_from_index(index)
		if fallback < 0:
			fallback = scan
		scan += 1
	if fallback >= 0:
		var chosen: int = int(_cells[fallback])
		if fallback == _cursor:
			_cursor += 1
		else:
			_cells.remove_at(fallback)
		return _cell_from_index(chosen)
	return {}

func remaining() -> int:
	return maxi(0, _cells.size() - _cursor)

func _cell_from_index(index: int) -> Dictionary:
	return Types.cell(index % _width, int(index / float(_width)))

func _distance_ok(index: int, occupied: Dictionary, min_distance: int) -> bool:
	if occupied.is_empty() or min_distance <= 0:
		return true
	var x: int = index % _width
	var y: int = int(index / float(_width))
	for key in occupied:
		var other: int = Types.key_index(key)
		if other < 0:
			continue
		var other_x: int = other % _width
		var other_y: int = int(other / float(_width))
		if maxi(absi(x - other_x), absi(y - other_y)) < min_distance:
			return false
	return true

# ============================================================
# ПРИЗНАКИ МОДЕЛИ (должны совпадать с tools/train_ai_models.py)
# ============================================================
# 8 признаков, должны совпадать с tools/train_ai_models.py :: enemy_features.
static func _score(context: Array, x: int, y: int, difficulty: float) -> float:
	var grid: Array = context[0]
	if grid.is_empty():
		return 0.0
	var width: int = int(context[5])
	var height: int = int(context[6])
	# Переиспользуем один буфер: на этаже до тысячи вызовов score.
	var features: PackedFloat32Array = context[4]
	var fi: int = 0
	features[fi] = float(context[1]) / 10.0; fi += 1
	features[fi] = clampf(difficulty / 3.0, 0.0, 1.0); fi += 1
	features[fi] = float(x) / float(maxi(width - 1, 1)); fi += 1
	features[fi] = float(y) / float(maxi(height - 1, 1)); fi += 1
	features[fi] = float(context[2]) / 4.0; fi += 1
	var best: float = 1.0
	for entrance in context[3]:
		var e: Vector2i = entrance
		best = minf(best, float(absi(x - e.x) + absi(y - e.y)) / 12.0)
	features[fi] = best; fi += 1
	features[fi] = float(_tile_class(int(grid[y][x]))) / 4.0; fi += 1
	var near: int = 0
	for ny in range(maxi(0, y - 1), mini(height, y + 2)):
		var row: Array = grid[ny]
		for nx in range(maxi(0, x - 1), mini(row.size(), x + 2)):
			var tile := int(row[nx])
			# Классы 2 (камень) и 3 (шипы/яма) без вызова _tile_class:
			# соседний цикл выполняется девять раз на каждую клетку.
			if tile == Types.TILE_OBSTACLE or tile == Types.TILE_SPIKE or tile == Types.TILE_PIT:
				near += 1
	features[fi] = float(near) / 9.0
	return Runtime.forward_enemy_score(features)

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
