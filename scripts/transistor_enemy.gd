extends "res://scripts/enemy.gd"

## Этаж 2 («Материнская плата») — Враг «Транзистор»:
## Ловкий трёхногий стрелок: стрейфится вокруг игрока на средней дистанции
## и выпускает веер из 3 янтарных импульсных снарядов (-18°, 0°, +18°).

const BulletScript = preload("res://scripts/enemy_bullet.gd")

const CELL: float = 64.0
const KEEP_MIN: float = 2.8 * CELL
const KEEP_MAX: float = 4.6 * CELL
const FIRE_RANGE: float = 5.8 * CELL
const FIRE_INTERVAL: float = 2.25
const WINDUP_TIME: float = 0.55
const BULLET_SPEED: float = 275.0
const BULLET_DAMAGE: int = 8
const BULLET_COLOR: Color = Color(1.0, 0.76, 0.22, 1.0)
const SPREAD_ANGLES: Array[float] = [-0.31, 0.0, 0.31]

var _fire_timer: float = 0.0
var _windup_left: float = 0.0
var _winding_up: bool = false
var _strafe_sign: float = 1.0
var _strafe_flip_timer: float = 2.0
var _base_scale: Vector2 = Vector2.ONE


func _ready() -> void:
	move_speed = 96.0
	contact_damage = 10
	gold_reward = 5
	super._ready()
	_base_scale = sprite.scale
	_fire_timer = FIRE_INTERVAL * randf_range(0.4, 0.95)
	_strafe_sign = 1.0 if randf() > 0.5 else -1.0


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
		var dist: float = global_position.distance_to(player.global_position)
		if can_move and not is_stunned() and not _winding_up:
			_strafe_flip_timer -= delta
			if _strafe_flip_timer <= 0.0:
				_strafe_flip_timer = randf_range(1.6, 2.8)
				_strafe_sign = -_strafe_sign
			if dist > KEEP_MAX:
				velocity = _chase_velocity(player, delta)
			elif dist < KEEP_MIN:
				var away: Vector2 = (global_position - player.global_position).normalized()
				velocity = away * current_move_speed() * 0.85
			else:
				var to_p: Vector2 = (player.global_position - global_position).normalized()
				var tangent: Vector2 = Vector2(-to_p.y, to_p.x) * _strafe_sign
				velocity = tangent * current_move_speed() * 0.82

		var step: float = action_delta(delta)
		if _winding_up:
			_windup_left -= step
			var t: float = 1.0 - clampf(_windup_left / WINDUP_TIME, 0.0, 1.0)
			sprite.scale = _base_scale * (1.0 + 0.18 * t)
			sprite.modulate = status_tint().lerp(Color(1.9, 1.45, 0.65, 1.0), t)
			if _windup_left <= 0.0:
				_winding_up = false
				sprite.scale = _base_scale
				sprite.modulate = status_tint()
				_fire_fan(player)
				_fire_timer = FIRE_INTERVAL
		elif dist <= FIRE_RANGE:
			_fire_timer -= step
			if _fire_timer <= 0.0:
				_winding_up = true
				_windup_left = WINDUP_TIME

	velocity += knockback_velocity
	if knockback_velocity.length() > 0.0:
		knockback_velocity = knockback_velocity.lerp(Vector2.ZERO, 10.0 * delta)
	move_and_slide()
	if sprite != null and player is Node2D:
		var dx: float = (player as Node2D).global_position.x - global_position.x
		if absf(dx) > 4.0:
			sprite.flip_h = (dx < 0.0)


func _fire_fan(player: Node2D) -> void:
	var room := get_parent()
	if room == null:
		return
	var base_dir: Vector2 = (player.global_position - global_position).normalized()
	if base_dir == Vector2.ZERO:
		base_dir = Vector2.RIGHT
	var dmg: int = scaled_damage(BULLET_DAMAGE)
	for offset in SPREAD_ANGLES:
		var dir: Vector2 = base_dir.rotated(offset)
		var bullet := BulletScript.new()
		bullet.setup(dir, BULLET_SPEED, dmg, BULLET_COLOR, 6.0)
		room.add_child(bullet)
		bullet.global_position = global_position + dir * 22.0
	if room is Node2D:
		SkillVisuals.burst(room as Node2D, global_position + base_dir * 18.0, BULLET_COLOR, 26.0, 0.22)


func _respawn() -> void:
	super._respawn()
	_winding_up = false
	_windup_left = 0.0
	sprite.scale = _base_scale
	_fire_timer = FIRE_INTERVAL * randf_range(0.4, 0.95)
