extends Node2D

# ⭐ РАЗМЕРЫ (см. scripts/room_grid.gd)
const ROOM_WIDTH: float = 960.0   # 15 клеток по 64px
const ROOM_HEIGHT: float = 576.0  # 9 клеток по 64px
const WALL_THICKNESS: float = 16.0
const DOOR_WIDTH: float = 64.0
const DOOR_DEPTH: float = 32.0

# ⭐ ВИЗУАЛ — палитры этажей (1 — Подвал, 2 — Материнская плата, 3 — Рабочий стол)
const FLOOR_COLOR: Color = Color(0.016, 0.070, 0.102)
const FLOOR_COLOR_F2: Color = Color(0.024, 0.088, 0.052)
const FLOOR_COLOR_F3: Color = Color(0.032, 0.068, 0.145)
const WALL_COLOR: Color = Color(0.020, 0.086, 0.125)
const DOOR_OPEN_COLOR: Color = Color(0.10, 0.85, 0.55, 0.45)
const DOOR_CLOSED_COLOR: Color = Color(0.95, 0.18, 0.28, 0.80)
const DOOR_LOCKED_COLOR: Color = Color(1.00, 0.72, 0.12, 0.95)

const RoomFeature = preload("res://scripts/room_feature.gd")
const RoomShape = preload("res://scripts/generation/core/room_shape.gd")
const FLOOR_TEXTURE: Texture2D = preload("res://sprites/abyss/vault.png")
const WALL_TEXTURE: Texture2D = preload("res://sprites/abyss/frames/cyber_wall.png")
const FLOOR_TEXTURE_F2: Texture2D = preload("res://sprites/abyss/board.png")
const WALL_TEXTURE_F2: Texture2D = preload("res://sprites/abyss/frames/cyber_wall_f2.png")
const FLOOR_TEXTURE_F3: Texture2D = preload("res://sprites/abyss/desktop.png")
const WALL_TEXTURE_F3: Texture2D = preload("res://sprites/abyss/frames/cyber_wall_f3.png")
const DOOR_TEXTURE_F1: Texture2D = preload("res://sprites/abyss/frames/cyber_door_f1.png")
const DOOR_TEXTURE_F2: Texture2D = preload("res://sprites/abyss/frames/cyber_door_f2.png")
const DOOR_TEXTURE_F3: Texture2D = preload("res://sprites/abyss/frames/cyber_door_f3.png")

const THEMED_OBSTACLE_TEXTURES: Dictionary = {
	2: {
		"rock": preload("res://sprites/abyss/frames/rock_f2.png"),
		"pit": preload("res://sprites/abyss/frames/pit_f2.png"),
		"spike": preload("res://sprites/abyss/frames/spike_f2.png"),
	},
	3: {
		"rock": preload("res://sprites/abyss/frames/rock_f3.png"),
		"pit": preload("res://sprites/abyss/frames/pit_f3.png"),
		"spike": preload("res://sprites/abyss/frames/spike_f3.png"),
	},
}

# ⭐ ФИЗИЧЕСКИЕ СЛОИ
## Слой 8 зарезервирован за телами врагов. Стены, дверные блокеры и
## невидимые границы комнаты живут в отдельном слое 128, поэтому игрок
## упирается в стены, но спокойно проходит сквозь врагов.
const ROOM_BOUNDARY_LAYER: int = 128
const WALL_COLLISION_LAYER: int = ROOM_BOUNDARY_LAYER
const PLAYER_COLLISION_LAYER: int = 4

## Толщина невидимого заполнения за стенами. Больше длины рывка (4 клетки),
## чтобы за границу комнаты нельзя было вылететь даже при сбое физики.
const BOUNDARY_DEPTH: float = 256.0

# ⭐ СОСТОЯНИЕ
var room_position: Vector2i
var room_data: Dictionary = {}
var active_enemies: int = 0
var doors_opened: bool = false
var doors: Dictionary = {}

## direction -> lock_id. Пустая строка означает обычную (незапертую) дверь.
var locked_doors: Dictionary = {}

## Интерактивные объекты комнаты (ключи, сундуки, товары, NPC, портал).
var features: Array = []
var _stairs_spawned: bool = false
var _stairs_cell: Vector2i = Vector2i(-1, -1)
var _room_had_enemies: bool = false
var _flawless := false

func _on_party_damage(_amount: int) -> void:
	_flawless = false

var _clear_reward_granted: bool = false

## Боссовый дроп: предметы лежат по центру комнаты ниже портала.
## Флаг хранится в room_data, чтобы при повторном входе дроп не создавался заново.
var _boss_loot_spawned: bool = false
const BOSS_LOOT_OFFSET_Y: float = 110.0
const BOSS_LOOT_SPACING: float = 56.0

## Клиент не симулирует комнату: двери и состояние объектов приходят от хоста.
var _network_doors_open: bool = true
var _network_state_received: bool = false
## Сквозная нумерация врагов комнаты. Оба участника создают врагов в одном
## и том же порядке, поэтому id совпадают и по ним можно синхронизировать
## позиции, здоровье и смерти.
var _next_enemy_network_id: int = 1
## Визуальные копии снарядов/эффектов, которыми управляет хост.
var _network_projectiles: Dictionary = {}

# ⭐ СИСТЕМА СЕТКИ
var grid_size: Vector2i = Vector2i.ZERO
var cell_size: float = DOOR_WIDTH
var room_width: float = ROOM_WIDTH
var room_height: float = ROOM_HEIGHT
## Комната нестандартной формы (big/long/L) — рисуем и сталкиваем её по блокам.
var shape_mode: bool = false
var _shape_data: Dictionary = {}

# ⭐ ОТЛАДКА
@export var show_grid_debug: bool = true

@export var enemy_scene: PackedScene

var obstacle_scenes: Dictionary = {
	"rock": preload("res://scenes/obstacles/rock.tscn"),
	"spike": preload("res://scenes/obstacles/spike.tscn"),
	"pit": preload("res://scenes/obstacles/pit.tscn"),
	"capacitor": preload("res://scenes/obstacles/capacitor.tscn"),
	"bus_conduit": preload("res://scenes/obstacles/bus_conduit.tscn"),
	"firewall": preload("res://scenes/obstacles/firewall.tscn"),
	"glitch_tile": preload("res://scenes/obstacles/glitch_tile.tscn")
}

var enemy_scenes: Dictionary = {
	"normal": preload("res://scenes/enemies/Enemy.tscn"),
	"fast": preload("res://scenes/enemies/FastEnemy.tscn"),
	"elite": preload("res://scenes/enemies/EliteEnemy.tscn"),
	"shooting": preload("res://scenes/enemies/ShootingEnemy.tscn"),
	"jumping": preload("res://scenes/enemies/JumpingEnemy.tscn"),
	"chaotic": preload("res://scenes/enemies/ChaoticEnemy.tscn"),
	"bomber": preload("res://scenes/enemies/BomberEnemy.tscn"),
	"healer": preload("res://scenes/enemies/HealerEnemy.tscn"),
	"charger": preload("res://scenes/enemies/ChargerEnemy.tscn"),
	"summoner": preload("res://scenes/enemies/SummonerEnemy.tscn"),
	"spinner": preload("res://scenes/enemies/SpinnerEnemy.tscn"),
	"capacitor_enemy": preload("res://scenes/enemies/CapacitorEnemy.tscn"),
	"resistor_enemy": preload("res://scenes/enemies/ResistorEnemy.tscn"),
	"diode_enemy": preload("res://scenes/enemies/DiodeEnemy.tscn"),
	"transistor_enemy": preload("res://scenes/enemies/TransistorEnemy.tscn"),
	"overclock_enemy": preload("res://scenes/enemies/OverclockEnemy.tscn"),
	"cursor_enemy": preload("res://scenes/enemies/CursorEnemy.tscn"),
	"popup_enemy": preload("res://scenes/enemies/PopupEnemy.tscn"),
	"folder_enemy": preload("res://scenes/enemies/FolderEnemy.tscn"),
	"antivirus_enemy": preload("res://scenes/enemies/AntivirusEnemy.tscn"),
	"trojan_enemy": preload("res://scenes/enemies/TrojanEnemy.tscn")
}

## Босс выбирается по номеру этажа: 1 — Блёб, 2 — Раствор, 3 — Микросхема.
var boss_scenes: Dictionary = {
	1: preload("res://scenes/enemies/Boss1.tscn"),
	2: preload("res://scenes/enemies/Boss2.tscn"),
	3: preload("res://scenes/enemies/Boss3.tscn")
}

@onready var floor = $Floor
@onready var enemy_spawn_points = $EnemySpawnPoints
@onready var obstacle_container = $ObstacleContainer

func _ready() -> void:
	add_to_group("current_room")

func _is_network_client() -> bool:
	var network := get_node_or_null("/root/NetworkManager")
	return network != null and network.has_method("is_client") and network.is_client()

func _is_network_host() -> bool:
	var network := get_node_or_null("/root/NetworkManager")
	return network != null and network.has_method("is_host") and network.is_host()

## Сцена босса для этажа. Этажи выше третьего используют boss3.
func boss_scene_for_floor(value: int) -> PackedScene:
	return boss_scenes[clampi(value, 1, 3)]

func setup(data: Dictionary) -> void:
	room_data = data
	locked_doors = (data.get("door_locks", {}) as Dictionary).duplicate()
	_stairs_spawned = false
	_boss_loot_spawned = bool(data.get("boss_loot_spawned", false))
	_network_state_received = false
	_network_doors_open = true
	_next_enemy_network_id = 1
	_network_projectiles.clear()
	var door_config = data["doors"]
	
	_setup_grid()
	_setup_floor()
	if shape_mode:
		_setup_shape_walls_and_doors(door_config)
	else:
		_setup_walls_and_doors(door_config)
	_create_room_bounds()
	_spawn_enemies()
	if active_enemies > 0 and not _is_network_client():
		for member in get_tree().get_nodes_in_group("player"):
			var hp := member.get_node_or_null("HealthComponent")
			if hp != null and not hp.damage_taken.is_connected(_on_party_damage):
				hp.damage_taken.connect(_on_party_damage)
				_flawless = true
	_spawn_obstacles()
	_spawn_features()
	_ensure_boss_stairs()
	
	#if show_grid_debug:
		#_draw_grid_debug()
	
	if active_enemies == 0:
		call_deferred("_open_doors_delayed")

func _open_doors_delayed() -> void:
	# Комнату могли выгрузить раньше, чем сработает таймер — тогда просто выходим.
	if not is_inside_tree():
		return
	await get_tree().create_timer(0.3).timeout
	if not is_inside_tree():
		return
	# Клиент не решает, когда открывать двери: ждём состояние от хоста.
	if _is_network_client():
		if not _network_state_received or not _network_doors_open:
			return
	open_doors()

func _theme_index() -> int:
	var biome := String(room_data.get("biome_id", ""))
	if biome == "motherboard":
		return 2
	if biome == "desktop":
		return 3
	if biome == "basement":
		return 1
	var fi := int(room_data.get("floor_index", MapGenerator.floor_index if MapGenerator != null else 1))
	return ((maxi(1, fi) - 1) % 3) + 1

func _floor_texture_for_theme() -> Texture2D:
	match _theme_index():
		2:
			return FLOOR_TEXTURE_F2
		3:
			return FLOOR_TEXTURE_F3
		_:
			return FLOOR_TEXTURE

func _wall_texture_for_theme() -> Texture2D:
	match _theme_index():
		2:
			return WALL_TEXTURE_F2
		3:
			return WALL_TEXTURE_F3
		_:
			return WALL_TEXTURE

func _door_texture_for_theme() -> Texture2D:
	match _theme_index():
		2:
			return DOOR_TEXTURE_F2
		3:
			return DOOR_TEXTURE_F3
		_:
			return DOOR_TEXTURE_F1

func _floor_color_for_theme() -> Color:
	match _theme_index():
		2:
			return FLOOR_COLOR_F2
		3:
			return FLOOR_COLOR_F3
		_:
			return FLOOR_COLOR

# ============================================
# ПОЛ
# ============================================
func _surface(extent: Vector2, wall: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/abyss.gdshader")
	mat.set_shader_parameter("extent", extent)
	mat.set_shader_parameter("wall",wall)
	mat.set_shader_parameter("boss",room_data.get("domain_type", "") == "BOSS")
	mat.set_shader_parameter("lamp",preload("res://scripts/room_decor.gd").THEME[_theme_index()-1])
	mat.set_shader_parameter("phase",float(posmod(hash(room_position), 17)) / 17.0)
	return mat

func _setup_floor() -> void:
	if floor is ColorRect:
		floor.size = Vector2(room_width, room_height)
		floor.position = Vector2(-room_width / 2, -room_height / 2)
		floor.color = _floor_color_for_theme()
	elif floor is Sprite2D and floor.texture:
		var tex_size = floor.texture.get_size()
		floor.scale = Vector2(room_width / tex_size.x, room_height / tex_size.y)
		floor.position = Vector2.ZERO

	# Текстура поверх базового цвета. Создаётся здесь, чтобы все четыре room-сцены
	# работали без правок .tscn; добавляется до стен, поэтому остаётся под ними.
	# Не растягиваем текстуру на увеличенную комнату: она повторяется в
	# натуральном размере, поэтому клетка пола везде остаётся 64 px.
	var floor_texture := get_node_or_null("FloorTexture") as TextureRect
	if floor_texture == null:
		var stale := get_node_or_null("FloorTexture")
		if stale != null:
			stale.free()
		floor_texture = TextureRect.new()
		floor_texture.name = "FloorTexture"
		floor_texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(floor_texture)
	floor_texture.texture = _floor_texture_for_theme()
	floor_texture.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	floor_texture.stretch_mode = TextureRect.STRETCH_SCALE
	floor_texture.material = _surface(Vector2(room_width,room_height),false)
	floor_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	floor_texture.position = Vector2(-room_width / 2.0, -room_height / 2.0)
	floor_texture.size = Vector2(room_width, room_height)
	floor_texture.scale = Vector2.ONE
	# Пол и фон — самый нижний слой отрисовки.
	floor_texture.z_index = -19
	preload("res://scripts/room_decor.gd").new().setup(self,_theme_index())

# ============================================
# СЕТКА
# ============================================
func _setup_grid() -> void:
	cell_size = RoomGrid.CELL_SIZE
	var expected := Vector2i(RoomGrid.WIDTH, RoomGrid.HEIGHT)
	var width := int(room_data.get("grid_width", expected.x))
	var height := int(room_data.get("grid_height", expected.y))
	if width <= 0 or height <= 0:
		width = expected.x
		height = expected.y
	grid_size = Vector2i(width, height)
	room_width = float(grid_size.x) * cell_size
	room_height = float(grid_size.y) * cell_size
	_shape_data = RoomShape.descriptor(room_data)
	var shape_name := String(_shape_data.get("shape", RoomShape.SHAPE_NORMAL))
	shape_mode = shape_name != RoomShape.SHAPE_NORMAL or grid_size != expected

## Занята ли клетка игровой сетки комнатой (для big/L часть сетки — пустота).
func _cell_is_room_floor(cell: Vector2i) -> bool:
	if not RoomGrid.is_inside_in(grid_size, cell):
		return false
	if not shape_mode:
		return true
	return RoomShape.game_cell_is_floor(room_data, {"x": cell.x, "y": cell.y})

# Конвертация координат сетки → мировые координаты (центр клетки)
func grid_to_world(grid_pos: Vector2i) -> Vector2:
	return RoomGrid.cell_to_world_in(grid_size, grid_pos)

# Конвертация мировых координат → координаты сетки
func world_to_grid(world_pos: Vector2) -> Vector2i:
	return RoomGrid.world_to_cell_in(grid_size, world_pos)

# Проверка валидности позиции сетки
func is_valid_grid_pos(grid_pos: Vector2i) -> bool:
	if not RoomGrid.is_inside_in(grid_size, grid_pos):
		return false
	return _cell_is_room_floor(grid_pos)

# Получить все клетки сетки
func get_all_grid_positions() -> Array[Vector2i]:
	var positions: Array[Vector2i] = []
	for y in range(grid_size.y):
		for x in range(grid_size.x):
			positions.append(Vector2i(x, y))
	return positions

# Клетки, где можно ставить врагов/препятствия:
# без границы комнаты и без проходов к дверям.
func get_spawnable_grid_positions(excluded: Array = []) -> Array[Vector2i]:
	if not shape_mode:
		return RoomGrid.get_spawnable_cells(room_data.get("doors", {}), excluded)
	var blocked := _reserved_door_cells()
	for value in excluded:
		if value is Vector2i:
			blocked[value] = true
	var cells: Array[Vector2i] = []
	for y in range(grid_size.y):
		for x in range(grid_size.x):
			var cell := Vector2i(x, y)
			if RoomGrid.is_border_in(grid_size, cell):
				continue
			if not _cell_is_room_floor(cell):
				continue
			if blocked.has(cell):
				continue
			cells.append(cell)
	return cells

## Проходы к дверям для нестандартных комнат: 3 клетки в ширину и 2 в глубину.
func _reserved_door_cells() -> Dictionary:
	var result: Dictionary = {}
	var raw_cells: Variant = room_data.get("door_cells", {})
	if not (raw_cells is Dictionary):
		return result
	for side in ["up", "down", "left", "right"]:
		var raw: Variant = (raw_cells as Dictionary).get(side, null)
		if not (raw is Dictionary):
			continue
		var gx := int((raw as Dictionary).get("grid_x", -1))
		var gy := int((raw as Dictionary).get("grid_y", -1))
		if gx < 0 or gy < 0:
			continue
		match side:
			"up":
				for x in range(gx - 1, gx + 2):
					for y in [gy, gy + 1]:
						result[Vector2i(x, y)] = true
			"down":
				for x in range(gx - 1, gx + 2):
					for y in [gy - 1, gy]:
						result[Vector2i(x, y)] = true
			"left":
				for y in range(gy - 1, gy + 2):
					for x in [gx, gx + 1]:
						result[Vector2i(x, y)] = true
			"right":
				for y in range(gy - 1, gy + 2):
					for x in [gx - 1, gx]:
						result[Vector2i(x, y)] = true
	return result

## Ближайшая к target клетка пола. Для L-формы геометрический центр
## прямоугольника может оказаться в пустом блоке, поэтому центр комнаты
## ищется по фактическим клеткам формы.
func nearest_floor_cell(target: Vector2i) -> Vector2i:
	if _cell_is_room_floor(target):
		return target
	var best := Vector2i(-1, -1)
	var best_distance := 1 << 30
	for y in range(grid_size.y):
		for x in range(grid_size.x):
			var cell := Vector2i(x, y)
			if not _cell_is_room_floor(cell):
				continue
			var distance := absi(cell.x - target.x) + absi(cell.y - target.y)
			if distance < best_distance:
				best_distance = distance
				best = cell
	if best.x >= 0:
		return best
	return Vector2i(grid_size.x / 2, grid_size.y / 2)

## Центр комнаты для спавна: у обычной комнаты ровно центр, у big/long/L —
## ближайшая к центру клетка пола.
func get_center_spawn_position() -> Vector2:
	if not shape_mode:
		return to_global(Vector2.ZERO)
	return to_global(grid_to_world(nearest_floor_cell(Vector2i(grid_size.x / 2, grid_size.y / 2))))

# Получить случайную пригодную клетку
func get_random_grid_position() -> Vector2i:
	var cells := get_spawnable_grid_positions()
	if cells.is_empty():
		return nearest_floor_cell(Vector2i(grid_size.x / 2, grid_size.y / 2))
	return cells[randi() % cells.size()]

# Получить случайную клетку с отступом от занятых, исключая определённые позиции
func get_random_grid_position_excluding(excluded: Array, min_distance: int = RoomGrid.MIN_ENTITY_SPACING) -> Vector2i:
	var cell := RoomGrid.pick_cell(room_data.get("doors", {}), excluded, min_distance)
	if not shape_mode:
		if cell == Vector2i(-1, -1):
			return nearest_floor_cell(Vector2i(grid_size.x / 2, grid_size.y / 2))
		return cell
	var candidates := get_spawnable_grid_positions()
	var spaced: Array[Vector2i] = []
	for candidate in candidates:
		if RoomGrid.is_far_enough(candidate, excluded, min_distance):
			spaced.append(candidate)
	if spaced.is_empty():
		spaced = candidates
	if spaced.is_empty():
		return nearest_floor_cell(Vector2i(grid_size.x / 2, grid_size.y / 2))
	return spaced[randi() % spaced.size()]

# Визуализация сетки для отладки
#func _draw_grid_debug() -> void:
	#if not OS.is_debug_build():
		#return
	#
	#var debug_node = Node2D.new()
	#debug_node.name = "GridDebug"
	#add_child(debug_node)
	#
	## Вертикальные линии
	#for x in range(grid_size.x + 1):
		#var line = Line2D.new()
		#line.width = 1.0
		#line.default_color = Color(1, 1, 0, 0.3)
		#var start = Vector2(-ROOM_WIDTH / 2 + x * cell_size, -ROOM_HEIGHT / 2)
		#var end = Vector2(-ROOM_WIDTH / 2 + x * cell_size, ROOM_HEIGHT / 2)
		#line.add_point(start)
		#line.add_point(end)
		#debug_node.add_child(line)
	#
	## Горизонтальные линии
	#for y in range(grid_size.y + 1):
		#var line = Line2D.new()
		#line.width = 1.0
		#line.default_color = Color(1, 1, 0, 0.3)
		#var start = Vector2(-ROOM_WIDTH / 2, -ROOM_HEIGHT / 2 + y * cell_size)
		#var end = Vector2(ROOM_WIDTH / 2, -ROOM_HEIGHT / 2 + y * cell_size)
		#line.add_point(start)
		#line.add_point(end)
		#debug_node.add_child(line)
	#
	## Подписи координат
	#for x in range(grid_size.x):
		#for y in range(grid_size.y):
			#var label = Label.new()
			#label.text = "%d,%d" % [x, y]
			#label.position = Vector2(
				#-ROOM_WIDTH / 2 + x * cell_size + 4,
				#-ROOM_HEIGHT / 2 + y * cell_size + 4
			#)
			#label.add_theme_font_size_override("font_size", 10)
			#label.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
			#debug_node.add_child(label)
	#
	#print("🔍 Grid debug visualization enabled")

# ============================================
# СТЕНЫ И ДВЕРИ
# ============================================
func _setup_walls_and_doors(door_config: Dictionary) -> void:
	_setup_wall_with_door("up", door_config["up"], 
		Vector2(0, -room_height / 2), Vector2(room_width, WALL_THICKNESS), Vector2(DOOR_WIDTH, WALL_THICKNESS))
	_setup_wall_with_door("down", door_config["down"],
		Vector2(0, room_height / 2), Vector2(room_width, WALL_THICKNESS), Vector2(DOOR_WIDTH, WALL_THICKNESS))
	_setup_wall_with_door("left", door_config["left"],
		Vector2(-room_width / 2, 0), Vector2(WALL_THICKNESS, room_height), Vector2(WALL_THICKNESS, DOOR_WIDTH))
	_setup_wall_with_door("right", door_config["right"],
		Vector2(room_width / 2, 0), Vector2(WALL_THICKNESS, room_height), Vector2(WALL_THICKNESS, DOOR_WIDTH))

## Стены и двери комнаты нестандартной формы. Стены строятся сплошными
## рядами по клеткам пустоты (и по внешней рамке), а дверь вырезается на
## своей стороне в клетке из payload.
func _setup_shape_walls_and_doors(door_config: Dictionary) -> void:
	for direction in ["up", "down", "left", "right"]:
		doors[direction] = {"exists": false}
	var openings: Dictionary = {}
	for direction in ["up", "down", "left", "right"]:
		if not bool(door_config.get(direction, false)):
			continue
		var geometry := _shape_door_geometry(direction)
		# Проём должен пробивать оба ряда: клетку двери на границе формы и
		# внешнюю клетку игровой рамки. Иначе стена перед дверью запирает её.
		openings[geometry["outer_cell"]] = true
		openings[geometry["door_cell"]] = true
		_setup_wall_with_door(
			direction, true, geometry["wall_center"],
			Vector2.ZERO, geometry["door_size"], false
		)
	_build_shape_walls(openings)

## Клетка внешней рамки, где вырезается проход, и мировая точка двери.
func _shape_door_geometry(direction: String) -> Dictionary:
	var cell := Vector2i(grid_size.x / 2, 1)
	var raw_cells: Variant = room_data.get("door_cells", {})
	if raw_cells is Dictionary and (raw_cells as Dictionary).has(direction):
		var raw: Variant = (raw_cells as Dictionary)[direction]
		if raw is Dictionary:
			cell = Vector2i(int((raw as Dictionary).get("grid_x", cell.x)),
				int((raw as Dictionary).get("grid_y", cell.y)))
	var outer := cell
	var wall_center := Vector2.ZERO
	var door_size := Vector2(cell_size, WALL_THICKNESS)
	match direction:
		"up":
			outer = Vector2i(cell.x, 0)
			wall_center = Vector2(grid_to_world(outer).x, -room_height / 2.0)
		"down":
			outer = Vector2i(cell.x, grid_size.y - 1)
			wall_center = Vector2(grid_to_world(outer).x, room_height / 2.0)
		"left":
			outer = Vector2i(0, cell.y)
			wall_center = Vector2(-room_width / 2.0, grid_to_world(outer).y)
			door_size = Vector2(WALL_THICKNESS, cell_size)
		"right":
			outer = Vector2i(grid_size.x - 1, cell.y)
			wall_center = Vector2(room_width / 2.0, grid_to_world(outer).y)
			door_size = Vector2(WALL_THICKNESS, cell_size)
	return {
		"door_cell": cell,
		"outer_cell": outer,
		"wall_center": wall_center,
		"door_size": door_size
	}

## Сплошные стены по всем клеткам, не занятым формой комнаты. Клетки дверей
## исключаются, чтобы проход оставался открытым. Горизонтальные ряды
## объединяются в один сегмент — это заметно дешевле, чем нода на клетку.
func _build_shape_walls(openings: Dictionary) -> void:
	var container := Node2D.new()
	# Имя в общем стиле WallAndDoor_*: так визуальные проверки (и отладка)
	# находят стены нестандартной формы наравне с обычными.
	container.name = "WallAndDoor_shape"
	container.z_index = -10
	add_child(container)
	for y in range(grid_size.y):
		var run_start := -1
		for x in range(grid_size.x + 1):
			var is_wall := false
			if x < grid_size.x:
				var cell := Vector2i(x, y)
				is_wall = not _cell_is_room_floor(cell) and not openings.has(cell)
			if is_wall:
				if run_start < 0:
					run_start = x
				continue
			if run_start >= 0:
				var span := float(x - run_start)
				var center_x := -room_width / 2.0 + (float(run_start) + span / 2.0) * cell_size
				var center_y := -room_height / 2.0 + (float(y) + 0.5) * cell_size
				_create_wall_segment(container, Vector2(center_x, center_y),
					Vector2(span * cell_size, cell_size))
				run_start = -1

func _setup_wall_with_door(direction: String, has_door: bool, wall_center: Vector2, wall_size: Vector2, door_size: Vector2, build_walls: bool = true) -> void:
	var container = Node2D.new()
	container.name = "WallAndDoor_" + direction
	# Стены выше пола, но ниже препятствий, врагов и игрока.
	container.z_index = -10
	add_child(container)
	
	# Нет активной двери — стена продолжается сплошным сегментом. Раньше здесь
	# оставался разрыв шириной с дверь, закрашенный плоским цветом: он читался
	# как дверной проём, хотя выхода на этой стороне нет.
	if not has_door:
		if build_walls:
			_create_wall_segment(container, wall_center, wall_size)
		doors[direction] = {"exists": false}
		return
	
	if build_walls:
		var segment_size: Vector2
		var segment_offset_1: Vector2
		var segment_offset_2: Vector2

		if direction == "up" or direction == "down":
			var segment_width = (wall_size.x - door_size.x) / 2
			segment_size = Vector2(segment_width, wall_size.y)
			segment_offset_1 = Vector2(-(segment_width + door_size.x) / 2, 0)
			segment_offset_2 = Vector2((segment_width + door_size.x) / 2, 0)
		else:
			var segment_height = (wall_size.y - door_size.y) / 2
			segment_size = Vector2(wall_size.x, segment_height)
			segment_offset_1 = Vector2(0, -(segment_height + door_size.y) / 2)
			segment_offset_2 = Vector2(0, (segment_height + door_size.y) / 2)

		_create_wall_segment(container, wall_center + segment_offset_1, segment_size)
		_create_wall_segment(container, wall_center + segment_offset_2, segment_size)
	
	var door_node = Node2D.new()
	door_node.name = "Door_" + direction
	door_node.position = wall_center
	container.add_child(door_node)
	
	var visual = ColorRect.new()
	visual.name = "Visual"
	visual.size = door_size
	visual.position = -door_size / 2
	visual.visible = false
	door_node.add_child(visual)

	var door_sprite := Sprite2D.new()
	door_sprite.name = "DoorSprite"
	door_sprite.texture = _door_texture_for_theme()
	door_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	door_sprite.hframes = 3
	door_sprite.frame = 1
	door_sprite.z_index = 2
	match direction:
		"down":
			door_sprite.rotation = PI
		"left":
			door_sprite.rotation = -PI * 0.5
		"right":
			door_sprite.rotation = PI * 0.5
		_:
			door_sprite.rotation = 0.0
	door_node.add_child(door_sprite)
	
	var blocker = StaticBody2D.new()
	blocker.name = "Blocker"
	blocker.collision_layer = WALL_COLLISION_LAYER | ROOM_BOUNDARY_LAYER
	blocker.collision_mask = 0
	var blocker_shape = CollisionShape2D.new()
	blocker_shape.name = "BlockerShape"
	var blocker_rect = RectangleShape2D.new()
	blocker_rect.size = door_size
	blocker_shape.shape = blocker_rect
	blocker.add_child(blocker_shape)
	door_node.add_child(blocker)
	
	var trigger = Area2D.new()
	trigger.name = "Trigger"
	trigger.position = Vector2.ZERO
	trigger.collision_layer = 0
	trigger.collision_mask = PLAYER_COLLISION_LAYER
	trigger.monitoring = false
	trigger.monitorable = false
	var trigger_shape = CollisionShape2D.new()
	trigger_shape.name = "TriggerShape"
	var trigger_rect = RectangleShape2D.new()
	trigger_rect.size = door_size
	trigger_shape.shape = trigger_rect
	trigger.add_child(trigger_shape)
	trigger.body_entered.connect(_on_door_trigger_entered.bind(direction))
	door_node.add_child(trigger)

	# Отдельный датчик замка: обычный триггер перехода выключен, пока дверь
	# заперта, поэтому именно он предлагает игроку использовать ключ.
	var lock_sensor := Area2D.new()
	lock_sensor.name = "LockSensor"
	lock_sensor.collision_layer = 0
	lock_sensor.collision_mask = PLAYER_COLLISION_LAYER
	lock_sensor.monitoring = false
	lock_sensor.monitorable = false
	var lock_shape := CollisionShape2D.new()
	lock_shape.name = "LockSensorShape"
	var lock_rect := RectangleShape2D.new()
	lock_rect.size = door_size + Vector2(12, 12)
	lock_shape.shape = lock_rect
	lock_sensor.add_child(lock_shape)
	lock_sensor.body_entered.connect(_on_lock_sensor_entered.bind(direction))
	door_node.add_child(lock_sensor)
	
	doors[direction] = {
		"node": door_node,
		"visual": visual,
		"sprite": door_sprite,
		"blocker_shape": blocker_shape,
		"trigger": trigger,
		"trigger_shape": trigger_shape,
		"lock_sensor": lock_sensor,
		"exists": true
	}

	_set_door_state(direction, false)

func _create_wall_segment(parent: Node2D, center: Vector2, size: Vector2) -> void:
	var segment = Node2D.new()
	segment.position = center
	parent.add_child(segment)
	
	var wall_tex := _wall_texture_for_theme()
	var visual := Sprite2D.new()
	visual.texture = wall_tex
	visual.material = _surface(size,true)
	visual.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	visual.centered = true
	visual.position = Vector2.ZERO
	var tex_size: Vector2 = wall_tex.get_size()
	visual.scale = Vector2(size.x / tex_size.x, size.y / tex_size.y)
	segment.add_child(visual)
	
	var body = StaticBody2D.new()
	body.collision_layer = WALL_COLLISION_LAYER | ROOM_BOUNDARY_LAYER
	body.collision_mask = 0
	var shape = CollisionShape2D.new()
	shape.name = "WallShape"
	var rect = RectangleShape2D.new()
	rect.size = size
	shape.shape = rect
	body.add_child(shape)
	segment.add_child(body)

## Невидимые блоки вокруг комнаты. Стены тонкие (16 px), поэтому снаружи
## оставлено сплошное кольцо-заполнение: игрок не может вылететь за
## границу комнаты даже сквозь дверной проём или при сбое физики.
func _create_room_bounds() -> void:
	if get_node_or_null("RoomBounds") != null:
		return
	var bounds := StaticBody2D.new()
	bounds.name = "RoomBounds"
	bounds.collision_layer = ROOM_BOUNDARY_LAYER
	bounds.collision_mask = 0
	add_child(bounds)

	# Внутренняя кромка блоков совпадает с внешней кромкой стен.
	var half_inner_w: float = room_width / 2.0 + WALL_THICKNESS / 2.0
	var half_inner_h: float = room_height / 2.0 + WALL_THICKNESS / 2.0
	var span_x: float = room_width + 2.0 * (WALL_THICKNESS + BOUNDARY_DEPTH)
	var span_y: float = room_height + 2.0 * (WALL_THICKNESS + BOUNDARY_DEPTH)
	var specs := [
		[Vector2(0.0, -half_inner_h - BOUNDARY_DEPTH / 2.0), Vector2(span_x, BOUNDARY_DEPTH)],
		[Vector2(0.0, half_inner_h + BOUNDARY_DEPTH / 2.0), Vector2(span_x, BOUNDARY_DEPTH)],
		[Vector2(-half_inner_w - BOUNDARY_DEPTH / 2.0, 0.0), Vector2(BOUNDARY_DEPTH, span_y)],
		[Vector2(half_inner_w + BOUNDARY_DEPTH / 2.0, 0.0), Vector2(BOUNDARY_DEPTH, span_y)],
	]
	for spec in specs:
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = spec[1]
		shape.shape = rect
		shape.position = spec[0]
		bounds.add_child(shape)

# ============================================
# УПРАВЛЕНИЕ ДВЕРЯМИ
# ============================================
func _monitor_door(area: Area2D, enabled: bool) -> void:
	if Engine.is_in_physics_frame():
		area.set_deferred("monitoring",enabled)
	else:
		area.monitoring = enabled

func _set_door_state(direction: String, opened: bool) -> void:
	var door = doors[direction]
	if not door["exists"]:
		return
	
	var visual = door["visual"]
	var door_sprite: Sprite2D = door.get("sprite") as Sprite2D
	var blocker_shape = door["blocker_shape"]
	var trigger = door["trigger"]
	var lock_sensor = door.get("lock_sensor")
	
	if _is_door_locked(direction):
		visual.color = DOOR_LOCKED_COLOR
		if door_sprite != null:
			door_sprite.frame = 2
		blocker_shape.set_deferred("disabled", false)
		_monitor_door(trigger,false)
		if lock_sensor != null:
			_monitor_door(lock_sensor,true)
		return

	if lock_sensor != null:
		_monitor_door(lock_sensor,false)
	if opened:
		visual.color = DOOR_OPEN_COLOR
		if door_sprite != null:
			var was_closed := door_sprite.frame != 0
			door_sprite.frame = 0
			if was_closed and is_inside_tree():
				door_sprite.scale = Vector2(1.12, 0.88)
				var tw := door_sprite.create_tween()
				tw.tween_property(door_sprite, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		blocker_shape.set_deferred("disabled", true)
		_monitor_door(trigger,true)
	else:
		visual.color = DOOR_CLOSED_COLOR
		if door_sprite != null:
			door_sprite.frame = 1
		blocker_shape.set_deferred("disabled", false)
		_monitor_door(trigger,false)

## Заперта ли дверь прямо сейчас. Состояние замка живёт в MapGenerator,
## поэтому открытый ранее замок остаётся открытым при повторном входе.
func _is_door_locked(direction: String) -> bool:
	var lock_id := String(locked_doors.get(direction, ""))
	if lock_id == "":
		return false
	return not MapGenerator.is_lock_unlocked(lock_id)

## Открыть замок с указанным id в текущей комнате.
## Вызывается RoomManager, когда игрок подобрал соответствующий ключ.
func unlock_lock(lock_id: String) -> void:
	if lock_id == "":
		return
	for direction in locked_doors.keys():
		if String(locked_doors[direction]) != lock_id:
			continue
		locked_doors[direction] = ""
		_set_door_state(String(direction), doors_opened)

func _on_lock_sensor_entered(body: Node2D, direction: String) -> void:
	if _is_network_client():
		return
	if body.is_in_group("player") and body.get("is_dead") != true and _is_door_locked(direction):
		_unlock_nearby.call_deferred(direction,body)

func _unlock_nearby(direction: String, player: Node2D) -> void:
	if RoomManager.current_room == self and is_instance_valid(player) and player.get("is_dead") != true:
		try_unlock_door(direction)

## Попытаться открыть запертую дверь ключом из инвентаря игрока.
func try_unlock_door(direction: String) -> bool:
	var lock_id := String(locked_doors.get(direction, ""))
	if lock_id == "" or not _is_door_locked(direction):
		return false
	if GameManager.get_key_count() <= 0:
		GameManager.show_message("Дверь заперта: нужен ключ.")
		return false
	if not GameManager.spend_key():
		return false
	MapGenerator.unlock_lock(lock_id)
	unlock_lock(lock_id)
	preload("res://scripts/audio_event.gd").sfx(self, "door_unlock")
	var network := get_node_or_null("/root/NetworkManager")
	if network != null and network.has_method("host_unlock_lock"):
		network.host_unlock_lock(lock_id)
	GameManager.show_message("Ключ использован: дверь открыта.")
	return true

func open_doors() -> void:
	if doors_opened:
		return
	doors_opened = true
	if room_data.get("domain_type", "") == "BOSS":
		SoundManager.play_stage(false)
	for direction in doors:
		_set_door_state(direction, true)
	preload("res://scripts/audio_event.gd").sfx(self, "door_open")

func close_doors() -> void:
	if not doors_opened:
		return
	doors_opened = false
	for direction in doors:
		_set_door_state(direction, false)
	preload("res://scripts/audio_event.gd").sfx(self, "door_close")

# ============================================
# ПЕРЕХОД
# ============================================
func _on_door_trigger_entered(body: Node2D, direction: String) -> void:
	if body.is_in_group("player") and body.get("is_dead") != true and body.get("is_falling") != true:
		_transition_deferred.call_deferred(direction)

func _transition_deferred(direction: String) -> void:
	if RoomManager.current_room == self and doors_opened and not _is_door_locked(direction):
		RoomManager.transition_to_room(direction)

# ============================================
# ВРАГИ
# ============================================
func _spawn_enemies() -> void:
	if MapGenerator.is_room_cleared(room_position):
		active_enemies = 0
		_room_had_enemies = false
		return
	
	# В магазине и сокровищнице враги не появляются (включая fallback-спавн
	# по маркерам сцены, когда список врагов в данных пуст).
	var domain_type := String(room_data.get("domain_type", ""))
	if domain_type in ["SHOP", "TREASURE"]:
		active_enemies = 0
		_room_had_enemies = false
		return
	
	active_enemies = 0
	
	if room_data.has("enemies") and (domain_type != "" or not room_data["enemies"].is_empty()):
		for enemy_data in room_data["enemies"]:
			var world_pos: Vector2
			
			if enemy_data.has("grid_x") and enemy_data.has("grid_y"):
				var grid_pos = Vector2i(enemy_data["grid_x"], enemy_data["grid_y"])
				world_pos = grid_to_world(grid_pos)
				if String(enemy_data.get("type", "")) == "boss":
					# Босс всегда появляется строго по центру комнаты.
					world_pos = grid_to_world(Vector2i(grid_size.x / 2, grid_size.y / 2))
			elif enemy_data.has("x") and enemy_data.has("y"):
				world_pos = Vector2(enemy_data["x"], enemy_data["y"])
			else:
				continue
			
			var enemy_type = enemy_data.get("type", "normal")
			var scene: PackedScene = null
			if enemy_type == "boss":
				scene = boss_scene_for_floor(MapGenerator.floor_index)
			elif enemy_scenes.has(enemy_type):
				scene = enemy_scenes[enemy_type]
			else:
				push_warning("⚠️ Unknown enemy type: ", enemy_type, ", using normal")
				enemy_type = "normal"
				scene = enemy_scenes[enemy_type]
			if scene == null:
				continue
			var enemy = scene.instantiate()
			enemy.global_position = world_pos
			enemy.persistent_death = true
			
			# ⭐ УСТАНАВЛИВАЕМ ЗАДЕРЖКУ ДЕЙСТВИЙ
			enemy.set_action_delay(0.5)
			
			add_child(enemy)
			_register_enemy_network(enemy)
			active_enemies += 1
			
	else:
		if enemy_scene:
			var spawn_markers = enemy_spawn_points.get_children().filter(func(s): return s is Marker2D)
			
			if not spawn_markers.is_empty():
				for spawn in spawn_markers:
					var enemy = enemy_scene.instantiate()
					enemy.global_position = spawn.global_position
					enemy.persistent_death = true
					
					# ⭐ УСТАНАВЛИВАЕМ ЗАДЕРЖКУ ДЕЙСТВИЙ
					enemy.set_action_delay(0.5)
					
					add_child(enemy)
					_register_enemy_network(enemy)
					active_enemies += 1
			else:
				var enemy_count = 3
				var used_positions = []
				
				for i in range(enemy_count):
					var grid_pos = get_random_grid_position_excluding(used_positions)
					var world_pos = grid_to_world(grid_pos)
					
					var enemy = enemy_scene.instantiate()
					enemy.global_position = world_pos
					enemy.persistent_death = true
					
					# ⭐ УСТАНАВЛИВАЕМ ЗАДЕРЖКУ ДЕЙСТВИЙ
					enemy.set_action_delay(0.5)
					
					add_child(enemy)
					_register_enemy_network(enemy)
					active_enemies += 1
					
					used_positions.append(grid_pos)
	
	_room_had_enemies = active_enemies > 0
	
	if active_enemies > 0:
		doors_opened = false
		for direction in doors:
			_set_door_state(direction, false)

## Присваивает врагу сетевой id и на клиенте сразу переводит его в режим
## зеркала: позиции и здоровье придут от хоста.
func _register_enemy_network(enemy: Node) -> void:
	if enemy == null:
		return
	enemy.set("network_id", _next_enemy_network_id)
	_next_enemy_network_id += 1
	if _is_network_client() and enemy.has_method("set_network_mirror"):
		enemy.set_network_mirror(true)

## Динамический призыв врага (атака босса). Враг сразу учитывается в
## active_enemies, поэтому комната не откроется, пока его не убьют.
func summon_enemy(enemy_type: String, cell: Vector2i) -> Node2D:
	if not is_valid_grid_pos(cell):
		return null
	var scene := _scene_for_enemy_type(enemy_type)
	if scene == null:
		return null
	var enemy = scene.instantiate()
	enemy.global_position = grid_to_world(cell)
	enemy.persistent_death = true
	enemy.add_to_group("summoned_minion")
	enemy.set_action_delay(0.5)
	add_child(enemy)
	_register_enemy_network(enemy)
	active_enemies += 1
	_room_had_enemies = true
	return enemy

## Инструменты разработчика: спавн любого врага, включая боссов, в свободной
## клетке рядом с игроком. Возвращает созданного врага или null.
func spawn_debug_enemy(enemy_type: String, cell: Vector2i = Vector2i(-1, -1)) -> Node2D:
	var scene := _scene_for_enemy_type(enemy_type)
	if scene == null:
		return null
	if not is_valid_grid_pos(cell):
		cell = _debug_spawn_cell()
	var enemy = scene.instantiate()
	enemy.global_position = grid_to_world(cell)
	enemy.persistent_death = true
	enemy.set_action_delay(0.5)
	add_child(enemy)
	_register_enemy_network(enemy)
	active_enemies += 1
	_room_had_enemies = true
	return enemy

## Сцена врага по строковому id: обычные типы, "boss" (по этажу) и boss1..3.
func _scene_for_enemy_type(enemy_type: String) -> PackedScene:
	if enemy_type == "boss":
		return boss_scene_for_floor(MapGenerator.floor_index)
	if enemy_type.begins_with("boss"):
		var suffix := enemy_type.substr(4)
		if suffix.is_valid_int():
			var boss_scene: PackedScene = boss_scenes.get(int(suffix), null)
			return boss_scene
	return enemy_scenes.get(enemy_type, null)

## Клетка в 2–4 шагах от игрока, не занятая дверьми и границей комнаты.
func _debug_spawn_cell() -> Vector2i:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return get_random_grid_position()
	var player_cell := world_to_grid(to_local(player.global_position))
	var candidates := get_spawnable_grid_positions([player_cell])
	var near: Array[Vector2i] = []
	for cell in candidates:
		var distance := maxi(absi(cell.x - player_cell.x), absi(cell.y - player_cell.y))
		if distance >= 2 and distance <= 4:
			near.append(cell)
	if near.is_empty():
		near = candidates
	if near.is_empty():
		return nearest_floor_cell(Vector2i(grid_size.x / 2, grid_size.y / 2))
	return near[randi() % near.size()]

# ============================================
# ПРЕПЯТСТВИЯ
# ============================================
## Препятствия не зависят от статуса «комната зачищена»: они остаются в комнате
## навсегда и восстанавливаются при каждом входе в неё.
func _spawn_obstacles() -> void:
	if room_data.has("obstacles") and not room_data["obstacles"].is_empty():
		for obstacle_data in room_data["obstacles"]:
			var world_pos: Vector2
			# Если есть координаты сетки — конвертируем
			if obstacle_data.has("grid_x") and obstacle_data.has("grid_y"):
				var grid_pos = Vector2i(obstacle_data["grid_x"], obstacle_data["grid_y"])
				world_pos = grid_to_world(grid_pos)
			elif obstacle_data.has("x") and obstacle_data.has("y"):
				world_pos = Vector2(obstacle_data["x"], obstacle_data["y"])
			else:
				continue

			_spawn_obstacle(obstacle_data["type"], world_pos)

func _spawn_obstacle(type: String, position: Vector2) -> void:
	if not obstacle_scenes.has(type):
		push_warning("Unknown obstacle type: ", type)
		return
	
	var scene = obstacle_scenes[type]
	var obstacle = scene.instantiate()
	var theme := _theme_index()
	if THEMED_OBSTACLE_TEXTURES.has(theme):
		var overrides: Dictionary = THEMED_OBSTACLE_TEXTURES[theme]
		if overrides.has(type):
			var sp := obstacle.get_node_or_null("Sprite2D") as Sprite2D
			if sp != null:
				sp.texture = overrides[type]
	obstacle.global_position = position
	obstacle_container.add_child(obstacle)

# ============================================
# ИНТЕРАКТИВНЫЙ КОНТЕНТ КОМНАТ
# ============================================
## Ключи, сундуки, товары магазина и торговец.
## Уже собранные ключи и забранные предметы не возрождаются.
func _spawn_features() -> void:
	for key_data in room_data.get("keys", []):
		if not (key_data is Dictionary):
			continue
		var key_id := String(key_data.get("key_id", ""))
		if MapGenerator.is_key_collected(key_id):
			continue
		_spawn_feature("key", key_data, _cell_from_data(key_data))

	for item_data in room_data.get("items", []):
		if not (item_data is Dictionary):
			continue
		var item_id := String(item_data.get("item_id", ""))
		if MapGenerator.is_item_claimed(item_id):
			continue
		var kind := String(item_data.get("kind", "item"))
		var feature_kind := "chest"
		if kind == "shop_good":
			feature_kind = "shop_good"
		elif kind == "shop_key":
			feature_kind = "shop_key"
		elif kind == "pickup":
			feature_kind = "pickup"
		_spawn_feature(feature_kind, item_data, _cell_from_data(item_data))

	for npc_data in room_data.get("npcs", []):
		if not (npc_data is Dictionary):
			continue
		_spawn_feature("shop_npc", npc_data, _cell_from_data(npc_data))

func _cell_from_data(data: Dictionary) -> Vector2i:
	return Vector2i(int(data.get("grid_x", -1)), int(data.get("grid_y", -1)))

func _spawn_feature(kind: String, data: Dictionary, cell: Vector2i) -> Node2D:
	if not is_valid_grid_pos(cell):
		return null
	var feature := RoomFeature.new()
	feature.name = "Feature_%s_%d_%d" % [kind, cell.x, cell.y]
	feature.position = grid_to_world(cell)
	feature.setup(kind, data)
	# id строится из позиции комнаты и порядкового номера: хост и клиент
	# генерируют одинаковый набор объектов, поэтому id совпадают.
	feature.uid = "f%d_%d_%d_%s_%d" % [
		MapGenerator.floor_index, room_position.x, room_position.y, kind, features.size(),
	]
	add_child(feature)
	features.append(feature)
	return feature

## Динамический сундук из награды за убийство/зачистку комнаты.
## Сундук сразу записывается в room_data, чтобы пережить выгрузку комнаты:
## при возвращении _spawn_features() восстановит его по сохранённой координате,
## а открытый сундук будет пропущен через MapGenerator.claimed_items.
func spawn_reward_chest_at(local_pos: Vector2) -> Node2D:
	var cell := world_to_grid(local_pos)
	if not is_valid_grid_pos(cell):
		cell = get_random_grid_position_excluding([])

	if not room_data.has("items") or not (room_data["items"] is Array):
		room_data["items"] = []
	var items_data: Array = room_data["items"]
	var ordinal: int = items_data.size()
	var payload := {
		"item_id": "reward_f%d_%d_%d_%03d" % [
			MapGenerator.floor_index, room_position.x, room_position.y, ordinal,
		],
		"kind": "item",
		"grid_x": cell.x,
		"grid_y": cell.y,
		"value": 1,
		"rarity": "common",
	}
	items_data.append(payload)
	return _spawn_feature("chest", payload, cell)

## В комнате босса после зачистки появляется портал на следующий этаж.
func _ensure_boss_stairs() -> void:
	if String(room_data.get("domain_type", "")) != "BOSS":
		return
	if active_enemies > 0:
		return
	_spawn_stairs()

func _spawn_stairs() -> void:
	if _stairs_spawned:
		return
	_stairs_spawned = true
	var cell := nearest_floor_cell(Vector2i(grid_size.x / 2, grid_size.y / 2))
	_stairs_cell = cell
	var feature := _spawn_feature("stairs", {"stairs": "next_floor"}, cell)
	if feature != null:
		var network := get_node_or_null("/root/NetworkManager")
		if network != null and network.has_method("is_host") and network.is_host() \
				and network.has_method("host_feature_spawned"):
			network.host_feature_spawned("stairs", {"stairs": "next_floor"}, cell, feature.uid)

## После победы над боссом на пол падает предмет (в кооперативе — два).
## Дроп лежит по центру комнаты ниже портала и сохраняется в room_data,
## поэтому не пропадает при выходе из комнаты и возвращении.
func _spawn_boss_loot() -> void:
	if _boss_loot_spawned:
		return
	if String(room_data.get("domain_type", "")) != "BOSS":
		return
	# Клиент получает дроп отдельным событием от хоста.
	if _is_network_client():
		return
	_boss_loot_spawned = true
	room_data["boss_loot_spawned"] = true
	var network := get_node_or_null("/root/NetworkManager")
	var count := 2 if network != null and network.has_method("is_coop") and network.is_coop() else 1
	var center := nearest_floor_cell(Vector2i(grid_size.x / 2, grid_size.y / 2))
	# Ориентируемся на фактическую клетку портала: в комнате с препятствиями
	# «центр» мог сместиться, а лут должен лежать именно под порталом.
	var anchor := _stairs_cell if _stairs_cell != Vector2i(-1, -1) else center
	var cells: Array[Vector2i] = []
	if count <= 1:
		cells.append(nearest_floor_cell(anchor + Vector2i(0, 2)))
	else:
		cells.append(nearest_floor_cell(anchor + Vector2i(-1, 2)))
		cells.append(nearest_floor_cell(anchor + Vector2i(1, 2)))
	if not room_data.has("items") or not (room_data["items"] is Array):
		room_data["items"] = []
	var items_data: Array = room_data["items"]
	for i in range(cells.size()):
		var cell: Vector2i = cells[i]
		var item_id := Items.random_item_id()
		var claim_id := "boss_loot_%d_%d_%d_%d" % [
			MapGenerator.floor_index, room_position.x, room_position.y, i,
		]
		var payload := {
			"item_id": claim_id,
			"kind": "pickup",
			"reward_item_id": item_id,
			"grid_x": cell.x,
			"grid_y": cell.y,
		}
		items_data.append(payload)
		var feature := _spawn_feature("pickup", payload, cell)
		if feature != null and network != null and network.has_method("is_host") \
				and network.is_host() and network.has_method("host_feature_spawned"):
			network.host_feature_spawned("pickup", payload, cell, feature.uid)

## Возрождение погибших к победе над боссом (кооператив).
func _revive_fallen_players() -> void:
	var network := get_node_or_null("/root/NetworkManager")
	if network != null and network.has_method("is_coop") and network.is_coop():
		if network.has_method("revive_players"):
			network.revive_players()

# ============================================
# СМЕРТЬ ВРАГА
# ============================================
func on_enemy_died() -> void:
	active_enemies = max(0, active_enemies - 1)
	
	if active_enemies <= 0:
		MapGenerator.mark_room_cleared(room_position)
		open_doors()
		_ensure_boss_stairs()
		_spawn_boss_loot()
		_revive_fallen_players()
		if _room_had_enemies and not _clear_reward_granted:
			_clear_reward_granted = true
			RoomManager.grant_room_clear_reward(room_position, -1.0, _flawless)

# ============================================
# СПАВН ИГРОКА
# ============================================
## side — сторона комнаты, у двери которой должен появиться игрок.
## "" — центр комнаты.
func get_door_spawn_position(side: String) -> Vector2:
	if side == "":
		return get_center_spawn_position()
	if not shape_mode:
		return to_global(RoomGrid.door_spawn_position(side))
	var raw_cells: Variant = room_data.get("door_cells", {})
	if not (raw_cells is Dictionary) or not (raw_cells as Dictionary).has(side):
		return get_center_spawn_position()
	var raw: Dictionary = (raw_cells as Dictionary)[side]
	var cell := Vector2i(int(raw.get("grid_x", grid_size.x / 2)), int(raw.get("grid_y", 1)))
	var point := grid_to_world(cell)
	# У нестандартной комнаты между полом и внешней границей есть целая
	# клетка стены, поэтому отступаем от внутренней кромки этой стены.
	var inner_edge := cell_size + RoomGrid.DOOR_SPAWN_OFFSET
	match side:
		"up":
			point.y = -room_height / 2.0 + inner_edge
		"down":
			point.y = room_height / 2.0 - inner_edge
		"left":
			point.x = -room_width / 2.0 + inner_edge
		"right":
			point.x = room_width / 2.0 - inner_edge
	return to_global(point)

## Совместимость со старым кодом: аргумент — сторона появления.
func get_spawn_position(side: String) -> Vector2:
	return get_door_spawn_position(side)

# ============================================
# СЕТЕВАЯ СИНХРОНИЗАЦИЯ КОМНАТЫ
# ============================================
## Враги, появившиеся во время боя (призыв summoner'а, добавки босса),
## получают сетевой id при первом снапшоте: клиент создаёт их зеркалами.
func _ensure_enemy_network_ids() -> void:
	for child in get_children():
		if not (child is Node2D) or not child.is_in_group("enemy"):
			continue
		if int(child.get("network_id")) > 0:
			continue
		child.set("network_id", _next_enemy_network_id)
		_next_enemy_network_id += 1

## Враги текущей комнаты в стабильном порядке сетевых id.
func network_enemy_states() -> Array:
	_ensure_enemy_network_ids()
	var result: Array = []
	for child in get_children():
		if not (child is Node2D) or not child.is_in_group("enemy"):
			continue
		if int(child.get("network_id")) <= 0:
			continue
		var health = child.get("health")
		if health == null:
			continue
		result.append({
			"id": int(child.get("network_id")),
			"scene": String(child.scene_file_path),
			"pos": (child as Node2D).global_position,
			"rot": (child as Node2D).rotation,
			"hp": int(health.current_health),
			"max_hp": int(health.max_health),
			"respawning": bool(child.get("is_respawning")),
		})
		var cue: Variant = child.network_cue() if child.has_method("network_cue") else null
		if cue != null:
			result.back()["cue"] = cue
		if child.get("sprite") != null:
			result.back()["pose"] = child.sprite.transform
			result.back()["tint"] = child.sprite.modulate
	result.sort_custom(func(a, b): return int(a["id"]) < int(b["id"]))
	return result

## Хост собирает состояния снарядов и эффектов для клиента.
func network_projectile_states() -> Array:
	var result: Array = []
	for child in get_tree().get_nodes_in_group("network_projectile"):
		if not (child is Node2D):
			continue
		if not is_ancestor_of(child):
			continue
		var visual: Dictionary = {}
		if child.has_method("network_visual"):
			visual = child.network_visual()
		result.append({
			"id": child.get_instance_id(),
			"pos": (child as Node2D).global_position,
			"rot": (child as Node2D).rotation,
			"kind": String(visual.get("kind", "bullet")),
			"radius": float(visual.get("radius", 6.0)),
			"color": visual.get("color", Color(0.8, 0.4, 1.0)),
		})
	return result

## Клиент применяет снапшот врагов: недостающих создаёт, лишних убирает.
func network_apply_enemies(entries: Array) -> void:
	# Одно индексирование вместо обхода всех детей для каждого врага в пакете.
	var remaining: Dictionary[int,Node2D] = {}
	for child in get_children():
		if child is Node2D and child.is_in_group("enemy") and not child.is_queued_for_deletion():
			var id := int(child.get("network_id"))
			if id > 0:
				remaining[id] = child
	var alive: Dictionary = {}
	for entry in entries:
		if not entry is Dictionary:
			continue
		var nid := int(entry.get("id",0))
		if nid <= 0 or alive.has(nid):
			continue
		var enemy: Node2D = remaining.get(nid)
		if not enemy:
			var scene := _mirror_scene(String(entry.get("scene","")))
			if not scene:
				continue
			enemy = scene.instantiate()
			enemy.set("network_id",nid)
			add_child(enemy)
			enemy.set_network_mirror(true)
		remaining.erase(nid)
		enemy.network_apply_state(entry)
		alive[nid] = true
		_next_enemy_network_id = maxi(_next_enemy_network_id,nid+1)
	for old in remaining.values():
		old.queue_free()
	active_enemies = alive.size()
	if active_enemies == 0:
		_room_had_enemies = false

func _mirror_scene(path: String) -> PackedScene:
	# Принимаем только те сцены, которые действительно зарегистрированы в комнате.
	for catalog in [enemy_scenes,boss_scenes]:
		for scene in catalog.values():
			if scene and scene.resource_path == path:
				return scene
	return null

## Клиент применяет снапшот снарядов. Для них создаются лёгкие визуальные
## копии: урон и столкновения считает только хост.
func network_apply_projectiles(entries: Array) -> void:
	var seen: Dictionary = {}
	for entry in entries:
		if not (entry is Dictionary):
			continue
		var pid := int(entry.get("id", 0))
		if pid == 0:
			continue
		seen[pid] = true
		var visual: Node2D = _network_projectiles.get(pid)
		if not is_instance_valid(visual):
			visual = preload("res://scripts/network_projectile_visual.gd").new()
			add_child(visual)
			_network_projectiles[pid] = visual
		visual.set_network_target(entry.get("pos", Vector2.ZERO), float(entry.get("rot", 0.0)))
		visual.setup(
			String(entry.get("kind", "bullet")),
			float(entry.get("radius", 6.0)),
			entry.get("color", Color(0.8, 0.4, 1.0))
		)
	for pid in _network_projectiles.keys():
		if seen.has(pid):
			continue
		var visual = _network_projectiles[pid]
		if is_instance_valid(visual):
			visual.queue_free()
		_network_projectiles.erase(pid)

func network_set_doors(open: bool) -> void:
	_network_state_received = true
	_network_doors_open = open
	if open:
		if not doors_opened:
			open_doors()
	elif doors_opened:
		close_doors()

func network_find_feature(uid: String) -> Node:
	if uid == "":
		return null
	for feature in features:
		if is_instance_valid(feature) and String(feature.uid) == uid:
			return feature
	return null

func network_feature_opened(uid: String, item_id: String) -> void:
	var feature := network_find_feature(uid)
	if feature != null and feature.has_method("network_open"):
		feature.network_open(item_id)

func network_feature_loot_taken(uid: String) -> void:
	var feature := network_find_feature(uid)
	if feature != null and feature.has_method("network_take_loot"):
		feature.network_take_loot()

func network_feature_removed(uid: String) -> void:
	var feature := network_find_feature(uid)
	if feature != null:
		# Повторяем локальные пометки, чтобы при возвращении в комнату
		# забранный предмет или ключ не появился снова.
		var item_id := String(feature.data.get("item_id", ""))
		if String(feature.feature_kind) == "key":
			var key_id := String(feature.data.get("key_id", ""))
			var lock_id := String(feature.data.get("lock_id", ""))
			if key_id != "":
				MapGenerator.collect_key(key_id, lock_id)
			RoomManager.on_key_collected(lock_id)
		else:
			MapGenerator.mark_item_claimed(item_id)
		features.erase(feature)
		feature.queue_free()

## Полное состояние интерактивных объектов комнаты для клиента.
## Host-authoritative: клиент не решает, что открыто и что уже забрано.
func network_feature_states() -> Array:
	var result: Array = []
	for feature in features:
		if not is_instance_valid(feature):
			continue
		var grid := world_to_grid(feature.position)
		var opened := false
		var loot_available := false
		var loot_item := ""
		if feature.has_method("is_opened"):
			opened = bool(feature.is_opened())
		if feature.has_method("is_loot_available"):
			loot_available = bool(feature.is_loot_available())
		if feature.has_method("loot_item_id"):
			loot_item = String(feature.loot_item_id())
		result.append({
			"uid": String(feature.uid),
			"kind": String(feature.feature_kind),
			"data": feature.data.duplicate(true),
			"grid_x": grid.x,
			"grid_y": grid.y,
			"opened": opened,
			"loot_available": loot_available,
			"loot_item_id": loot_item,
			"used": bool(feature.get("_used")),
		})
	return result

## Клиент применяет список объектов: недостающие создаёт, лишние убирает,
## открытые сундуки и забранный лут приводит к состоянию хоста.
func network_apply_feature_states(entries: Array) -> void:
	var seen: Dictionary = {}
	for entry in entries:
		if not (entry is Dictionary):
			continue
		var uid := String(entry.get("uid", ""))
		if uid == "":
			continue
		seen[uid] = true
		var feature := network_find_feature(uid)
		if feature == null:
			var cell := Vector2i(int(entry.get("grid_x", -1)), int(entry.get("grid_y", -1)))
			var data: Dictionary = entry.get("data", {})
			feature = _spawn_feature(String(entry.get("kind", "pickup")), data, cell)
			if feature != null:
				feature.uid = uid
		if feature == null:
			continue
		if bool(entry.get("opened", false)) and feature.has_method("network_open"):
			feature.network_open(String(entry.get("loot_item_id", "")))
		if not bool(entry.get("loot_available", true)) and feature.has_method("network_take_loot"):
			feature.network_take_loot()
	for feature in features.duplicate():
		if not is_instance_valid(feature):
			continue
		if not seen.has(String(feature.uid)):
			features.erase(feature)
			feature.queue_free()

## Динамический объект, созданный хостом (боссовый дроп, награда).
func network_spawn_feature(kind: String, data: Dictionary, cell: Vector2i,
		uid: String = "") -> Node2D:
	var feature := _spawn_feature(kind, data, cell)
	if feature != null:
		if uid != "":
			# Uid хоста должен совпадать: по нему приходят открытие/подбор.
			feature.uid = uid
		# Портал не хранится в списке предметов: при повторном входе хост
		# пришлёт его заново вместе с полным списком объектов комнаты.
		if kind == "pickup" or kind == "chest":
			var items_data = room_data.get("items", null)
			if items_data is Array and not items_data.has(data):
				items_data.append(data)
	return feature

func network_open_lock(lock_id: String) -> void:
	if lock_id == "":
		return
	MapGenerator.unlock_lock(lock_id)
	unlock_lock(lock_id)
	preload("res://scripts/audio_event.gd").sfx(self, "door_unlock")
