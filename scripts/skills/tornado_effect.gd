extends Node2D
class_name TornadoEffect

## Летящий торнадо: тянет врагов к центру, несёт их вперёд и наносит
## стихийный урон ветра порциями раз в полсекунды.

const CELL: float = 64.0
const SPEED: float = 340.0
const TICK_INTERVAL: float = 0.5
const PULL_FORCE: float = 280.0
const CARRY_FORCE: float = 150.0

var user: Node2D = null
var direction: Vector2 = Vector2.RIGHT
var damage_per_second: int = 0
var elements: Array = []
var radius: float = 2.0 * CELL
var max_distance: float = 10.0 * CELL

var _traveled: float = 0.0
var _tick_left: float = TICK_INTERVAL
var _spin: float = 0.0
var _color: Color = Color.WHITE


func setup(tornado_user: Node2D, dir: Vector2, dps: int,
		tornado_elements: Array, tornado_radius: float, range_px: float) -> void:
	user = tornado_user
	direction = dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
	damage_per_second = maxi(0, dps)
	elements = tornado_elements.duplicate()
	radius = maxf(16.0, tornado_radius)
	max_distance = maxf(32.0, range_px)
	_color = Elements.blend(elements)


func _ready() -> void:
	z_index = 18
	queue_redraw()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(user):
		queue_free()
		return

	_spin += delta * 9.0
	var motion := direction * SPEED * delta
	var allowed := _wall_fraction(motion)
	global_position += motion * allowed
	_traveled += motion.length() * allowed

	_pull_enemies()

	_tick_left -= delta
	if _tick_left <= 0.0:
		_tick_left = TICK_INTERVAL
		_damage_tick()

	queue_redraw()
	if allowed < 0.999 or _traveled >= max_distance:
		queue_free()


func _wall_fraction(motion: Vector2) -> float:
	if motion.length_squared() <= 0.000001:
		return 1.0
	var space := get_world_2d().direct_space_state
	if space == null:
		return 1.0
	var query := PhysicsRayQueryParameters2D.create(
		global_position, global_position + motion, 128)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return 1.0
	var distance := global_position.distance_to(hit.position)
	return clampf(distance / motion.length(), 0.0, 1.0)


func _pull_enemies() -> void:
	var tree := get_tree()
	if tree == null:
		return
	for enemy in tree.get_nodes_in_group("enemy"):
		if not is_instance_valid(enemy) or not (enemy is Node2D):
			continue
		if enemy.get("is_respawning") == true:
			continue
		var health = enemy.get("health")
		if health != null and health.has_method("is_dead") and health.is_dead():
			continue
		var offset: Vector2 = (enemy as Node2D).global_position - global_position
		if offset.length() > radius:
			continue
		if not (enemy as Node2D).has_method("apply_knockback"):
			continue
		var force: Vector2
		if offset.length() < 28.0:
			force = direction * (CARRY_FORCE + 120.0)
		else:
			force = -offset.normalized() * PULL_FORCE + direction * CARRY_FORCE
		(enemy as Node2D).apply_knockback(force)


func _damage_tick() -> void:
	if damage_per_second <= 0:
		return
	var tree := get_tree()
	if tree == null:
		return
	var targets: Array = []
	for enemy in tree.get_nodes_in_group("enemy"):
		if not is_instance_valid(enemy) or not (enemy is Node2D):
			continue
		if enemy.get("is_respawning") == true:
			continue
		var health = enemy.get("health")
		if health != null and health.has_method("is_dead") and health.is_dead():
			continue
		if (enemy as Node2D).global_position.distance_to(global_position) <= radius:
			targets.append(enemy)

	var amount := maxi(1, int(round(float(damage_per_second) * TICK_INTERVAL)))
	for enemy in targets:
		ElementalReactions.apply_attack(enemy as Node2D, elements, amount, targets, user)


func _draw() -> void:
	for i in range(3):
		var ring_radius := radius * (0.32 + 0.24 * float(i))
		var start := _spin * (1.0 + 0.25 * float(i))
		var alpha := 0.75 - 0.16 * float(i)
		draw_arc(Vector2.ZERO, ring_radius, start, start + PI * 1.35,
			28, Color(_color.r, _color.g, _color.b, alpha), 4.0, true)
	draw_circle(Vector2.ZERO, radius * 0.14,
		Color(_color.r, _color.g, _color.b, 0.35))
