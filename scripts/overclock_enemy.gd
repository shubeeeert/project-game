extends "res://scripts/enemy.gd"

## Этаж 2 («Материнская плата») — Враг «Разгонщик» (Overclock):
## Чем меньше у него остаётся HP, тем выше тактовая частота (скорость до 1.85x)
## и чаще он сбрасывает вокруг себя огненную тепловую волну.

const BASE_SPEED: float = 92.0
const MAX_OVERCLOCK_BONUS: float = 0.85
const BASE_VENT_INTERVAL: float = 2.3
const VENT_RADIUS: float = 68.0
const VENT_DAMAGE: int = 10

var _vent_timer: float = 1.4
var _ember_timer: float = 0.0


func _ready() -> void:
	move_speed = BASE_SPEED
	contact_damage = 13
	gold_reward = 6
	super._ready()
	_vent_timer = BASE_VENT_INTERVAL * randf_range(0.5, 1.0)


func _overclock_ratio() -> float:
	if health == null or health.max_health <= 0:
		return 0.0
	var hp_ratio: float = clampf(float(health.current_health) / float(health.max_health), 0.0, 1.0)
	return 1.0 - hp_ratio


func current_move_speed() -> float:
	if is_stunned() or is_rooted():
		return 0.0
	var heat_mult: float = 1.0 + _overclock_ratio() * MAX_OVERCLOCK_BONUS
	return BASE_SPEED * heat_mult * action_speed()


func _physics_process(delta: float) -> void:
	if is_respawning:
		return
	var heat: float = _overclock_ratio()
	if sprite != null and not is_frozen() and not is_stunned():
		var glow: float = 1.0 + heat * 0.45
		sprite.modulate = status_tint() * Color(glow, 1.0 - heat * 0.15, 1.0 - heat * 0.35, 1.0)

	if can_act():
		var step: float = action_delta(delta) * (1.0 + heat * 0.65)
		_vent_timer -= step
		_ember_timer -= step
		if _ember_timer <= 0.0 and heat > 0.25:
			_ember_timer = maxf(0.14, 0.36 - heat * 0.20)
			var room := get_parent()
			if room is Node2D:
				SkillVisuals.trail(room as Node2D, global_position, Color(1.0, 0.44, 0.14, 0.85))
		if _vent_timer <= 0.0:
			_vent_timer = BASE_VENT_INTERVAL
			_thermal_vent()

	super._physics_process(delta)


func _thermal_vent() -> void:
	preload("res://scripts/audio_event.gd").sfx(self, "explosion")
	var room := get_parent()
	if room is Node2D:
		SkillVisuals.ring(room as Node2D, global_position, Color(1.0, 0.42, 0.12, 0.95), VENT_RADIUS, 0.36, 5.0)
		SkillVisuals.burst(room as Node2D, global_position, Color(1.0, 0.68, 0.20, 0.95), 34.0, 0.25)
	var tree := get_tree()
	if tree == null:
		return
	var dmg: int = scaled_damage(VENT_DAMAGE)
	for node in tree.get_nodes_in_group("player"):
		if not (node is Node2D):
			continue
		var p: Node2D = node as Node2D
		if p.global_position.distance_to(global_position) <= VENT_RADIUS:
			if p.has_method("take_environment_damage"):
				p.take_environment_damage(dmg)


func _respawn() -> void:
	super._respawn()
	_vent_timer = BASE_VENT_INTERVAL * randf_range(0.5, 1.0)
	_ember_timer = 0.0
