extends RefCounted

## Логическая расстановка препятствий внутри комнаты любой формы.
##
## Модуль общий для детерминированного учителя и ИИ-генератора интерьера.
## Он получает готовую сетку (пол/стены/двери/пьедесталы), целевые плотности
## по блокам и детерминированный RNG.
##
## Правила:
##   - дверные проёмы, клетки перед ними и пьедесталы не застраиваются;
##   - между входами всегда остаётся свободный коридор (BFS-остов);
##   - препятствия ставятся кластерами, а не одиночными клетками по всей карте;
##   - после расстановки связность проверяется ещё раз: если проход всё же
##     перекрыт, ближайшее препятствие у достижимой области убирается;
##   - класс 0 даёт ноль препятствий, поэтому комнаты без препятствий —
##     нормальный результат, а не ошибка.

const Types = preload("res://scripts/generation/core/generation_types.gd")
const RoomShape = preload("res://scripts/generation/core/room_shape.gd")
const Solver = preload("res://scripts/generation/interior/walkability_solver.gd")

## Сколько препятствий (камней + опасностей) соответствует классу плотности.
const TARGETS_BY_CLASS: Array = [0, 2, 4, 7, 10]

const HAZARD_CHANCE: float = 0.16

## Радиус, на который двери/пьедесталы защищают соседние клетки.
const DOOR_GUARD_RADIUS: int = 1
const PEDESTAL_GUARD_RADIUS: int = 1

static func target_for_class(class_index: int) -> int:
	return int(TARGETS_BY_CLASS[clampi(class_index, 0, TARGETS_BY_CLASS.size() - 1)])

## Обратное отображение: целевое число препятствий -> класс плотности.
static func class_for_target(target: int) -> int:
	var value := maxi(0, target)
	var best := 0
	var best_distance := 99999
	for i in range(TARGETS_BY_CLASS.size()):
		var distance: int = absi(int(TARGETS_BY_CLASS[i]) - value)
		if distance < best_distance:
			best_distance = distance
			best = i
	return best

## Цели по блокам комнаты. Базовый класс берётся из латента комнаты, но у
## многоблочных комнат остальные блоки получают собственные значения из того же
## латента: так в одной комнате могут соседствовать пустой и плотный блок.
static func layout_blocks(room: Dictionary) -> Array:
	var blocks: Array = RoomShape.blocks(room)
	var latent: Array = room.get("layout_latent", [])
	var base_class := clampi(int(room.get("layout_density_class", 2)), 0, 4)
	var result: Array = []
	for i in range(blocks.size()):
		var block: Vector2i = blocks[i]
		var class_index := base_class
		if i > 0 and not latent.is_empty():
			var value := float(latent[(i + 1) % latent.size()])
			class_index = clampi(int(value * 5.0), 0, 4)
		result.append({
			"bx": block.x,
			"by": block.y,
			"class": class_index,
			"target": target_for_class(class_index)
		})
	return result

static func apply(grid: Array, room: Dictionary, block_targets: Array, rng: RefCounted) -> Dictionary:
	## block_targets: [{"bx": int, "by": int, "class": int, "target": int, ...}]
	var stats := {
		"obstacles": 0,
		"hazards": 0,
		"repairs": 0,
		"blocks": []
	}
	if rng == null or grid.is_empty():
		return stats
	var protected := _protected_cells(grid, room)
	var occupied: Dictionary = {}
	for y in range(grid.size()):
		for x in range(grid[y].size()):
			var tile := int(grid[y][x])
			if tile in [Types.TILE_WALL, Types.TILE_OBSTACLE, Types.TILE_PIT, Types.TILE_SPIKE]:
				occupied[_key(x, y)] = true
			elif tile in [Types.TILE_DOOR, Types.TILE_LOCKED_DOOR, Types.TILE_ITEM_PEDESTAL]:
				protected[_key(x, y)] = true

	for block in block_targets:
		var result := _fill_block(grid, room, block, protected, occupied, rng)
		stats["obstacles"] = int(stats["obstacles"]) + int(result["obstacles"])
		stats["hazards"] = int(stats["hazards"]) + int(result["hazards"])
		stats["blocks"].append(result)

	var repairs := _repair_connectivity(grid, room, protected)
	stats["repairs"] = repairs
	_prune_obstacle_kinds(grid, room)
	return stats

static func _theme_index(room: Dictionary) -> int:
	var biome := String(room.get("biome_id", ""))
	if biome == "motherboard":
		return 2
	if biome == "desktop":
		return 3
	if biome == "basement":
		return 1
	var fi := int(room.get("floor_index", 1))
	return ((maxi(1, fi) - 1) % 3) + 1

static func _prune_obstacle_kinds(grid: Array, room: Dictionary) -> void:
	if not room.has("obstacle_kinds") or not (room["obstacle_kinds"] is Dictionary):
		return
	var kinds: Dictionary = room["obstacle_kinds"]
	var to_remove: Array = []
	for key in kinds.keys():
		var parts: PackedStringArray = String(key).split(":")
		if parts.size() != 2:
			to_remove.append(key)
			continue
		var x := int(parts[0])
		var y := int(parts[1])
		if y < 0 or y >= grid.size() or x < 0 or x >= grid[y].size():
			to_remove.append(key)
			continue
		var tile := int(grid[y][x])
		if tile != Types.TILE_OBSTACLE and tile != Types.TILE_SPIKE:
			to_remove.append(key)
	for key in to_remove:
		kinds.erase(key)

# ============================================================
# ОДИН БЛОК
# ============================================================
static func _fill_block(grid: Array, room: Dictionary, block: Dictionary, protected: Dictionary, occupied: Dictionary, rng: RefCounted) -> Dictionary:
	var bx := int(block.get("bx", 0))
	var by := int(block.get("by", 0))
	var class_index := clampi(int(block.get("class", 2)), 0, 4)
	var target := int(block.get("target", target_for_class(class_index)))
	var result := {
		"bx": bx,
		"by": by,
		"class": class_index,
		"target": target,
		"obstacles": 0,
		"hazards": 0
	}
	if target <= 0:
		return result
	var available := _block_candidates(grid, room, bx, by, protected, occupied)
	if available.is_empty():
		return result
	var theme := _theme_index(room)
	if theme >= 2 and not room.has("obstacle_kinds"):
		room["obstacle_kinds"] = {}
	var obstacle_kinds: Dictionary = room.get("obstacle_kinds", {})
	# Небольшой детерминированный разброс: иногда чуть меньше, иногда чуть больше.
	var jitter := 0
	if class_index > 0:
		jitter = rng.next_int(-1, 1)
	target = clampi(target + jitter, 0, available.size())
	var hazard_chance := HAZARD_CHANCE
	if theme == 2:
		hazard_chance = 0.24
	elif theme == 3:
		hazard_chance = 0.26
	var placed := 0
	var guard := 0
	while placed < target and guard < target * 6 + 8 and not available.is_empty():
		guard += 1
		var seed_index: int = rng.next_int(0, available.size() - 1)
		var seed: Vector2i = available[seed_index]
		var cluster_size := mini(target - placed, 1 + rng.next_int(2, 4))
		var cluster: Array = []
		if theme == 2 and rng.next_float() < 0.68:
			# Материнская плата: прямые шины питания и ряды микросхем/конденсаторов.
			cluster = _grow_bus_line(grid, bx, by, seed, cluster_size, protected, occupied, rng)
		elif theme == 3 and rng.next_float() < 0.68:
			# Рабочий стол: компактные оконные блоки 2x2 и симметричные иконки.
			cluster = _grow_window_block(grid, bx, by, seed, cluster_size, protected, occupied, rng)
		else:
			cluster = _grow_cluster(grid, room, bx, by, seed, cluster_size, protected, occupied, rng)
		if cluster.is_empty():
			available.remove_at(seed_index)
			continue
		var is_hazard_strip: bool = float(rng.next_float()) < hazard_chance
		var use_exclusive: bool = theme >= 2 and float(rng.next_float()) < 0.52
		for cell in cluster:
			occupied[_key(cell.x, cell.y)] = true
			available.erase(cell)
			var cell_key := "%d:%d" % [cell.x, cell.y]
			var cell_hazard: bool = is_hazard_strip if theme >= 2 else (float(rng.next_float()) < hazard_chance)
			if cell_hazard:
				if theme == 2 and use_exclusive:
					grid[cell.y][cell.x] = Types.TILE_SPIKE
					obstacle_kinds[cell_key] = "bus_conduit"
				elif theme == 3 and use_exclusive:
					grid[cell.y][cell.x] = Types.TILE_SPIKE
					obstacle_kinds[cell_key] = "glitch_tile"
				else:
					grid[cell.y][cell.x] = Types.TILE_SPIKE if rng.next_float() < 0.5 else Types.TILE_PIT
				result["hazards"] = int(result["hazards"]) + 1
			else:
				grid[cell.y][cell.x] = Types.TILE_OBSTACLE
				if theme == 2 and (use_exclusive or rng.next_float() < 0.42):
					obstacle_kinds[cell_key] = "capacitor"
				elif theme == 3 and (use_exclusive or rng.next_float() < 0.42):
					obstacle_kinds[cell_key] = "firewall"
				result["obstacles"] = int(result["obstacles"]) + 1
			placed += 1
	if theme >= 2:
		room["obstacle_kinds"] = obstacle_kinds
	return result

## Этаж 2 («Материнская плата»): прямая горизонтальная или вертикальная линия
## дорожек/конденсаторов вдоль шин платы.
static func _grow_bus_line(grid: Array, bx: int, by: int, seed: Vector2i, size: int, protected: Dictionary, occupied: Dictionary, rng: RefCounted) -> Array:
	var x0 := bx * RoomShape.BLOCK_WIDTH + 1
	var x1 := bx * RoomShape.BLOCK_WIDTH + RoomShape.BLOCK_WIDTH - 2
	var y0 := by * RoomShape.BLOCK_HEIGHT + 1
	var y1 := by * RoomShape.BLOCK_HEIGHT + RoomShape.BLOCK_HEIGHT - 2
	var horizontal: bool = rng.next_float() < 0.62
	var dir: Vector2i = Vector2i(1, 0) if horizontal else Vector2i(0, 1)
	if rng.next_float() < 0.5:
		dir = -dir
	var cluster: Array = [seed]
	var cur := seed
	for _step in range(size - 1):
		var next := cur + dir
		if next.x < x0 or next.x > x1 or next.y < y0 or next.y > y1:
			break
		if int(grid[next.y][next.x]) != Types.TILE_FLOOR:
			break
		if protected.has(_key(next.x, next.y)) or occupied.has(_key(next.x, next.y)):
			break
		cluster.append(next)
		cur = next
	return cluster

## Этаж 3 («Рабочий стол»): прямоугольные блоки окон 2x2 или пары иконок.
static func _grow_window_block(grid: Array, bx: int, by: int, seed: Vector2i, size: int, protected: Dictionary, occupied: Dictionary, rng: RefCounted) -> Array:
	var x0 := bx * RoomShape.BLOCK_WIDTH + 1
	var x1 := bx * RoomShape.BLOCK_WIDTH + RoomShape.BLOCK_WIDTH - 2
	var y0 := by * RoomShape.BLOCK_HEIGHT + 1
	var y1 := by * RoomShape.BLOCK_HEIGHT + RoomShape.BLOCK_HEIGHT - 2
	var cluster: Array = [seed]
	var dx_sign: int = 1 if float(rng.next_float()) < 0.5 else -1
	var dy_sign: int = 1 if float(rng.next_float()) < 0.5 else -1
	var offsets := [
		Vector2i(dx_sign, 0),
		Vector2i(0, dy_sign),
		Vector2i(dx_sign, dy_sign)
	]
	for off in offsets:
		if cluster.size() >= size:
			break
		var next: Vector2i = seed + off
		if next.x < x0 or next.x > x1 or next.y < y0 or next.y > y1:
			continue
		if int(grid[next.y][next.x]) != Types.TILE_FLOOR:
			continue
		if protected.has(_key(next.x, next.y)) or occupied.has(_key(next.x, next.y)):
			continue
		cluster.append(next)
	return cluster

static func _block_candidates(grid: Array, room: Dictionary, bx: int, by: int, protected: Dictionary, occupied: Dictionary) -> Array:
	var result: Array = []
	var x0 := bx * RoomShape.BLOCK_WIDTH + 1
	var x1 := bx * RoomShape.BLOCK_WIDTH + RoomShape.BLOCK_WIDTH - 2
	var y0 := by * RoomShape.BLOCK_HEIGHT + 1
	var y1 := by * RoomShape.BLOCK_HEIGHT + RoomShape.BLOCK_HEIGHT - 2
	for y in range(y0, y1 + 1):
		if y < 0 or y >= grid.size():
			continue
		var row: Array = grid[y]
		for x in range(x0, x1 + 1):
			if x < 0 or x >= row.size():
				continue
			if int(row[x]) != Types.TILE_FLOOR:
				continue
			if occupied.has(_key(x, y)) or protected.has(_key(x, y)):
				continue
			result.append(Vector2i(x, y))
	return result

static func _grow_cluster(grid: Array, room: Dictionary, bx: int, by: int, seed: Vector2i, size: int, protected: Dictionary, occupied: Dictionary, rng: RefCounted) -> Array:
	var cluster: Array = [seed]
	var frontier: Array = [seed]
	var x0 := bx * RoomShape.BLOCK_WIDTH + 1
	var x1 := bx * RoomShape.BLOCK_WIDTH + RoomShape.BLOCK_WIDTH - 2
	var y0 := by * RoomShape.BLOCK_HEIGHT + 1
	var y1 := by * RoomShape.BLOCK_HEIGHT + RoomShape.BLOCK_HEIGHT - 2
	var deltas := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var guard := 0
	while cluster.size() < size and guard < 48:
		guard += 1
		if frontier.is_empty():
			break
		var base_index: int = rng.next_int(0, frontier.size() - 1)
		var base: Vector2i = frontier[base_index]
		frontier.remove_at(base_index)
		var options: Array = []
		for delta in deltas:
			var next: Vector2i = base + delta
			if next.x < x0 or next.x > x1 or next.y < y0 or next.y > y1:
				continue
			if int(grid[next.y][next.x]) != Types.TILE_FLOOR:
				continue
			if protected.has(_key(next.x, next.y)) or occupied.has(_key(next.x, next.y)):
				continue
			if cluster.has(next):
				continue
			options.append(next)
		if options.is_empty():
			continue
		var chosen: Vector2i = options[rng.next_int(0, options.size() - 1)]
		cluster.append(chosen)
		frontier.append(chosen)
	return cluster

# ============================================================
# ЗАЩИЩЁННЫЕ КЛЕТКИ И КОРИДОРЫ
# ============================================================
static func _protected_cells(grid: Array, room: Dictionary) -> Dictionary:
	var protected: Dictionary = {}
	for door in room.get("doors", []):
		var side := String(door.get("side", ""))
		var door_cell := RoomShape.door_cell_from_data(door, room)
		_guard(protected, door_cell, 0)
		for inner in RoomShape.door_inner_cells(room, side):
			_guard(protected, inner, DOOR_GUARD_RADIUS)
	for point in room.get("spawn_points", []):
		_guard(protected, point.get("cell", Types.cell(0, 0)), 1)
	for cell_value in room.get("zones", {}).get("reward", []):
		_guard(protected, cell_value, PEDESTAL_GUARD_RADIUS)
	# Пьедесталы могли появиться в базовом шаблоне до построения зон.
	for y in range(grid.size()):
		for x in range(grid[y].size()):
			if int(grid[y][x]) == Types.TILE_ITEM_PEDESTAL:
				_guard(protected, Vector2i(x, y), PEDESTAL_GUARD_RADIUS)
	_protect_corridors(grid, room, protected)
	return protected

static func _guard(protected: Dictionary, cell_value: Variant, radius: int) -> void:
	var c := Types.cell_from(cell_value)
	for y in range(int(c.y) - radius, int(c.y) + radius + 1):
		for x in range(int(c.x) - radius, int(c.x) + radius + 1):
			protected[_key(x, y)] = true

static func _protect_corridors(grid: Array, room: Dictionary, protected: Dictionary) -> void:
	## Остовное дерево между входами: клетки кратчайших путей на пустой сетке
	## остаются свободными при любой плотности препятствий. Один BFS от
	## первого входа даёт пути сразу ко всем остальным.
	var entrances: Array = []
	for door in room.get("doors", []):
		var inner := RoomShape.door_inner_cells(room, String(door.get("side", "")))
		if not inner.is_empty():
			entrances.append(inner[0])
	if entrances.size() < 2:
		return
	var width: int = grid[0].size()
	var reference: Dictionary = entrances[0]
	var distances: Dictionary = Solver.distance_map_indexed(grid, [reference])
	if distances.is_empty():
		return
	for i in range(1, entrances.size()):
		var target := Types.cell_from(entrances[i])
		var current: int = int(target.y) * width + int(target.x)
		var guard := 0
		while distances.has(current) and guard < width * grid.size():
			guard += 1
			_guard(protected, Types.cell(current % width, current / width), 0)
			var distance := int(distances[current])
			if distance <= 0:
				break
			var next := -1
			if current % width > 0:
				var candidate := current - 1
				if int(distances.get(candidate, -1)) == distance - 1:
					next = candidate
			if next < 0 and current % width < width - 1:
				var candidate := current + 1
				if int(distances.get(candidate, -1)) == distance - 1:
					next = candidate
			if next < 0 and current >= width:
				var candidate := current - width
				if int(distances.get(candidate, -1)) == distance - 1:
					next = candidate
			if next < 0 and current < (grid.size() - 1) * width:
				var candidate := current + width
				if int(distances.get(candidate, -1)) == distance - 1:
					next = candidate
			if next < 0:
				break
			current = next

# ============================================================
# РЕМОНТ СВЯЗНОСТИ
# ============================================================
static func _repair_connectivity(grid: Array, room: Dictionary, protected: Dictionary) -> int:
	var entrances: Array = []
	for door in room.get("doors", []):
		var inner := RoomShape.door_inner_cells(room, String(door.get("side", "")))
		if not inner.is_empty():
			entrances.append(inner[0])
	if entrances.is_empty():
		return 0
	var repairs := 0
	var reference: Dictionary = entrances[0]
	var width: int = grid[0].size()
	var mask := Solver.reachable_mask(grid, [reference])
	for i in range(1, entrances.size()):
		var target: Variant = entrances[i]
		var target_cell := Types.cell_from(target)
		var target_index: int = int(target_cell.y) * width + int(target_cell.x)
		var guard := 0
		while guard < 96:
			guard += 1
			if target_index < 0 or target_index >= mask.size() or int(mask[target_index]) == 1:
				break
			var removed := _remove_blocker_near_reachable(grid, mask)
			if not removed:
				break
			repairs += 1
			mask = Solver.reachable_mask(grid, [reference])
	# Двери могут быть связаны между собой, но кластеры препятствий иногда
	# отрезают углы комнаты. Для логичной планировки весь проходимый пол должен
	# оставаться достижимым, а не только дверные проёмы.
	repairs += _repair_unreachable_floor(grid, reference, mask)
	return repairs

## Соединяет недостижимые участки с основной областью, убирая минимальное
## число препятствий на пути. 0-1 BFS: пол стоит 0, препятствие — одно
## удаление. Стены (рамка и пустые квадранты формы) непроходимы.
static func _repair_unreachable_floor(grid: Array, reference: Dictionary, mask: PackedByteArray) -> int:
	var repairs := 0
	for guard in range(128):
		var target_index := _first_unreachable_passable(grid, mask)
		if target_index < 0:
			break
		var removed := _carve_to_reachable(grid, mask, target_index)
		if removed <= 0:
			break
		repairs += removed
		mask = Solver.reachable_mask(grid, [reference])
	return repairs

static func _first_unreachable_passable(grid: Array, mask: PackedByteArray) -> int:
	var width: int = grid[0].size()
	for y in range(grid.size()):
		var row: Array = grid[y]
		for x in range(row.size()):
			var index: int = y * width + x
			if int(mask[index]) != 0:
				continue
			var tile := int(row[x])
			if tile == Types.TILE_WALL or tile == Types.TILE_OBSTACLE:
				continue
			return index
	return -1

static func _carve_to_reachable(grid: Array, mask: PackedByteArray, target_index: int) -> int:
	var width: int = grid[0].size()
	var height: int = grid.size()
	var cell_count := width * height
	const INF := 0x3fffffff
	var distances := PackedInt32Array()
	distances.resize(cell_count)
	distances.fill(INF)
	var parents := PackedInt32Array()
	parents.resize(cell_count)
	parents.fill(-1)
	var queue: Array = []
	for index in range(cell_count):
		if int(mask[index]) != 0:
			distances[index] = 0
			queue.append(index)
	var head := 0
	var deltas := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while head < queue.size():
		var index: int = int(queue[head])
		head += 1
		if index == target_index:
			break
		var x: int = index % width
		var y: int = index / width
		var base := int(distances[index])
		for delta in deltas:
			var nx: int = x + delta.x
			var ny: int = y + delta.y
			if nx < 0 or ny < 0 or nx >= width or ny >= height:
				continue
			var tile := int(grid[ny][nx])
			if tile == Types.TILE_WALL:
				continue
			var next_index: int = ny * width + nx
			var cost := 1 if tile == Types.TILE_OBSTACLE else 0
			var candidate := base + cost
			if candidate >= int(distances[next_index]):
				continue
			distances[next_index] = candidate
			parents[next_index] = index
			if cost == 0:
				queue.insert(head, next_index)
			else:
				queue.append(next_index)
	if int(distances[target_index]) >= INF:
		return 0
	var removed := 0
	var current := target_index
	var guard := 0
	while current >= 0 and int(parents[current]) >= 0 and guard < cell_count:
		guard += 1
		var x: int = current % width
		var y: int = current / width
		if int(grid[y][x]) == Types.TILE_OBSTACLE:
			grid[y][x] = Types.TILE_FLOOR
			removed += 1
		current = int(parents[current])
	return removed

static func _remove_blocker_near_reachable(grid: Array, mask: PackedByteArray) -> bool:
	var width: int = grid[0].size()
	var height: int = grid.size()
	for index in range(mask.size()):
		if int(mask[index]) == 0:
			continue
		var x := index % width
		var y := index / width
		var deltas := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
		for delta in deltas:
			var nx: int = x + delta.x
			var ny: int = y + delta.y
			if nx < 0 or ny < 0 or nx >= width or ny >= height:
				continue
			var tile := int(grid[ny][nx])
			if tile in [Types.TILE_OBSTACLE, Types.TILE_PIT, Types.TILE_SPIKE]:
				grid[ny][nx] = Types.TILE_FLOOR
				return true
	return false

## Целочисленный ключ клетки: избегаем строковых ключей в горячих BFS-циклах.
## Комнаты меньше 65536 клеток по каждой оси, поэтому битовой упаковки хватает.
static func _key(x: int, y: int) -> int:
	return (y << 16) | (x & 0xFFFF)
