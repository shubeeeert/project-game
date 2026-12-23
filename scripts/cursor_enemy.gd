extends "res://scripts/enemy.gd"

## Этаж 3 («Рабочий стол») — Враг «Курсор»:
## Шустрый системный указатель, атакующий фирменным «двойным кликом»:
## два быстрых последовательных выпада с телеграфом голубого кольца клика.

const CELL: float = 64.0
const ATTACK_RANGE: float = 5.5 * CELL
const WINDUP_TIME: float = 0.40
const DASH_TIME: float = 0.22
const DASH_SPEED: float = 470.0
const CLICK_PAUSE: float = 0.16
const COOLDOWN_TIME: float = 1.45
const CLICK_DAMAGE: int = 14

enum State { HOVER, WINDUP, DASH, BETWEEN_CLICKS, COOLDOWN }

var _state: int = State.HOVER
var _timer: float = 0.0
var _clicks_left: int = 0
var _dash_dir: Vector2 = Vector2.RIGHT
var _base_scale: Vector2 = Vector2.ONE


func _ready() -> void:
	move_speed = 122.0
	contact_damage = 11
	gold_reward = 6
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
		State.HOVER:
			if player != null and can_act() and can_move and not is_stunned():
				var dist: float = global_position.distance_to(player.global_position)
				if dist <= ATTACK_RANGE and dist >= 1.4 * CELL:
					_clicks_left = 2
					_begin_click_windup(player)
				elif dist > ATTACK_RANGE:
					velocity = _chase_velocity(player, delta)
				else:
					var away: Vector2 = (global_position - player.global_position).normalized()
					velocity = away * current_move_speed() * 0.85
		State.WINDUP:
			if not is_frozen() and not is_stunned():
				if player != null and _timer > 0.12:
					var diff: Vector2 = player.global_position - global_position
					if diff.length_squared() > 0.01:
						_dash_dir = diff.normalized()
				sprite.scale = _base_scale * Vector2(0.86, 1.15)
				_timer -= action_delta(delta)
				if _timer <= 0.0:
					_launch_click_dash()
		State.DASH:
			if is_frozen() or is_stunned():
				_end_combo()
			else:
				_timer -= delta
				velocity = _dash_dir * DASH_SPEED * maxf(action_speed(), 0.35)
				if _timer <= 0.0:
					_after_dash()
		State.BETWEEN_CLICKS:
			if not is_frozen() and not is_stunned():
				_timer -= action_delta(delta)
				if _timer <= 0.0:
					if player != null and _clicks_left > 0:
						_begin_click_windup(player, 0.22)
					else:
						_end_combo()
		State.COOLDOWN:
			if not is_frozen():
				_timer -= action_delta(delta)
				if _timer <= 0.0:
					_state = State.HOVER

	velocity += knockback_velocity
	if knockback_velocity.length() > 0.0:
		knockback_velocity = knockback_velocity.lerp(Vector2.ZERO, 10.0 * delta)
	move_and_slide()

	if _state == State.DASH and get_slide_collision_count() > 0:
		for i in range(get_slide_collision_count()):
			var col := get_slide_collision(i)
			var collider := col.get_collider()
			if collider != null and not collider.is_in_group("enemy"):
				_after_dash()
				break


func _begin_click_windup(player: Node2D, windup_override: float = WINDUP_TIME) -> void:
	_state = State.WINDUP
	_timer = windup_override
	var diff: Vector2 = player.global_position - global_position
	_dash_dir = diff.normalized() if diff.length_squared() > 0.01 else Vector2.RIGHT
	var room := get_parent()
	if room is Node2D:
		SkillVisuals.ring(room as Node2D, global_position, Color(0.48, 0.96, 1.0, 0.9), 34.0, windup_override, 3.0)


func _launch_click_dash() -> void:
	preload("res://scripts/audio_event.gd").sfx(self, "ui_click")
	_clicks_left -= 1
	_state = State.DASH
	_timer = DASH_TIME
	sprite.scale = _base_scale * Vector2(1.18, 0.85)
	if contact_hitbox != null:
		contact_hitbox.damage = scaled_damage(CLICK_DAMAGE)
	var room := get_parent()
	if room is Node2D:
		SkillVisuals.burst(room as Node2D, global_position, Color(0.55, 0.96, 1.0, 1.0), 26.0, 0.20)


func _after_dash() -> void:
	sprite.scale = _base_scale
	if contact_hitbox != null:
		contact_hitbox.damage = contact_damage
	if _clicks_left > 0:
		_state = State.BETWEEN_CLICKS
		_timer = CLICK_PAUSE
	else:
		_end_combo()


func _end_combo() -> void:
	_state = State.COOLDOWN
	_timer = COOLDOWN_TIME
	_clicks_left = 0
	sprite.scale = _base_scale
	if contact_hitbox != null:
		contact_hitbox.damage = contact_damage


func _respawn() -> void:
	super._respawn()
	_state = State.HOVER
	_timer = 0.0
	_clicks_left = 0
	sprite.scale = _base_scale
	if contact_hitbox != null:
		contact_hitbox.damage = contact_damage
