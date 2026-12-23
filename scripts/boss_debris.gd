extends HitboxComponent

## Падающий кусок микросхемы третьего босса с 32-битным спрайтом и мигающим прицелом.

const TEX_DEBRIS: Texture2D = preload("res://sprites/abyss/frames/boss_debris_chip.png")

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
var _sprite: Sprite2D = null
var _anim_time: float = 0.0

func _init() -> void:
	collision_layer = BULLET_LAYER
	collision_mask = 2 | WALL_LAYER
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

	_sprite = Sprite2D.new()
	_sprite.name = "ChipSprite"
	_sprite.texture = TEX_DEBRIS
	_sprite.hframes = 4
	_sprite.vframes = 1
	_sprite.frame = 0
	_sprite.scale = Vector2(0.85, 0.85)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_sprite)

	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)
	add_to_group("network_projectile")
	queue_redraw()

func network_visual() -> Dictionary:
	return {"kind": "debris", "radius": CHIP_RADIUS, "color": _color}

func _physics_process(delta: float) -> void:
	_anim_time += delta
	if _sprite != null:
		_sprite.frame = int(_anim_time * 10.0) % 4
		_sprite.rotation = _spin if _falling else 0.0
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
	_spin += delta * 6.0
	if position.y >= _floor_y:
		_shatter_and_free()

func _shatter_and_free() -> void:
	var parent := get_parent()
	if parent is Node2D and get_tree() != null:
		SkillVisuals.hit_spark(parent as Node2D, global_position, _color, 44.0)
	queue_free()

func _on_area_entered(area: Area2D) -> void:
	var owner_node := area.get_owner()
	if owner_node != null and owner_node.is_in_group("player"):
		_shatter_and_free()

func _on_body_entered(_body: Node2D) -> void:
	_shatter_and_free()

func _draw() -> void:
	if not _falling:
		var pulse := 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.022)
		var drop := _floor_y - _top_y
		draw_dashed_line(Vector2.ZERO, Vector2(0, drop),
			Color(1.0, 0.28, 0.42, 0.25 + 0.35 * pulse), 3.0, 12.0)
		var r := 14.0 + 6.0 * pulse
		draw_rect(Rect2(-r, -r, r * 2.0, r * 2.0), Color(1.0, 0.30, 0.42, 0.35 + 0.3 * pulse), false, 2.0)
