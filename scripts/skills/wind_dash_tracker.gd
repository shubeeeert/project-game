extends Node
class_name WindDashTracker

## Считает врагов, задетых рывком, и наносит итоговый урон после его окончания.
## Урон = (50% + 15% за уровень от урона игрока) * количество задетых врагов.

var user: Node2D = null
var skill: Skill = null
var hits: Array = []
var _finished: bool = false


func setup(dash_user: Node2D, dash_skill: Skill) -> void:
	user = dash_user
	skill = dash_skill


func _ready() -> void:
	if user == null:
		queue_free()
		return
	if user.has_signal("dash_hit"):
		user.dash_hit.connect(_on_hit)
	if user.has_signal("dash_finished"):
		user.dash_finished.connect(_on_finished, CONNECT_ONE_SHOT)


func _on_hit(enemy: Node2D) -> void:
	if _finished or not is_instance_valid(enemy) or hits.has(enemy):
		return
	hits.append(enemy)


func _on_finished() -> void:
	if _finished:
		return
	_finished = true
	if user != null and user.has_signal("dash_hit") and user.dash_hit.is_connected(_on_hit):
		user.dash_hit.disconnect(_on_hit)
	if hits.is_empty() or skill == null or not is_instance_valid(user) or user.get("is_dead") == true:
		queue_free()
		return

	var alive_hits: Array = []
	for enemy in hits:
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion() and enemy.is_inside_tree():
			alive_hits.append(enemy)
	var total_damage := skill.damage_for(user, alive_hits.size())
	var parent := user.get_parent() if is_instance_valid(user) else null
	for enemy in alive_hits:
		ElementalReactions.apply_attack(enemy as Node2D, skill.elements,
			total_damage, alive_hits, user)
		if parent is Node2D and is_instance_valid(enemy):
			SkillVisuals.hit_spark(parent as Node2D, (enemy as Node2D).global_position,
				Elements.color(Elements.WIND), 58.0)
	if parent is Node2D and not alive_hits.is_empty():
		SkillVisuals.camera_shake(parent, 5.5, 0.16)
	queue_free()
