extends Skill
class_name WindDashSkill

const TrackerScript = preload("res://scripts/skills/wind_dash_tracker.gd")
const DASH_CELLS: float = 4.0
const DASH_DURATION: float = 0.24

func _init() -> void:
	skill_id = SkillLibrary.WIND_DASH
	skill_name = "Рывок ветра"
	flavor = "Быстрый рывок"
	description = "Рывок до 4 клеток сквозь врагов. Стены и камни останавливают рывок. 1 сек неуязвимости. Урон: (50% + 15% за уровень) × число задетых врагов.\nПерезарядка - 4 сек"
	cooldown = 4.0
	elements = [Elements.WIND]

func damage_multiplier() -> float:
	return 0.5 + 0.15 * float(level)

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

	var tracker := TrackerScript.new()
	tracker.setup(user, self)
	user.add_child(tracker)

	if not user.start_dash(direction, DASH_CELLS * 64.0, DASH_DURATION,
			Elements.color(Elements.WIND)):
		tracker.queue_free()
		return
	user.grant_invincibility(1.0)
	if user.get_parent() != null and user.get_parent() is Node2D:
		SkillVisuals.wind_gust(user.get_parent() as Node2D, user.global_position, direction, 84.0)
		SkillVisuals.camera_shake(user.get_parent(), 3.2, 0.12)
