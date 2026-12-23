extends Node
class_name IceLanceTracker

## Первый враг на пути ледяного копья получает урон, после чего рывок
## прерывается и игрок отскакивает назад. Пока идёт рывок — перед игроком
## рендерится анимированное 32-битное ледяное копьё!

const TEX_ICE_LANCE: Texture2D = preload("res://sprites/abyss/frames/ice_lance_spear.png")
const BOUNCE_FORCE: float = 900.0

var user: Node2D = null
var skill: Skill = null
var direction: Vector2 = Vector2.RIGHT
var _hit: bool = false
var _lance_sprite: Sprite2D = null
var _anim_time: float = 0.0


func setup(lance_user: Node2D, lance_skill: Skill, dash_direction: Vector2) -> void:
	user = lance_user
	skill = lance_skill
	direction = dash_direction.normalized() if dash_direction.length_squared() > 0.0001 else Vector2.RIGHT


func _ready() -> void:
	if user == null:
		queue_free()
		return
	if user.has_signal("dash_hit"):
		user.dash_hit.connect(_on_hit)
	if user.has_signal("dash_finished"):
		user.dash_finished.connect(_on_finished, CONNECT_ONE_SHOT)

	# Прикрепляем 32-битный спрайт ледяного копья к игроку на время рывка
	_lance_sprite = Sprite2D.new()
	_lance_sprite.name = "IceLanceVisual"
	_lance_sprite.texture = TEX_ICE_LANCE
	_lance_sprite.hframes = 4
	_lance_sprite.vframes = 1
	_lance_sprite.frame = 0
	_lance_sprite.rotation = direction.angle()
	_lance_sprite.position = direction * 28.0
	_lance_sprite.scale = Vector2(1.45, 1.45)
	_lance_sprite.z_index = 18
	_lance_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	user.add_child(_lance_sprite)


func _process(delta: float) -> void:
	if _lance_sprite != null and is_instance_valid(_lance_sprite):
		_anim_time += delta
		_lance_sprite.frame = int(_anim_time * 16.0) % 4


func _exit_tree() -> void:
	if _lance_sprite != null and is_instance_valid(_lance_sprite):
		_lance_sprite.queue_free()
		_lance_sprite = null


func _on_hit(enemy: Node2D) -> void:
	if _hit or not is_instance_valid(enemy) or not is_instance_valid(user):
		return
	_hit = true
	if skill != null:
		ElementalReactions.apply_attack(enemy, skill.elements,
			skill.damage_for(user), [enemy], user)

	if user.has_method("cancel_dash"):
		user.cancel_dash()
	if user.has_method("apply_knockback"):
		user.apply_knockback(-direction * BOUNCE_FORCE)

	var parent := user.get_parent()
	if parent != null and parent is Node2D:
		SkillVisuals.burst(parent as Node2D, enemy.global_position,
			Elements.color(Elements.ICE), 44.0, 0.34)
		SkillVisuals.hit_spark(parent as Node2D, enemy.global_position,
			Color(0.78, 0.96, 1.0, 1.0), 74.0)
		SkillVisuals.camera_shake(parent, 7.5, 0.20)
	queue_free()


func _on_finished() -> void:
	if not _hit:
		queue_free()
