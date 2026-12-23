extends HitboxComponent

## Самонаводящаяся сфера второго босса с 32-битным спрайтом и искровым следом.

const TEX_BOSS_ORB: Texture2D = preload("res://sprites/abyss/frames/boss_homing_orb.png")

const BULLET_LAYER: int = 32
const LIFETIME: float = 7.0
const DEFAULT_RADIUS: float = 10.0
const DEFAULT_DAMAGE: int = 20

const TURN_RATE: float = 2.6
const TURN_SPEED_DROP: float = 0.35
const SPEED_RECOVERY: float = 0.9

var velocity: Vector2 = Vector2.ZERO
var homing_target: Node2D = null
var _speed: float = 0.0
var _max_speed: float = 0.0
var _life_left: float = LIFETIME
var _radius: float = DEFAULT_RADIUS
var _color: Color = Color(0.86, 0.35, 0.95, 1.0)
var _shape: CollisionShape2D = null
var _sprite: Sprite2D = null
var _anim_time: float = 0.0
var _trail_timer: float = 0.0

func setup(direction: Vector2, speed: float, bullet_damage: int, color: Color, radius: float = DEFAULT_RADIUS) -> void:
	var dir := direction.normalized() if direction.length_squared() > 0.0001 else Vector2.RIGHT
	velocity = dir * maxf(speed, 1.0)
	_speed = maxf(speed, 1.0)
	_max_speed = _speed
	damage = bullet_damage
	_color = color
	_radius = radius
	if _shape != null and _shape.shape is CircleShape2D:
		(_shape.shape as CircleShape2D).radius = _radius
	_sync_sprite()

func _init() -> void:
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

	_sprite = Sprite2D.new()
	_sprite.name = "OrbSprite"
	_sprite.texture = TEX_BOSS_ORB
	_sprite.hframes = 4
	_sprite.vframes = 1
	_sprite.frame = 0
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_sprite)
	_sync_sprite()

	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)
	add_to_group("network_projectile")

func _sync_sprite() -> void:
	if _sprite == null:
		return
	var s := maxf(0.8, (_radius * 2.8) / 36.0)
	_sprite.scale = Vector2(s, s)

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
			var turn_ratio := clampf(absf(angle) / PI, 0.0, 1.0)
			var target_speed := _max_speed * (1.0 - TURN_SPEED_DROP * turn_ratio)
			_speed = move_toward(_speed, target_speed, _max_speed * SPEED_RECOVERY * delta)
			velocity = new_dir * _speed

	position += velocity * delta
	rotation = velocity.angle()
	_anim_time += delta
	if _sprite != null:
		_sprite.frame = int(_anim_time * 12.0) % 4

	_trail_timer -= delta
	if _trail_timer <= 0.0:
		_trail_timer = 0.07
		var parent := get_parent()
		if parent is Node2D and get_tree() != null:
			SkillVisuals._spawn_pixel_bits(parent as Node2D, global_position, _color, 1, 10.0, 0.18)

	_life_left -= delta
	if _life_left <= 0.0:
		_pop_and_free()

func _pop_and_free() -> void:
	var parent := get_parent()
	if parent is Node2D and get_tree() != null:
		SkillVisuals.burst(parent as Node2D, global_position, _color, _radius * 2.2, 0.24)
	queue_free()

func _on_area_entered(area: Area2D) -> void:
	var owner_node := area.get_owner()
	if owner_node != null and owner_node.is_in_group("player"):
		_pop_and_free()

func _on_body_entered(_body: Node2D) -> void:
	_pop_and_free()
