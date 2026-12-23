extends "res://scripts/enemy.gd"

## Этаж 2 («Материнская плата») — Враг «Конденсатор»:
## Неспешно сближается и периодически выпускает залп из 4 электрических сфер,
## чередуя крестовой (+) и диагональный (×) разряды после чёткого телеграфа.

const BulletScript = preload("res://scripts/enemy_bullet.gd")

const CELL: float = 64.0
const FIRE_RANGE: float = 6.0 * CELL
const FIRE_INTERVAL: float = 2.4
const CHARGE_TIME: float = 0.65
const BULLET_SPEED: float = 240.0
const BULLET_DAMAGE: int = 9
const BULLET_COLOR: Color = Color(0.32, 0.96, 1.0, 1.0)

var _fire_timer: float = 0.0
var _charge_left: float = 0.0
var _charging: bool = false
var _diagonal_phase: bool = false
var _base_scale: Vector2 = Vector2.ONE


func _ready() -> void:
	move_speed = 78.0
	contact_damage = 11
	gold_reward = 5
	super._ready()
	_base_scale = sprite.scale
	_fire_timer = FIRE_INTERVAL * randf_range(0.45, 0.95)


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
		if can_move and not is_stunned() and not _charging:
			if dist > 3.2 * CELL:
				velocity = _chase_velocity(player, delta)
			elif dist < 1.8 * CELL:
				var away: Vector2 = (global_position - player.global_position).normalized()
				velocity = away * current_move_speed() * 0.65

		var step: float = action_delta(delta)
		if _charging:
			_charge_left -= step
			var t: float = 1.0 - clampf(_charge_left / CHARGE_TIME, 0.0, 1.0)
			sprite.scale = _base_scale * Vector2(1.0 + 0.18 * t, 1.0 - 0.10 * t)
			sprite.modulate = status_tint().lerp(Color(1.4, 1.8, 2.0, 1.0), t)
			queue_redraw()
			if _charge_left <= 0.0:
				_charging = false
				sprite.scale = _base_scale
				sprite.modulate = status_tint()
				queue_redraw()
				_fire_cross_discharge()
				_fire_timer = FIRE_INTERVAL
		elif dist <= FIRE_RANGE:
			_fire_timer -= step
			if _fire_timer <= 0.0:
				_charging = true
				_charge_left = CHARGE_TIME
				var room := get_parent()
				if room is Node2D:
					SkillVisuals.ring(room as Node2D, global_position,
						Color(1.0, 0.88, 0.30, 0.8), 44.0, CHARGE_TIME * 0.9, 3.0)

	velocity += knockback_velocity
	if knockback_velocity.length() > 0.0:
		knockback_velocity = knockback_velocity.lerp(Vector2.ZERO, 10.0 * delta)
	move_and_slide()
	if sprite != null and absf(velocity.x) > 8.0:
		sprite.flip_h = (velocity.x < 0.0)


func _fire_cross_discharge() -> void:
	var room := get_parent()
	if room == null:
		return
	var base_angle: float = PI * 0.25 if _diagonal_phase else 0.0
	_diagonal_phase = not _diagonal_phase
	var dmg: int = scaled_damage(BULLET_DAMAGE)
	for i in range(4):
		var ang: float = base_angle + float(i) * (PI * 0.5)
		var dir: Vector2 = Vector2(cos(ang), sin(ang))
		var bullet := BulletScript.new()
		bullet.setup(dir, BULLET_SPEED, dmg, BULLET_COLOR, 7.0)
		room.add_child(bullet)
		bullet.global_position = global_position + dir * 20.0
	if room is Node2D:
		SkillVisuals.shockwave(room as Node2D, global_position, BULLET_COLOR, 48.0)


func network_cue() -> Variant:
	return _diagonal_phase if _charging else null

func _read_cue(cue: Variant) -> void:
	_charging = cue != null
	if _charging:
		_diagonal_phase = cue
	queue_redraw()

func _draw() -> void:
	if not _charging:
		return
	var base_angle: float = PI * 0.25 if _diagonal_phase else 0.0
	for i in range(4):
		var ang: float = base_angle + float(i) * (PI * 0.5)
		var dir: Vector2 = Vector2(cos(ang), sin(ang))
		draw_dashed_line(dir * 14.0, dir * 56.0, Color(0.42, 0.96, 1.0, 0.72), 2.0, 6.0)


func _respawn() -> void:
	super._respawn()
	_charging = false
	_charge_left = 0.0
	sprite.scale = _base_scale
	_fire_timer = FIRE_INTERVAL * randf_range(0.45, 0.95)
	queue_redraw()
