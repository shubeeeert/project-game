extends Node2D

## Только отображение. Хост отвечает за все попадания и срок жизни.
const SHEETS := {
	"bullet": preload("res://sprites/abyss/frames/enemy_bullet_orb.png"),
	"laser": preload("res://sprites/abyss/frames/boss_laser_beam.png"),
	"orb": preload("res://sprites/abyss/frames/boss_homing_orb.png"),
	"debris": preload("res://sprites/abyss/frames/boss_debris_chip.png")
}
const SPEED := {"bullet":14.0,"laser":18.0,"orb":12.0,"debris":10.0}
var _kind := ""
var _radius := 0.0
var _color := Color.WHITE
var _target_pos := Vector2.ZERO
var _target_rot := 0.0
var _has_target := false
var _elapsed := 0.0
var _sprite: Sprite2D

func _ready() -> void:
	z_index = 7

func set_network_target(pos: Vector2, rot: float) -> void:
	_target_pos = pos
	_target_rot = rot
	if not _has_target or global_position.distance_squared_to(pos) > 32400.0:
		_has_target = true
		global_position = pos
		rotation = rot

func _process(delta: float) -> void:
	if not _has_target:
		return
	var blend := 1.0-exp(-delta*32.0)
	global_position = global_position.lerp(_target_pos,blend)
	rotation = lerp_angle(rotation,_target_rot,blend)
	if _sprite:
		_elapsed += delta
		_sprite.frame = int(_elapsed * float(SPEED.get(_kind,14.0))) % 4

func setup(kind: String, radius: float, color: Color) -> void:
	if _kind == kind and is_equal_approx(radius,_radius) and _color == color:
		return
	_kind = kind
	_radius = maxf(1.0, radius)
	_color = color
	if kind == "ring":
		queue_redraw()
		return
	if not _sprite:
		_sprite = Sprite2D.new()
		_sprite.texture_filter = TEXTURE_FILTER_NEAREST
		_sprite.hframes = 4
		add_child(_sprite)
	_sprite.texture = SHEETS.get(kind,SHEETS.bullet)
	match kind:
		"laser":
			_sprite.position.x = -20
			_sprite.scale = Vector2.ONE*1.1
			_sprite.modulate = color.lightened(.15)
		"orb":
			_sprite.scale = Vector2.ONE*maxf(.8,_radius*2.8/36)
		"debris":
			_sprite.scale = Vector2.ONE*.85
		_:
			_sprite.scale = Vector2.ONE*maxf(.7,_radius*2.5/24)
			_sprite.modulate = color.lightened(.15)

func _draw() -> void:
	if _kind == "ring":
		draw_arc(Vector2.ZERO,_radius,0,TAU,64,Color(_color,.55),5)
		draw_arc(Vector2.ZERO,_radius,0,TAU,64,_color,2)

