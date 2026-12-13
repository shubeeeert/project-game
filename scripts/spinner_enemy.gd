extends "res://scripts/enemy.gd"

## Слайм-вертушка: медленно сближается и выпускает круговой залп из восьми
## пуль. Перед залпом раскручивается и мигает — сигнал приготовиться.
## Пули живут на слое 32 и задевают только игрока, не других врагов.

const CELL: float = 64.0
const KEEP_MIN: float = 2.0 * CELL
const KEEP_MAX: float = 4.0 * CELL
const FIRE_RANGE: float = 6.0 * CELL
const BURST_INTERVAL: float = 3.2
const WINDUP_TIME: float = 0.55
const BULLET_COUNT: int = 8
const BULLET_SPEED: float = 210.0
const BULLET_DAMAGE: int = 6
const BULLET_COLOR: Color = Color(0.45, 1.0, 0.55)

const BulletScript = preload("res://scripts/enemy_bullet.gd")

var _fire_timer: float = 0.0
var _windup_left: float = 0.0
var _winding_up: bool = false
var _base_rotation: float = 0.0
var _base_scale: Vector2 = Vector2.ONE
var _recoil_tween: Tween = null

func _ready() -> void:
	super._ready()
	_base_rotation = sprite.rotation
	_base_scale = sprite.scale
	_fire_timer = BURST_INTERVAL * randf_range(0.5, 1.0)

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
	if can_act() and player != null:
		if _winding_up:
			if not is_stunned() and not is_frozen():
				_windup_left -= action_delta(delta)
			var t := 1.0 - clampf(_windup_left / WINDUP_TIME, 0.0, 1.0)
			sprite.rotation = _base_rotation + t * TAU * 2.0
			sprite.scale = _base_scale * (1.0 + 0.2 * sin(t * PI))
			sprite.modulate = status_tint().lerp(Color(0.8, 1.6, 0.9), 0.55)
			if _windup_left <= 0.0:
				_winding_up = false
				sprite.rotation = _base_rotation
				sprite.scale = _base_scale
				sprite.modulate = status_tint()
				_fire_burst()
				_fire_timer = BURST_INTERVAL
		else:
			if can_move and not is_stunned():
				var dist := global_position.distance_to(player.global_position)
				if dist < KEEP_MIN:
					var away := (global_position - player.global_position).normalized()
					velocity = away * current_move_speed() * 0.8
				elif dist > KEEP_MAX:
					velocity = _chase_velocity(player, delta)
			if not is_stunned() and not is_frozen():
				_fire_timer -= action_delta(delta)
				if _fire_timer <= 0.0:
					var dist2 := global_position.distance_to(player.global_position)
					if dist2 <= FIRE_RANGE:
						_winding_up = true
						_windup_left = WINDUP_TIME
					else:
						_fire_timer = 0.4

	velocity += knockback_velocity
	if knockback_velocity.length() > 0.0:
		knockback_velocity = knockback_velocity.lerp(Vector2.ZERO, 10.0 * delta)
	move_and_slide()

func _fire_burst() -> void:
	var room := get_parent()
	if room == null:
		return
	var offset := randf() * TAU
	for i in range(BULLET_COUNT):
		var angle := offset + TAU * float(i) / float(BULLET_COUNT)
		var dir := Vector2(cos(angle), sin(angle))
		var bullet := BulletScript.new()
		bullet.setup(dir, BULLET_SPEED, scaled_damage(BULLET_DAMAGE), BULLET_COLOR)
		room.add_child(bullet)
		bullet.global_position = global_position + dir * 26.0
	if room is Node2D:
		SkillVisuals.ring(room as Node2D, global_position, BULLET_COLOR, 42.0, 0.28, 3.0)
	if _recoil_tween != null and _recoil_tween.is_valid():
		_recoil_tween.kill()
	_recoil_tween = create_tween()
	_recoil_tween.tween_property(sprite, "scale", _base_scale * 0.82, 0.06)
	_recoil_tween.tween_property(sprite, "scale", _base_scale, 0.14)

func _respawn() -> void:
	super._respawn()
	_winding_up = false
	_windup_left = 0.0
	sprite.rotation = _base_rotation
	sprite.scale = _base_scale
	_fire_timer = BURST_INTERVAL * randf_range(0.5, 1.0)
