extends HitboxComponent

## Лазер третьего босса.
##
## Летит по прямой, отражается от стен и препятствий и исчезает, пройдя
## заданную дистанцию (по умолчанию 15 клеток) или задев игрока.
##
## Слой 32 слушает только hurtbox игрока (см. player.gd), поэтому лазер
## не задевает других врагов. Стены и камни ищутся отдельным лучом, чтобы
## получить нормаль поверхности для отскока.

const BULLET_LAYER: int = 32
const WALL_LAYER: int = 16 | 128
const SPEED: float = 820.0
const DEFAULT_RANGE_CELLS: float = 15.0
const CELL: float = 64.0
const HEAD_RADIUS: float = 7.0
const BEAM_LENGTH: float = 34.0
const BEAM_WIDTH: float = 5.0
const BOUNCE_OFFSET: float = 2.0

var velocity: Vector2 = Vector2.ZERO
var _distance_left: float = DEFAULT_RANGE_CELLS * CELL
var _color: Color = Color(1.0, 0.3, 0.5, 1.0)
var _bounces: int = 0

func _init() -> void:
	collision_layer = BULLET_LAYER
	# Только hurtbox игрока: враги и их снаряды не должны реагировать.
	collision_mask = 2
	monitoring = true
	monitorable = true
	z_index = 8
	add_to_group("enemy_laser")

func setup(direction: Vector2, laser_damage: int, color: Color,
		range_cells: float = DEFAULT_RANGE_CELLS) -> void:
	var dir := direction.normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.RIGHT
	velocity = dir * SPEED
	damage = laser_damage
	_color = color
	_distance_left = maxf(0.0, range_cells) * CELL
	rotation = dir.angle()
	queue_redraw()

func _ready() -> void:
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = HEAD_RADIUS
	shape.shape = circle
	add_child(shape)
	area_entered.connect(_on_area_entered)
	add_to_group("network_projectile")
	queue_redraw()

func network_visual() -> Dictionary:
	return {"kind": "laser", "radius": HEAD_RADIUS, "color": _color}

func _physics_process(delta: float) -> void:
	if _distance_left <= 0.0:
		queue_free()
		return
	var step := minf(SPEED * delta, _distance_left)
	if step <= 0.0:
		queue_free()
		return

	var dir := velocity.normalized()
	var from := global_position
	var to := from + dir * step
	var query := PhysicsRayQueryParameters2D.create(from, to, WALL_LAYER)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)

	if hit.is_empty():
		global_position = to
		_distance_left -= step
	else:
		var hit_pos: Vector2 = hit.position
		var normal: Vector2 = hit.normal
		var moved := from.distance_to(hit_pos)
		_distance_left -= moved
		global_position = hit_pos
		_apply_bounce(normal)
		# Чуть-чуть отступаем от поверхности, чтобы луч не попал в неё снова.
		global_position += velocity.normalized() * BOUNCE_OFFSET
		_distance_left -= BOUNCE_OFFSET

	if _distance_left <= 0.0:
		queue_free()

## Отражает лазер от поверхности с заданной нормалью.
## Выделено отдельно, чтобы поведение отскока можно было проверить в тестах.
func _apply_bounce(normal: Vector2) -> void:
	if normal.length_squared() < 0.0001:
		return
	var dir := velocity.normalized().bounce(normal.normalized()).normalized()
	if dir == Vector2.ZERO:
		dir = -velocity.normalized()
	velocity = dir * SPEED
	rotation = dir.angle()
	_bounces += 1
	queue_redraw()

func _on_area_entered(area: Area2D) -> void:
	var owner_node := area.get_owner()
	if owner_node != null and owner_node.is_in_group("player"):
		queue_free()

func _draw() -> void:
	# Хвост светится, голова — яркая точка. Луч летит «головой вперёд».
	var tail := Vector2(-BEAM_LENGTH, 0)
	draw_line(tail, Vector2.ZERO, Color(_color.r, _color.g, _color.b, 0.18), BEAM_WIDTH * 4.0)
	draw_line(tail, Vector2.ZERO, Color(_color.r, _color.g, _color.b, 0.45), BEAM_WIDTH * 2.2)
	draw_line(tail, Vector2.ZERO, _color, BEAM_WIDTH)
	draw_line(tail * 0.75, Vector2.ZERO, Color(1, 1, 1, 0.85), BEAM_WIDTH * 0.35)
	draw_circle(Vector2.ZERO, HEAD_RADIUS + 3.0, Color(_color.r, _color.g, _color.b, 0.30))
	draw_circle(Vector2.ZERO, HEAD_RADIUS, _color)
	draw_circle(Vector2.ZERO, HEAD_RADIUS * 0.45, Color(1, 1, 1, 0.9))
