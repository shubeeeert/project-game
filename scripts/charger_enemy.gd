extends "res://scripts/enemy.gd"

## Слайм-таран: телеграфирует рывок дрожью, красным свечением и лазерным
## курсом, затем летит в игрока по прямой. Камни и стены останавливают рывок
## с ударными искрами, после чего таран замирает на восстановление.

const CELL: float = 64.0
const CHARGE_MIN: float = 2.0 * CELL
const CHARGE_MAX: float = 5.0 * CELL
const WINDUP_TIME: float = 0.7
const LOCK_AIM_REMAINING: float = 0.18
const DASH_TIME: float = 0.35
const DASH_SPEED: float = 620.0
const RECOVERY_TIME: float = 0.8
const COOLDOWN_TIME: float = 1.2
const DASH_CONTACT_DAMAGE: int = 16

enum State { CHASE, WINDUP, DASH, RECOVERY, COOLDOWN }

var _state: int = State.CHASE
var _state_timer: float = 0.0
var _dash_dir: Vector2 = Vector2.ZERO
var _base_scale: Vector2 = Vector2.ONE
var _base_sprite_pos: Vector2 = Vector2.ZERO
var _trail_timer: float = 0.0

func _ready() -> void:
	super._ready()
	_base_scale = sprite.scale
	_base_sprite_pos = sprite.position

func is_charging() -> bool:
	return _state == State.DASH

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
	match _state:
		State.CHASE:
			_process_chase(delta, player)
		State.WINDUP:
			_process_windup(delta, player)
		State.DASH:
			_process_dash(delta)
		State.RECOVERY:
			_process_recovery(delta)
		State.COOLDOWN:
			_process_cooldown(delta)

	velocity += knockback_velocity
	if knockback_velocity.length() > 0.0:
		knockback_velocity = knockback_velocity.lerp(Vector2.ZERO, 10.0 * delta)
	move_and_slide()

	if sprite != null and absf(velocity.x) > 8.0:
		sprite.flip_h = (velocity.x < 0.0)

	# Камни и стены останавливают рывок с ударной вспышкой и встряской.
	if _state == State.DASH and get_slide_collision_count() > 0:
		var hit_wall := false
		for i in range(get_slide_collision_count()):
			var col := get_slide_collision(i)
			var collider := col.get_collider()
			if collider != null and not collider.is_in_group("enemy"):
				hit_wall = true
				break
		if hit_wall:
			var room := get_parent()
			if room is Node2D:
				SkillVisuals.hit_spark(room as Node2D, global_position + _dash_dir * 16.0, Color(0.55, 0.78, 1.0, 1.0), 56.0)
				SkillVisuals.camera_shake(room, 4.5, 0.14)
			_finish_dash()

func _process_chase(delta: float, player: Node2D) -> void:
	if player == null or not can_act() or not can_move or is_stunned():
		return
	var dist := global_position.distance_to(player.global_position)
	if dist >= CHARGE_MIN and dist <= CHARGE_MAX:
		_start_windup(player)
	elif dist > CHARGE_MAX:
		velocity = _chase_velocity(player, delta)
	elif dist > 1.0:
		# Раньше вплотную таран замирал на месте — теперь плавно отступает на дистанцию разгона.
		var away := (global_position - player.global_position).normalized()
		velocity = away * current_move_speed() * 0.75

func _start_windup(player: Node2D) -> void:
	_state = State.WINDUP
	_state_timer = WINDUP_TIME
	var delta_vec := player.global_position - global_position
	_dash_dir = delta_vec.normalized() if delta_vec.length_squared() > 0.0001 else Vector2.RIGHT
	if contact_hitbox != null:
		contact_hitbox.damage = 0
	sprite.scale = _base_scale * Vector2(1.12, 0.86)
	queue_redraw()

func _process_windup(delta: float, player: Node2D) -> void:
	if is_stunned() or is_frozen():
		sprite.position = _base_sprite_pos
		queue_redraw()
		return
	# Фиксируем направление в конце замаха, чтобы игрок мог честно увернуться.
	if player != null and _state_timer > LOCK_AIM_REMAINING:
		var delta_vec := player.global_position - global_position
		if delta_vec.length_squared() > 0.0001:
			_dash_dir = delta_vec.normalized()
	if sprite != null and absf(_dash_dir.x) > 0.01:
		sprite.flip_h = (_dash_dir.x < 0.0)
	sprite.position = _base_sprite_pos + Vector2(randf_range(-2.5, 2.5), randf_range(-2.5, 2.5))
	sprite.modulate = status_tint().lerp(Color(1.7, 0.5, 0.35), 0.7)
	queue_redraw()
	_state_timer -= action_delta(delta)
	if _state_timer <= 0.0:
		_start_dash()

func _start_dash() -> void:
	preload("res://scripts/audio_event.gd").sfx(self, "skill_wind")
	_state = State.DASH
	_state_timer = DASH_TIME
	_trail_timer = 0.0
	sprite.position = _base_sprite_pos
	sprite.scale = _base_scale * Vector2(1.14, 0.88)
	if contact_hitbox != null:
		contact_hitbox.damage = scaled_damage(DASH_CONTACT_DAMAGE)
	var room := get_parent()
	if room is Node2D:
		SkillVisuals.wind_gust(room as Node2D, global_position, _dash_dir, 64.0)
	queue_redraw()

func _process_dash(delta: float) -> void:
	if is_stunned() or is_frozen():
		return
	_state_timer -= delta
	velocity = _dash_dir * DASH_SPEED * maxf(action_speed(), 0.35)
	_trail_timer -= delta
	if _trail_timer <= 0.0:
		_trail_timer = 0.05
		var room := get_parent()
		if room is Node2D:
			SkillVisuals._spawn_pixel_bits(room as Node2D, global_position, Color(0.45, 0.68, 1.0, 1.0), 2, 14.0, 0.18)
	if _state_timer <= 0.0:
		_finish_dash()

func _finish_dash() -> void:
	_state = State.RECOVERY
	_state_timer = RECOVERY_TIME
	sprite.scale = _base_scale
	sprite.position = _base_sprite_pos
	if contact_hitbox != null:
		contact_hitbox.damage = contact_damage
	queue_redraw()

func _process_recovery(delta: float) -> void:
	if is_frozen():
		return
	_state_timer -= action_delta(delta)
	if _state_timer <= 0.0:
		_state = State.COOLDOWN
		_state_timer = COOLDOWN_TIME

func _process_cooldown(delta: float) -> void:
	if is_frozen():
		return
	_state_timer -= action_delta(delta)
	if _state_timer <= 0.0:
		_state = State.CHASE

func network_cue() -> Variant:
	return Vector3(_dash_dir.x,_dash_dir.y,_state_timer) if _state == State.WINDUP else null

func _read_cue(cue: Variant) -> void:
	_state = State.WINDUP if cue != null else State.CHASE
	if cue != null:
		_dash_dir = Vector2(cue.x,cue.y)
		_state_timer = cue.z
	queue_redraw()

func _draw() -> void:
	if _state == State.WINDUP and _dash_dir.length_squared() > 0.001:
		var locked := _state_timer <= LOCK_AIM_REMAINING
		var line_col := Color(1.0, 0.25, 0.32, 0.85) if locked else Color(1.0, 0.58, 0.25, 0.55)
		var end_pt := _dash_dir * (DASH_SPEED * DASH_TIME * 0.85)
		draw_dashed_line(Vector2.ZERO, end_pt, line_col, 3.0 if locked else 2.0, 10.0)

func _respawn() -> void:
	super._respawn()
	_state = State.CHASE
	_state_timer = 0.0
	_dash_dir = Vector2.ZERO
	sprite.scale = _base_scale
	sprite.position = _base_sprite_pos
	if contact_hitbox != null:
		contact_hitbox.damage = contact_damage
	queue_redraw()
