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
	# Зеркало следует снимкам. Запуск местной физики оставлял его в рывке навсегда.
	if user.get("network_follow_snapshot") == true:
		var room := user.get_parent() as Node2D
		if room:
			SkillVisuals.slash(room,user.global_position,direction,104.0,Elements.color(elements[0]))
		return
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
