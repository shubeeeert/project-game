extends "res://scripts/enemy.gd"

## Этаж 2 («Материнская плата») — Враг «Диод»:
## Движется и делает стремительные рывки строго по 90-градусным осям (шинам платы).
## Выровнявшись с игроком по X или Y, телеграфирует зелёный луч и проносится вперёд.

const CELL: float = 64.0
const ALIGN_TOLERANCE: float = 40.0
const DASH_RANGE: float = 6.5 * CELL
const WINDUP_TIME: float = 0.48
const DASH_TIME: float = 0.34
const DASH_SPEED: float = 560.0
const COOLDOWN_TIME: float = 1.05
const DASH_DAMAGE: int = 15

enum State { ALIGN, WINDUP, DASH, COOLDOWN }

var _state: int = State.ALIGN
var _timer: float = 0.0
var _dash_dir: Vector2 = Vector2.RIGHT
var _trail_timer: float = 0.0
var _base_scale: Vector2 = Vector2.ONE


func _ready() -> void:
	move_speed = 118.0
	contact_damage = 11
	gold_reward = 5
	super._ready()
	_base_scale = sprite.scale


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
		State.ALIGN:
			_process_align(delta, player)
		State.WINDUP:
			_process_windup(delta)
		State.DASH:
			_process_dash(delta)
		State.COOLDOWN:
			_timer -= action_delta(delta)
			if _timer <= 0.0:
				_state = State.ALIGN

	velocity += knockback_velocity
	if knockback_velocity.length() > 0.0:
		knockback_velocity = knockback_velocity.lerp(Vector2.ZERO, 10.0 * delta)
	move_and_slide()

	if sprite != null and _dash_dir.x != 0.0 and _state in [State.WINDUP, State.DASH]:
		sprite.flip_h = (_dash_dir.x < 0.0)
	elif sprite != null and absf(velocity.x) > 8.0:
		sprite.flip_h = (velocity.x < 0.0)

	if _state == State.DASH and get_slide_collision_count() > 0:
		for i in range(get_slide_collision_count()):
			var col := get_slide_collision(i)
			var collider := col.get_collider()
			if collider != null and not collider.is_in_group("enemy"):
				var room := get_parent()
				if room is Node2D:
					SkillVisuals.burst(room as Node2D, global_position + _dash_dir * 14.0,
						Color(0.28, 1.0, 0.56, 1.0), 28.0, 0.22)
				_finish_dash()
				break


func _process_align(delta: float, player: Node2D) -> void:
	if player == null or not can_act() or not can_move or is_stunned():
		return
	var diff: Vector2 = player.global_position - global_position
	var dist: float = diff.length()
	if dist <= DASH_RANGE:
		if absf(diff.y) <= ALIGN_TOLERANCE and absf(diff.x) > 24.0:
			_start_windup(Vector2(signf(diff.x), 0.0))
			return
		if absf(diff.x) <= ALIGN_TOLERANCE and absf(diff.y) > 24.0:
			_start_windup(Vector2(0.0, signf(diff.y)))
			return
	# Выравниваемся по ближайшей оси, используя навигацию вокруг препятствий.
	velocity = _chase_velocity(player, delta)


func _start_windup(dir: Vector2) -> void:
	preload("res://scripts/audio_event.gd").sfx(self, "glitch")
	_state = State.WINDUP
	_timer = WINDUP_TIME
	_dash_dir = dir
	sprite.scale = _base_scale * Vector2(1.16, 0.84)
	queue_redraw()


func _process_windup(delta: float) -> void:
	if is_frozen() or is_stunned():
		return
	sprite.modulate = status_tint().lerp(Color(0.55, 1.85, 0.95, 1.0), 0.72)
	_timer -= action_delta(delta)
	queue_redraw()
	if _timer <= 0.0:
		_state = State.DASH
		_timer = DASH_TIME
		_trail_timer = 0.0
		if contact_hitbox != null:
			contact_hitbox.damage = scaled_damage(DASH_DAMAGE)
		var room := get_parent()
		if room is Node2D:
			SkillVisuals.burst(room as Node2D, global_position, Color(0.32, 1.0, 0.56, 1.0), 26.0, 0.20)
		queue_redraw()


func _process_dash(delta: float) -> void:
	if is_frozen() or is_stunned():
		_finish_dash()
		return
	_timer -= delta
	velocity = _dash_dir * DASH_SPEED * maxf(action_speed(), 0.35)
	_trail_timer -= delta
	if _trail_timer <= 0.0:
		_trail_timer = 0.045
		var room := get_parent()
		if room is Node2D:
			SkillVisuals.trail(room as Node2D, global_position, Color(0.28, 1.0, 0.56, 0.9))
	if _timer <= 0.0:
		_finish_dash()


func _finish_dash() -> void:
	_state = State.COOLDOWN
	_timer = COOLDOWN_TIME
	sprite.scale = _base_scale
	sprite.modulate = status_tint()
	if contact_hitbox != null:
		contact_hitbox.damage = contact_damage
	queue_redraw()


func network_cue() -> Variant:
	return _dash_dir if _state == State.WINDUP else null

func _read_cue(cue: Variant) -> void:
	_state = State.WINDUP if cue != null else State.ALIGN
	if cue != null:
		_dash_dir = cue
	queue_redraw()

func _draw() -> void:
	if _state == State.WINDUP:
		draw_dashed_line(Vector2.ZERO, _dash_dir * (DASH_SPEED * DASH_TIME * 0.9),
			Color(0.30, 1.0, 0.58, 0.82), 3.0, 8.0)


func _respawn() -> void:
	super._respawn()
	_state = State.ALIGN
	_timer = 0.0
	sprite.scale = _base_scale
	if contact_hitbox != null:
		contact_hitbox.damage = contact_damage
	queue_redraw()
