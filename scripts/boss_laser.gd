extends HitboxComponent

## Лазер третьего босса с 32-битным плазменным спрайтом и искрами при каждом отскоке.

const TEX_LASER: Texture2D = preload("res://sprites/abyss/frames/boss_laser_beam.png")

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
var _sprite: Sprite2D = null
var _anim_time: float = 0.0

func _init() -> void:
	collision_layer = BULLET_LAYER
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
	if _sprite != null:
		_sprite.modulate = _color.lightened(0.15)

func _ready() -> void:
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = HEAD_RADIUS
	shape.shape = circle
	add_child(shape)

	_sprite = Sprite2D.new()
	_sprite.name = "LaserSprite"
	_sprite.texture = TEX_LASER
	_sprite.hframes = 4
	_sprite.vframes = 1
	_sprite.frame = 0
	_sprite.position = Vector2(-20.0, 0.0)
	_sprite.scale = Vector2(1.1, 1.1)
	_sprite.modulate = _color.lightened(0.15)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_sprite.material = mat
	add_child(_sprite)

	area_entered.connect(_on_area_entered)
	add_to_group("network_projectile")

func network_visual() -> Dictionary:
	return {"kind": "laser", "radius": HEAD_RADIUS, "color": _color}

func _physics_process(delta: float) -> void:
	_anim_time += delta
	if _sprite != null:
		_sprite.frame = int(_anim_time * 18.0) % 4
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
		var parent := get_parent()
		if parent is Node2D and get_tree() != null:
			SkillVisuals.hit_spark(parent as Node2D, hit_pos, _color, 38.0)
		global_position += velocity.normalized() * BOUNCE_OFFSET
		_distance_left -= BOUNCE_OFFSET

	if _distance_left <= 0.0:
		queue_free()

func _apply_bounce(normal: Vector2) -> void:
	if normal.length_squared() < 0.0001:
		return
	var dir := velocity.normalized().bounce(normal.normalized()).normalized()
	if dir == Vector2.ZERO:
		dir = -velocity.normalized()
	velocity = dir * SPEED
	rotation = dir.angle()
	_bounces += 1

func _on_area_entered(area: Area2D) -> void:
	var owner_node := area.get_owner()
	if owner_node != null and owner_node.is_in_group("player"):
		var parent := get_parent()
		if parent is Node2D and get_tree() != null:
			SkillVisuals.hit_spark(parent as Node2D, global_position, _color, 44.0)
		queue_free()
