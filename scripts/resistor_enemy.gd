extends "res://scripts/enemy.gd"

## Этаж 2 («Материнская плата») — Враг «Резистор»:
## Бронированный танк, который периодически включает золотой щит сопротивления.
## Пока щит активен, входящий урон гасится на 60% (восстанавливается сразу
## после удара), а сам резистор отбивает атаку искровым импульсом.

const SHIELD_COOLDOWN: float = 3.2
const SHIELD_DURATION: float = 2.1
const SHIELD_REDUCTION: float = 0.60

var _shield_active: bool = false
var _shield_timer: float = 0.0
var _pulse_phase: float = 0.0


func _ready() -> void:
	move_speed = 68.0
	contact_damage = 14
	gold_reward = 6
	super._ready()
	_shield_timer = SHIELD_COOLDOWN * randf_range(0.35, 0.85)


func is_shielded() -> bool:
	return _shield_active


func _physics_process(delta: float) -> void:
	if is_respawning:
		return
	_pulse_phase += delta * 6.0
	if can_act():
		_shield_timer -= action_delta(delta)
		if _shield_timer <= 0.0:
			_shield_active = not _shield_active
			_shield_timer = SHIELD_DURATION if _shield_active else SHIELD_COOLDOWN
			var room := get_parent()
			if _shield_active and room is Node2D:
				SkillVisuals.ring(room as Node2D, global_position,
					Color(1.0, 0.82, 0.24, 0.9), 36.0, 0.35, 4.0)
			queue_redraw()
	if _shield_active:
		queue_redraw()
	super._physics_process(delta)


func _on_damage_taken(damage: int, hitbox: HitboxComponent, was_fatal: bool) -> void:
	if _shield_active and not was_fatal and health != null and damage > 1:
		var refunded: int = int(floor(float(damage) * SHIELD_REDUCTION))
		if refunded > 0:
			health.heal(refunded)
		var room := get_parent()
		if room is Node2D:
			SkillVisuals.burst(room as Node2D, global_position,
				Color(1.0, 0.84, 0.28, 1.0), 30.0, 0.22)
		# Сопротивление ослабляет отбрасывание, пока щит поднят.
		_trigger_hit_vfx(maxi(1, damage - refunded))
		return
	super._on_damage_taken(damage, hitbox, was_fatal)


func network_cue() -> Variant:
	return _pulse_phase if _shield_active else null

func _read_cue(cue: Variant) -> void:
	_shield_active = cue != null
	if _shield_active:
		_pulse_phase = cue
	queue_redraw()

func _draw() -> void:
	if not _shield_active:
		return
	var r: float = 28.0 + sin(_pulse_phase) * 2.0
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 24, Color(1.0, 0.84, 0.26, 0.82), 3.0)
	draw_arc(Vector2.ZERO, r - 4.0, 0.0, TAU, 16, Color(1.0, 0.96, 0.65, 0.38), 1.5)


func _respawn() -> void:
	super._respawn()
	_shield_active = false
	_shield_timer = SHIELD_COOLDOWN * randf_range(0.35, 0.85)
	queue_redraw()
