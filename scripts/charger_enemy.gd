extends "res://scripts/enemy.gd"

## Слайм-таран: телеграфирует рывок дрожью и красным свечением, затем
## летит в игрока по прямой. После рывка замирает на восстановление —
## это лучшее окно для ответной атаки. Камни и стены останавливают рывок.

const CELL: float = 64.0
const CHARGE_MIN: float = 2.0 * CELL
const CHARGE_MAX: float = 5.0 * CELL
const WINDUP_TIME: float = 0.7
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

func _process_chase(delta: float, player: Node2D) -> void:
	if player == null or not can_act() or not can_move or is_stunned():
		return
	var dist := global_position.distance_to(player.global_position)
	if dist >= CHARGE_MIN and dist <= CHARGE_MAX:
		_start_windup(player)
	elif dist > CHARGE_MAX:
		velocity = _chase_velocity(player, delta)

func _start_windup(player: Node2D) -> void:
	_state = State.WINDUP
	_state_timer = WINDUP_TIME
	_dash_dir = (player.global_position - global_position).normalized()
	if _dash_dir == Vector2.ZERO:
		_dash_dir = Vector2.RIGHT
	if contact_hitbox != null:
		contact_hitbox.damage = 0
	sprite.scale = _base_scale * Vector2(1.12, 0.86)

func _process_windup(delta: float, player: Node2D) -> void:
	if player != null:
		_dash_dir = (player.global_position - global_position).normalized()
	# Дрожь перед рывком — заметное предупреждение игроку.
	sprite.position = _base_sprite_pos + Vector2(randf_range(-2.5, 2.5), randf_range(-2.5, 2.5))
	sprite.modulate = status_tint().lerp(Color(1.7, 0.5, 0.35), 0.7)
	if is_stunned() or is_frozen():
		return
	_state_timer -= action_delta(delta)
	if _state_timer <= 0.0:
		_start_dash()

func _start_dash() -> void:
	_state = State.DASH
	_state_timer = DASH_TIME
	sprite.position = _base_sprite_pos
	sprite.scale = _base_scale * Vector2(0.9, 1.1)
	if contact_hitbox != null:
		contact_hitbox.damage = scaled_damage(DASH_CONTACT_DAMAGE)

func _process_dash(delta: float) -> void:
	if is_stunned() or is_frozen():
		return
	_state_timer -= delta
	velocity = _dash_dir * DASH_SPEED * maxf(action_speed(), 0.35)
	if _state_timer <= 0.0:
		_finish_dash()

func _finish_dash() -> void:
	_state = State.RECOVERY
	_state_timer = RECOVERY_TIME
	sprite.scale = _base_scale
	sprite.position = _base_sprite_pos
	if contact_hitbox != null:
		contact_hitbox.damage = contact_damage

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

func _respawn() -> void:
	super._respawn()
	_state = State.CHASE
	_state_timer = 0.0
	_dash_dir = Vector2.ZERO
	sprite.scale = _base_scale
	sprite.position = _base_sprite_pos
	if contact_hitbox != null:
		contact_hitbox.damage = contact_damage
