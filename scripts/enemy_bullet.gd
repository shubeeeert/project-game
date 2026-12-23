extends HitboxComponent

## Пуля врагов (стрелок, вертушка, босс 1): анимированный 32-битный спрайт-орб
## с пиксельной вспышкой при попадании в игрока, камень или стену.

const TEX_ORB: Texture2D = preload("res://sprites/abyss/frames/enemy_bullet_orb.png")

const BULLET_LAYER: int = 32
const LIFETIME: float = 2.5
const DEFAULT_RADIUS: float = 6.0

var velocity: Vector2 = Vector2.ZERO
var _color: Color = Color(0.75, 0.45, 1.0)
var _life_left: float = LIFETIME
var _radius: float = DEFAULT_RADIUS
var _shape: CollisionShape2D = null
var _sprite: Sprite2D = null
var _anim_time: float = 0.0

func setup(direction: Vector2, speed: float, bullet_damage: int, color: Color, radius: float = DEFAULT_RADIUS) -> void:
	var dir := direction.normalized() if direction.length_squared() > 0.0001 else Vector2.RIGHT
	velocity = dir * speed
	damage = bullet_damage
	_color = color
	_radius = radius
	if _shape != null and _shape.shape is CircleShape2D:
		(_shape.shape as CircleShape2D).radius = _radius
	_sync_sprite()

func _ready() -> void:
	collision_layer = BULLET_LAYER
	collision_mask = ProjectileWallRule.with_walls(2 | 16)
	monitoring = true
	monitorable = true
	z_index = 7
	add_to_group("enemy_bullet")
	add_to_group("network_projectile")
	preload("res://scripts/audio_event.gd").sfx(self, "enemy_shoot")

	_shape = CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = _radius
	_shape.shape = circle
	add_child(_shape)

	_sprite = Sprite2D.new()
	_sprite.name = "BulletSprite"
	_sprite.texture = TEX_ORB
	_sprite.hframes = 4
	_sprite.vframes = 1
	_sprite.frame = 0
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_sprite)
	_sync_sprite()

	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)

func _sync_sprite() -> void:
	if _sprite == null:
		return
	_sprite.modulate = _color.lightened(0.15)
	var s := maxf(0.7, (_radius * 2.5) / 24.0)
	_sprite.scale = Vector2(s, s)

func _physics_process(delta: float) -> void:
	position += velocity * delta
	_anim_time += delta
	if _sprite != null:
		_sprite.frame = int(_anim_time * 14.0) % 4
	_life_left -= delta
	if _life_left <= 0.0:
		queue_free()

func network_visual() -> Dictionary:
	return {"kind": "bullet", "radius": _radius, "color": _color}

func _pop_and_free() -> void:
	var parent := get_parent()
	if parent is Node2D and get_tree() != null:
		SkillVisuals.hit_spark(parent as Node2D, global_position, _color, maxf(24.0, _radius * 3.8))
	queue_free()

func _on_area_entered(area: Area2D) -> void:
	var owner_node := area.get_owner()
	if owner_node != null and owner_node.is_in_group("player"):
		_pop_and_free()

func _on_body_entered(body: Node2D) -> void:
	if ProjectileWallRule.is_room_wall(body):
		_pop_and_free()
		return
	_pop_and_free()
