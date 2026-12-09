extends HitboxComponent

## Самонаводящаяся сфера второго босса.
##
## Сфера летит к игроку, плавно поворачивая вектор скорости. На повороте
## она немного теряет скорость и «дрейфует», поэтому от неё можно уйти
## резким рывком. При касании игрока или стены/камня сфера исчезает.
##
## Слой 32 слушает только hurtbox игрока (см. player.gd), поэтому сферы
## не задевают других врагов.

const BULLET_LAYER: int = 32
const LIFETIME: float = 7.0
const DEFAULT_RADIUS: float = 10.0
const DEFAULT_DAMAGE: int = 20

## Максимальная угловая скорость поворота (радиан в секунду).
const TURN_RATE: float = 2.6
## Насколько сильно сфера замедляется на крутом повороте (0..1).
const TURN_SPEED_DROP: float = 0.35
## Скорость восстановления после поворота.
const SPEED_RECOVERY: float = 0.9

var velocity: Vector2 = Vector2.ZERO
## Цель самонаведения. Если не задана, сфера ищет игрока в группе.
var homing_target: Node2D = null
var _speed: float = 0.0
var _max_speed: float = 0.0
var _life_left: float = LIFETIME
var _radius: float = DEFAULT_RADIUS
var _color: Color = Color(0.86, 0.35, 0.95, 1.0)
var _shape: CollisionShape2D = null

func setup(direction: Vector2, speed: float, bullet_damage: int, color: Color, radius: float = DEFAULT_RADIUS) -> void:
	velocity = direction.normalized() * maxf(speed, 1.0)
	_speed = maxf(speed, 1.0)
	_max_speed = _speed
	damage = bullet_damage
	_color = color
	_radius = radius
	if _shape != null and _shape.shape is CircleShape2D:
		(_shape.shape as CircleShape2D).radius = _radius
	queue_redraw()

func _init() -> void:
	# Слой/маска нужны сразу после new(): юнит-тесты проверяют их до первого кадра.
	collision_layer = BULLET_LAYER
	collision_mask = ProjectileWallRule.with_walls(2 | 16)
	monitoring = true
	monitorable = true
	z_index = 7
	add_to_group("enemy_bullet")

func _ready() -> void:
	_shape = CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = _radius
	_shape.shape = circle
	add_child(_shape)
	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)
	add_to_group("network_projectile")
	queue_redraw()

func network_visual() -> Dictionary:
	return {"kind": "orb", "radius": _radius, "color": _color}

func _physics_process(delta: float) -> void:
	var player: Node2D = null
	if is_instance_valid(homing_target):
		player = homing_target
	elif is_inside_tree():
		player = CombatTargets.nearest_alive_player(get_tree(), global_position)
	if player != null and velocity.length_squared() > 0.0001:
		var desired := player.global_position - global_position
		if desired.length_squared() > 0.01:
			desired = desired.normalized()
			var current := velocity.normalized()
			var angle := current.angle_to(desired)
			var max_turn := TURN_RATE * delta
			var turn := clampf(angle, -max_turn, max_turn)
			var new_dir := current.rotated(turn)
			# Чем круче поворот, тем сильнее сфера теряет скорость.
			var turn_ratio := clampf(absf(angle) / PI, 0.0, 1.0)
			var target_speed := _max_speed * (1.0 - TURN_SPEED_DROP * turn_ratio)
			_speed = move_toward(_speed, target_speed, _max_speed * SPEED_RECOVERY * delta)
			velocity = new_dir * _speed

	position += velocity * delta
	rotation = velocity.angle()
	_life_left -= delta
	if _life_left <= 0.0:
		queue_free()

func _draw() -> void:
	draw_circle(Vector2.ZERO, _radius + 5.0, Color(_color.r, _color.g, _color.b, 0.20))
	draw_circle(Vector2.ZERO, _radius + 2.0, Color(_color.r, _color.g, _color.b, 0.45))
	draw_circle(Vector2.ZERO, _radius, _color)
	draw_circle(Vector2(-_radius * 0.25, -_radius * 0.25), _radius * 0.45, Color(1, 1, 1, 0.85))
	draw_arc(Vector2.ZERO, _radius * 0.72, 0.0, TAU * 0.7, 18, Color(1, 1, 1, 0.55), 1.5)

func _on_area_entered(area: Area2D) -> void:
	var owner_node := area.get_owner()
	if owner_node != null and owner_node.is_in_group("player"):
		queue_free()

func _on_body_entered(body: Node2D) -> void:
	# Стены, невидимые границы и камни поглощают сферу.
	queue_free()
