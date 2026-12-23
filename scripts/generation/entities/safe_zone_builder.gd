extends RefCounted

## Безопасная зона вокруг входов. Враги внутри неё не ставятся.
## Множество хранится в целочисленных индексах клеток (y*width+x).

const Types = preload("res://scripts/generation/core/generation_types.gd")
const RoomShape = preload("res://scripts/generation/core/room_shape.gd")

static func build(room: Dictionary, radius: int = 3) -> Dictionary:
	var blocked: Dictionary = {}
	var width := Types.room_width(room)
	var height := Types.room_height(room)
	var zones: Dictionary = room.get("zones", {})
	# Проём 3×2 целиком свободен. Дополнительный радиус считаем от точки
	# появления, иначе пересечение четырёх широких входов закрывает всю арену.
	var doors: Array = room.get("doors", [])
	for cell_value in zones.get("entrance", []):
		blocked[_index(width,cell_value)] = true
		if doors.is_empty():
			_block_neighborhood(blocked, cell_value, radius, width, height)
	for cell_value in zones.get("reward", []):
		blocked[_index(width,cell_value)] = true
	for door in doors:
		var cell := RoomShape.door_cell_from_data(door, room)
		blocked[_index(width,cell)] = true
		var point := Vector2i(int(cell.x), int(cell.y))
		match String(door.get("side", "")):
			"north": point.y += 1
			"south": point.y -= 1
			"west": point.x += 1
			"east": point.x -= 1
		_block_neighborhood(blocked, Types.cell(point.x,point.y), radius, width, height)
	for point in room.get("spawn_points", []):
		if String(point.get("kind", "")) in ["npc", "item", "boss"]:
			blocked[_index(width, point.get("cell", Types.cell(0, 0)))] = true
	return blocked

static var _neighborhood_cache: Dictionary = {}

static func _block_neighborhood(blocked: Dictionary, cell_value: Variant, radius: int, width: int, height: int) -> void:
	## Окрестности входов всегда одни и те же, поэтому список индексов
	## кэшируется: на комнату остаётся только запись в словарь.
	var c := Types.cell_from(cell_value)
	var cache_key := "%d:%d:%d:%d:%d" % [int(c.x), int(c.y), radius, width, height]
	var indices: Array = _neighborhood_cache.get(cache_key, [])
	if indices.is_empty():
		var cx := int(c.x)
		var cy := int(c.y)
		var r := maxi(0, radius)
		for y in range(cy - r, cy + r + 1):
			for x in range(cx - r, cx + r + 1):
				if x < 0 or x >= width or y < 0 or y >= height:
					continue
				# Круг оставляет свободными дальние углы маленьких комнат.
				if (x - cx) ** 2 + (y - cy) ** 2 <= r * r:
					indices.append(y * width + x)
		_neighborhood_cache[cache_key] = indices
	for index in indices:
		blocked[int(index)] = true

static func is_blocked(room: Dictionary, blocked: Dictionary, cell_value: Variant) -> bool:
	return blocked.has(Types.cell_index_in(room,cell_value))

static func _index(width: int, value: Variant) -> int:
	var point := Types.vec(value)
	return point.y*width + point.x
