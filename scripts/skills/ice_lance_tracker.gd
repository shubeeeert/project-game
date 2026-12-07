extends Node
class_name IceLanceTracker

## Первый враг на пути ледяного копья получает урон, после чего рывок
## прерывается и игрок отскакивает назад.

const BOUNCE_FORCE: float = 900.0

var user: Node2D = null
var skill: Skill = null
var direction: Vector2 = Vector2.RIGHT
var _hit: bool = false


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
			Elements.color(Elements.ICE), 34.0, 0.35)
	queue_free()


func _on_finished() -> void:
	if not _hit:
		queue_free()
