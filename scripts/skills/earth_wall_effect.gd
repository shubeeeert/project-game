extends StaticBody2D
class_name EarthWallEffect

## Стена земли: секунду висит перед игроком, поворачиваясь за прицелом,
## затем летит вперёд, отталкивая врагов и нанося им урон.
##
## Слой 128 делает стену «стеной комнаты» для ProjectileWallRule: вражеские
## снаряды разбиваются о неё, как о стену комнаты.

const CELL: float = 64.0
const WIDTH: float = 3.0 * CELL
const THICKNESS: float = 16.0
const CHARGE_TIME: float = 1.0
const FLY_SPEED: float = 1500.0
const FLY_DISTANCE: float = 8.0 * CELL

var user: Node2D = null
var direction: Vector2 = Vector2.RIGHT
var damage: int = 0
var elements: Array = []

var _charging: bool = true
var _charge_left: float = CHARGE_TIME
var _traveled: float = 0.0
var _hit: Dictionary = {}
var _color: Color = Color.WHITE


func setup(wall_user: Node2D, wall_direction: Vector2, wall_damage: int,
		wall_elements: Array) -> void:
	user = wall_user
	direction = wall_direction.normalized() if wall_direction.length_squared() > 0.0001 else Vector2.RIGHT
	damage = maxi(0, wall_damage)
	elements = wall_elements.duplicate()
	_color = Elements.blend(elements)
	rotation = direction.angle() + PI * 0.5
	queue_redraw()


func _ready() -> void:
	collision_layer = 128
	collision_mask = 0
	z_index = 16
	var shape := RectangleShape2D.new()
	shape.size = Vector2(WIDTH, THICKNESS)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	add_child(collision)
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _charging:
		_update_charge(delta)
		return
	_update_flight(delta)


func _update_charge(delta: float) -> void:
	if not is_instance_valid(user):
		queue_free()
		return
	var aim = user.get("aim_direction")
	if aim is Vector2 and (aim as Vector2).length_squared() > 0.0001:
		direction = (aim as Vector2).normalized()
	global_position = user.global_position + direction * 64.0
	rotation = direction.angle() + PI * 0.5
	_charge_left -= delta
	if _charge_left <= 0.0:
		_charging = false
		_traveled = 0.0
		_hit.clear()
	queue_redraw()


func _update_flight(delta: float) -> void:
	var motion := direction * FLY_SPEED * delta
	var allowed := _wall_fraction(motion)
	global_position += motion * allowed
	_traveled += motion.length() * allowed
	_damage_enemies()
	queue_redraw()
	if allowed < 0.999 or _traveled >= FLY_DISTANCE:
		queue_free()


## Доля пути до стены комнаты. Своё тело исключаем: стена сама лежит на слое 128.
func _wall_fraction(motion: Vector2) -> float:
	if motion.length_squared() <= 0.000001:
		return 1.0
	var space := get_world_2d().direct_space_state
	if space == null:
		return 1.0
	var query := PhysicsRayQueryParameters2D.create(
		global_position, global_position + motion, 128, [get_rid()])
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return 1.0
	return clampf(global_position.distance_to(hit.position) / motion.length(), 0.0, 1.0)


func _damage_enemies() -> void:
	var tree := get_tree()
	if tree == null or damage <= 0:
		return
	var along := Vector2(-direction.y, direction.x)
	var targets: Array = []
	for enemy in tree.get_nodes_in_group("enemy"):
		if not is_instance_valid(enemy) or not (enemy is Node2D):
			continue
		if enemy.get("is_respawning") == true:
			continue
		var health = enemy.get("health")
		if health != null and health.has_method("is_dead") and health.is_dead():
			continue
		if _hit.has(enemy):
			continue
		var offset: Vector2 = (enemy as Node2D).global_position - global_position
		if absf(offset.dot(along)) > WIDTH * 0.5 + 24.0:
			continue
		if offset.dot(direction) < -40.0 or offset.dot(direction) > 64.0:
			continue
		_hit[enemy] = true
		targets.append(enemy)

	for enemy in targets:
		ElementalReactions.apply_attack(enemy as Node2D, elements, damage, targets, user)
		if is_instance_valid(enemy) and (enemy as Node2D).has_method("apply_knockback"):
			(enemy as Node2D).apply_knockback(direction * 800.0)


func _draw() -> void:
	var alpha := 1.0
	if _charging:
		alpha = 0.55 + 0.35 * clampf(_charge_left / CHARGE_TIME, 0.0, 1.0)
	var rect := Rect2(-WIDTH * 0.5, -THICKNESS * 0.5, WIDTH, THICKNESS)
	draw_rect(rect, Color(_color.r, _color.g, _color.b, alpha))
	draw_rect(rect, Color(1.0, 0.92, 0.75, alpha * 0.9), false, 2.0)
	for i in range(1, 6):
		var x := -WIDTH * 0.5 + WIDTH * float(i) / 6.0
		draw_line(Vector2(x, -THICKNESS * 0.35), Vector2(x, THICKNESS * 0.35),
			Color(0.35, 0.22, 0.12, alpha * 0.7), 2.0)
