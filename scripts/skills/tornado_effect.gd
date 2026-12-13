extends Node2D
class_name TornadoEffect

## Летящий торнадо: анимированный 6-кадровый 32-битный вихрь, тянет врагов
## к центру, несёт их вперёд и наносит стихийный урон ветра порциями.

const TEX_TORNADO: Texture2D = preload("res://sprites/vfx/tornado_vortex.png")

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
var _anim_time: float = 0.0
var _particle_timer: float = 0.0
var _color: Color = Color.WHITE
var _sprite: Sprite2D = null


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
	_sprite = Sprite2D.new()
	_sprite.name = "TornadoSprite"
	_sprite.texture = TEX_TORNADO
	_sprite.hframes = 6
	_sprite.vframes = 1
	_sprite.frame = 0
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var s := (radius * 2.05) / 64.0
	_sprite.scale = Vector2(s, s)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_sprite.material = mat
	add_child(_sprite)

	# Внутренний плотный слой без ADD для читаемости вихря
	var core := Sprite2D.new()
	core.name = "TornadoCore"
	core.texture = TEX_TORNADO
	core.hframes = 6
	core.vframes = 1
	core.frame = 2
	core.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	core.scale = Vector2(s * 0.65, s * 0.65)
	core.modulate = Color(1.0, 1.0, 1.0, 0.72)
	add_child(core)

	scale = Vector2(0.35, 0.35)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(user):
		queue_free()
		return

	_anim_time += delta
	if _sprite != null:
		_sprite.frame = int(_anim_time * 16.0) % 6
		_sprite.rotation += delta * 5.2
	var core := get_node_or_null("TornadoCore") as Sprite2D
	if core != null:
		core.frame = (int(_anim_time * 16.0) + 3) % 6
		core.rotation -= delta * 7.5

	var motion := direction * SPEED * delta
	var allowed := _wall_fraction(motion)
	global_position += motion * allowed
	_traveled += motion.length() * allowed

	_pull_enemies()

	_particle_timer -= delta
	if _particle_timer <= 0.0:
		_particle_timer = 0.06
		var parent := get_parent()
		if parent is Node2D:
			var ang := randf() * TAU
			var pos := global_position + Vector2(cos(ang), sin(ang)) * randf_range(radius * 0.3, radius * 0.85)
			SkillVisuals._spawn_pixel_bits(parent as Node2D, pos, _color, 2, 18.0, 0.22)

	_tick_left -= delta
	if _tick_left <= 0.0:
		_tick_left = TICK_INTERVAL
		_damage_tick()

	if allowed < 0.999 or _traveled >= max_distance:
		var parent := get_parent()
		if parent is Node2D:
			SkillVisuals.burst(parent as Node2D, global_position, _color, radius * 0.55, 0.28)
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
		var dist := offset.length()
		if dist > radius:
			continue
		if not (enemy as Node2D).has_method("apply_knockback"):
			continue
		var force: Vector2
		if dist < 28.0:
			force = direction * (CARRY_FORCE + 120.0)
		else:
			var radial := -offset.normalized() * PULL_FORCE * clampf(dist / radius, 0.45, 1.0)
			force = radial + direction * CARRY_FORCE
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
