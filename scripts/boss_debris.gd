extends HitboxComponent

## Падающий кусок микросхемы из атаки «Рычание» третьего босса.
##
## Сначала на полу/потолке мигает предупреждение, затем обломок падает вниз.
## Во время предупреждения хитбокс выключен, поэтому стоять под маркером
## безопасно до самого падения. Камень или стена останавливают обломок.

const BULLET_LAYER: int = 32
const WALL_LAYER: int = 16 | 128
const DEFAULT_WARNING_TIME: float = 0.5
const FALL_SPEED: float = 760.0
const CHIP_RADIUS: float = 13.0
const DEFAULT_DAMAGE: int = 20

var _warning_left: float = DEFAULT_WARNING_TIME
var _falling: bool = false
var _spin: float = 0.0
var _color: Color = Color(0.35, 1.0, 0.72, 1.0)
var _top_y: float = 0.0
var _floor_y: float = 0.0

func _init() -> void:
	collision_layer = BULLET_LAYER
	collision_mask = 2 | WALL_LAYER
	# Пока мигает предупреждение, обломок не должен наносить урон.
	monitoring = false
	monitorable = false
	z_index = 8
	add_to_group("enemy_debris")
	_top_y = -RoomGrid.ROOM_HEIGHT * 0.5 + RoomGrid.WALL_THICKNESS + CHIP_RADIUS + 6.0
	_floor_y = RoomGrid.ROOM_HEIGHT * 0.5 - RoomGrid.WALL_THICKNESS - CHIP_RADIUS
	position.y = _top_y

func setup(local_x: float, fall_damage: int, warning_time: float = DEFAULT_WARNING_TIME) -> void:
	position.x = local_x
	position.y = _top_y
	damage = fall_damage
	_warning_left = maxf(0.05, warning_time)
	queue_redraw()

func _ready() -> void:
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = CHIP_RADIUS
	shape.shape = circle
	add_child(shape)
	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)
	add_to_group("network_projectile")
	queue_redraw()

func network_visual() -> Dictionary:
	return {"kind": "debris", "radius": CHIP_RADIUS, "color": _color}

func _physics_process(delta: float) -> void:
	if _warning_left > 0.0:
		_warning_left -= delta
		queue_redraw()
		if _warning_left <= 0.0:
			_falling = true
			monitoring = true
			monitorable = true
			queue_redraw()
		return

	position.y += FALL_SPEED * delta
	_spin += delta * 5.0
	queue_redraw()
	if position.y >= _floor_y:
		queue_free()

func _on_area_entered(area: Area2D) -> void:
	var owner_node := area.get_owner()
	if owner_node != null and owner_node.is_in_group("player"):
		queue_free()

func _on_body_entered(_body: Node2D) -> void:
	# В маске только камни и стены комнаты.
	queue_free()

func _draw() -> void:
	if not _falling:
		var pulse := 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.018)
		var drop := _floor_y - _top_y
		draw_dashed_line(Vector2.ZERO, Vector2(0, drop),
			Color(1.0, 0.28, 0.38, 0.22 + 0.25 * pulse), 3.0, 14.0)
		draw_circle(Vector2.ZERO, 18.0 + 7.0 * pulse, Color(1.0, 0.3, 0.4, 0.14))
		draw_circle(Vector2.ZERO, 12.0, Color(1.0, 0.35, 0.45, 0.35))

	var angle := _spin if _falling else 0.0
	draw_set_transform(Vector2.ZERO, angle, Vector2.ONE)
	# Корпус микросхемы.
	draw_rect(Rect2(-CHIP_RADIUS, -CHIP_RADIUS, CHIP_RADIUS * 2.0, CHIP_RADIUS * 2.0),
		Color(0.10, 0.35, 0.30, 1.0), true)
	draw_rect(Rect2(-CHIP_RADIUS, -CHIP_RADIUS, CHIP_RADIUS * 2.0, CHIP_RADIUS * 2.0),
		_color, false, 2.0)
	# Контактные ножки.
	for i in range(3):
		var offset := -8.0 + i * 8.0
		draw_line(Vector2(offset, -CHIP_RADIUS), Vector2(offset, -CHIP_RADIUS - 6.0), _color, 2.0)
		draw_line(Vector2(offset, CHIP_RADIUS), Vector2(offset, CHIP_RADIUS + 6.0), _color, 2.0)
		draw_line(Vector2(-CHIP_RADIUS, offset), Vector2(-CHIP_RADIUS - 6.0, offset), _color, 2.0)
		draw_line(Vector2(CHIP_RADIUS, offset), Vector2(CHIP_RADIUS + 6.0, offset), _color, 2.0)
	# Ядро.
	draw_circle(Vector2.ZERO, 5.0, Color(1, 1, 1, 0.9))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
