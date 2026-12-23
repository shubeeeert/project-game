extends "res://scripts/enemy.gd"

## Этаж 3 («Рабочий стол») — Враг «Троян»:
## Маскирующийся кибер-убийца: уходит в полупрозрачный глитч-стелс и быстро
## обходит игрока с фланга, затем сбрасывает маскировку и стреляет 3 пакетами.

const BulletScript = preload("res://scripts/enemy_bullet.gd")

const CELL: float = 64.0
const CLOAK_COOLDOWN: float = 2.8
const CLOAK_DURATION: float = 1.65
const CLOAK_SPEED_MULT: float = 1.62
const BULLET_SPEED: float = 285.0
const BULLET_DAMAGE: int = 9
const BULLET_COLOR: Color = Color(0.95, 0.28, 1.0, 1.0)
const PACKET_SPREAD: Array[float] = [-0.26, 0.0, 0.26]

var _cloaked: bool = false
var _cloak_timer: float = 0.0
var _flank_sign: float = 1.0
var _glitch_trail_timer: float = 0.0


func _ready() -> void:
	move_speed = 104.0
	contact_damage = 12
	gold_reward = 7
	super._ready()
	_cloak_timer = CLOAK_COOLDOWN * randf_range(0.35, 0.85)
	_flank_sign = 1.0 if randf() > 0.5 else -1.0


func is_cloaked() -> bool:
	return _cloaked


func _physics_process(delta: float) -> void:
	if is_respawning:
		return
	_process_statuses(delta)
	if is_action_delayed:
		action_delay_timer -= action_delta(delta)
		if action_delay_timer <= 0.0:
			action_delay_timer = 0.0
			is_action_delayed = false

	var player := CombatTargets.nearest_player(get_tree(), global_position)
	velocity = Vector2.ZERO

	if can_act() and player is Node2D:
		var step: float = action_delta(delta)
		_cloak_timer -= step
		if _cloaked:
			if sprite != null:
				var c: Color = status_tint()
				sprite.modulate = Color(c.r, c.g, c.b, 0.26)
			_glitch_trail_timer -= step
			if _glitch_trail_timer <= 0.0:
				_glitch_trail_timer = 0.14
				var room := get_parent()
				if room is Node2D:
					SkillVisuals.trail(room as Node2D, global_position, Color(0.92, 0.28, 1.0, 0.55))
			if can_move and not is_stunned():
				# Быстрый обход игрока по дуге во время невидимости
				var to_p: Vector2 = (player.global_position - global_position).normalized()
				var flank: Vector2 = Vector2(-to_p.y, to_p.x) * _flank_sign
				var move_dir: Vector2 = (to_p * 0.55 + flank * 0.85).normalized()
				velocity = move_dir * current_move_speed() * CLOAK_SPEED_MULT
			if _cloak_timer <= 0.0:
				_decloak_and_ambush(player)
		else:
			if sprite != null:
				sprite.modulate = status_tint()
			if can_move and not is_stunned():
				velocity = _chase_velocity(player, delta)
			if _cloak_timer <= 0.0:
				_enter_cloak()

	velocity += knockback_velocity
	if knockback_velocity.length() > 0.0:
		knockback_velocity = knockback_velocity.lerp(Vector2.ZERO, 10.0 * delta)
	move_and_slide()
	if sprite != null and absf(velocity.x) > 8.0:
		sprite.flip_h = (velocity.x < 0.0)


func _enter_cloak() -> void:
	preload("res://scripts/audio_event.gd").sfx(self, "fire_shield")
	_cloaked = true
	_cloak_timer = CLOAK_DURATION
	_flank_sign = -_flank_sign
	var room := get_parent()
	if room is Node2D:
		SkillVisuals.burst(room as Node2D, global_position, Color(0.32, 0.96, 1.0, 0.85), 26.0, 0.22)


func _decloak_and_ambush(player: Node2D) -> void:
	preload("res://scripts/audio_event.gd").sfx(self, "glitch")
	_cloaked = false
	_cloak_timer = CLOAK_COOLDOWN
	if sprite != null:
		sprite.modulate = status_tint()
	var room := get_parent()
	if room == null:
		return
	if room is Node2D:
		SkillVisuals.shockwave(room as Node2D, global_position, BULLET_COLOR, 44.0)
	var base_dir: Vector2 = (player.global_position - global_position).normalized()
	if base_dir == Vector2.ZERO:
		base_dir = Vector2.RIGHT
	var dmg: int = scaled_damage(BULLET_DAMAGE)
	for offset in PACKET_SPREAD:
		var dir: Vector2 = base_dir.rotated(offset)
		var bullet := BulletScript.new()
		bullet.setup(dir, BULLET_SPEED, dmg, BULLET_COLOR, 6.5)
		room.add_child(bullet)
		bullet.global_position = global_position + dir * 20.0


func _respawn() -> void:
	super._respawn()
	_cloaked = false
	_cloak_timer = CLOAK_COOLDOWN * randf_range(0.35, 0.85)
	if sprite != null:
		sprite.modulate = Color.WHITE
