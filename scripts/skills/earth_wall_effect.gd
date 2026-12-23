extends StaticBody2D
class_name EarthWallEffect

## Стена земли: три анимированных 32-битных кибер-базальтовых монолита.
## Секунду заряжается перед игроком, блокируя вражеские пули, затем стремительно
## летит вперёд, отбрасывая врагов и рассыпаясь каменным взрывом при ударе о стену.

const TEX_WALL_PILLAR: Texture2D = preload("res://sprites/abyss/frames/earth_wall_pillar.png")

const CELL: float = 64.0
const WIDTH: float = 3.0 * CELL
const THICKNESS: float = 18.0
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
var _segments: Array[Sprite2D] = []
var _anim_time: float = 0.0
var _dust_timer: float = 0.0


func setup(wall_user: Node2D, wall_direction: Vector2, wall_damage: int,
		wall_elements: Array) -> void:
	user = wall_user
	direction = wall_direction.normalized() if wall_direction.length_squared() > 0.0001 else Vector2.RIGHT
	damage = maxi(0, wall_damage)
	elements = wall_elements.duplicate()
	_color = Elements.blend(elements)
	rotation = direction.angle() + PI * 0.5


func _ready() -> void:
	collision_layer = 128
	collision_mask = 0
	z_index = 16
	var shape := RectangleShape2D.new()
	shape.size = Vector2(WIDTH, THICKNESS)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	add_child(collision)

	# 3 сегмента по 64px = ровно 192px (WIDTH)
	for i in range(3):
		var seg := Sprite2D.new()
		seg.name = "WallSegment_%d" % i
		seg.texture = TEX_WALL_PILLAR
		seg.hframes = 4
		seg.vframes = 1
		seg.frame = i % 4
		seg.position = Vector2((float(i) - 1.0) * CELL, 0.0)
		seg.scale = Vector2(1.02, 0.72)
		seg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(seg)
		_segments.append(seg)

	# Лёгкое выныривание из земли при появлении
	scale = Vector2(1.0, 0.25)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	var parent := get_parent()
	if parent is Node2D:
		SkillVisuals._spawn_pixel_bits(parent as Node2D, global_position, Color(0.88, 0.64, 0.34, 1.0), 8, 52.0, 0.28, false)


func _physics_process(delta: float) -> void:
	_anim_time += delta
	var frame_idx := int(_anim_time * 8.0) % 4
	for i in range(_segments.size()):
		var seg := _segments[i]
		if is_instance_valid(seg):
			seg.frame = (frame_idx + i) % 4
			if _charging:
				var charge_t := 1.0 - clampf(_charge_left / CHARGE_TIME, 0.0, 1.0)
				var pulse := 0.85 + 0.35 * sin(_anim_time * (10.0 + charge_t * 14.0))
				seg.modulate = Color(1.0, 0.92 + 0.08 * pulse, 0.82 + 0.18 * pulse, 0.78 + 0.22 * charge_t)
			else:
				seg.modulate = Color(1.15, 1.08, 0.96, 1.0)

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
		var parent := get_parent()
		if parent is Node2D:
			SkillVisuals.burst(parent as Node2D, global_position, Color(1.0, 0.84, 0.42, 1.0), 34.0, 0.22)
			SkillVisuals.camera_shake(parent, 5.5, 0.16)


func _update_flight(delta: float) -> void:
	var motion := direction * FLY_SPEED * delta
	var allowed := _wall_fraction(motion)
	global_position += motion * allowed
	_traveled += motion.length() * allowed
	_damage_enemies()

	_dust_timer -= delta
	if _dust_timer <= 0.0:
		_dust_timer = 0.03
		var parent := get_parent()
		if parent is Node2D:
			var along := Vector2(-direction.y, direction.x)
			for side: float in [-1.0, 0.0, 1.0]:
				SkillVisuals._spawn_pixel_bits(parent as Node2D, global_position + along * (side * 56.0),
					Color(0.86, 0.62, 0.32, 0.9), 1, 20.0, 0.20, false)

	if allowed < 0.999 or _traveled >= FLY_DISTANCE:
		_shatter()
		queue_free()


func _shatter() -> void:
	var parent := get_parent()
	if not (parent is Node2D):
		return
	var along := Vector2(-direction.y, direction.x)
	for side: float in [-1.0, 0.0, 1.0]:
		var pos: Vector2 = global_position + along * (side * 56.0)
		SkillVisuals.death_poof(parent as Node2D, pos, Color(0.86, 0.60, 0.32, 1.0), 68.0)
	SkillVisuals.camera_shake(parent, 6.5, 0.20)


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

	var parent := get_parent()
	for enemy in targets:
		ElementalReactions.apply_attack(enemy as Node2D, elements, damage, targets, user)
		if is_instance_valid(enemy):
			if (enemy as Node2D).has_method("apply_knockback"):
				(enemy as Node2D).apply_knockback(direction * 800.0)
			if parent is Node2D:
				SkillVisuals.hit_spark(parent as Node2D, (enemy as Node2D).global_position, Color(1.0, 0.82, 0.38, 1.0), 58.0)
	if not targets.is_empty() and parent is Node2D:
		SkillVisuals.camera_shake(parent, 5.0, 0.15)
