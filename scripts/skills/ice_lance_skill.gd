extends Skill
class_name IceLanceSkill

const TrackerScript = preload("res://scripts/skills/ice_lance_tracker.gd")
const RANGE_CELLS: float = 7.0
const DASH_DURATION: float = 0.3

func _init() -> void:
	skill_id = SkillLibrary.ICE_LANCE
	skill_name = "Ледяное копьё"
	flavor = "Пронзи врага"
	description = "Игрок совершает рывок в сторону курсора, при попадании во врага наносит урон и отскакивает назад, прекращая рывок.\nДальность: 7 клеток. Урон: 220% + 40% за уровень. Перезарядка: 12 сек."
	cooldown = 12.0
	elements = [Elements.ICE]

func damage_multiplier() -> float:
	return 2.2 + 0.4 * float(level)

func _execute(user: Node2D) -> void:
	if user == null or not user.has_method("start_dash"):
		return
	var direction := _aim_of(user)
	if not user.start_dash(direction, RANGE_CELLS * 64.0, DASH_DURATION,
			Elements.color(Elements.ICE)):
		return

	user.grant_invincibility(DASH_DURATION + 0.1)

	var tracker := TrackerScript.new()
	tracker.setup(user, self, direction)
	user.add_child(tracker)

	var parent := user.get_parent()
	if parent != null and parent is Node2D:
		SkillVisuals.burst(parent as Node2D, user.global_position,
			Elements.color(Elements.ICE), 24.0, 0.28)

func _aim_of(user: Node2D) -> Vector2:
	var value = user.get("aim_direction")
	if value is Vector2 and (value as Vector2).length_squared() > 0.0001:
		return (value as Vector2).normalized()
	return Vector2.RIGHT
