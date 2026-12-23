extends "res://scripts/enemy.gd"

## Этаж 3 («Рабочий стол») — Враг «Антивирус»:
## Сканирующий страж на средней дистанции. Проводит изумрудный радарный импульс
## и выпускает сдвоенный параллельный залп лучей сканера.

const BulletScript = preload("res://scripts/enemy_bullet.gd")

const CELL: float = 64.0
const KEEP_MIN: float = 3.2 * CELL
const KEEP_MAX: float = 5.0 * CELL
const FIRE_RANGE: float = 6.2 * CELL
const FIRE_INTERVAL: float = 2.15
const SCAN_WINDUP: float = 0.58
const BULLET_SPEED: float = 310.0
const BULLET_DAMAGE: int = 9
const BULLET_COLOR: Color = Color(0.24, 1.0, 0.78, 1.0)
const TWIN_OFFSET: float = 15.0

var _fire_timer: float = 0.0
var _windup_left: float = 0.0
var _scanning: bool = false
var _aim_dir: Vector2 = Vector2.RIGHT
var _base_scale: Vector2 = Vector2.ONE


func _ready() -> void:
	move_speed = 86.0
	contact_damage = 12
	gold_reward = 7
	super._ready()
	_base_scale = sprite.scale
	_fire_timer = FIRE_INTERVAL * randf_range(0.4, 0.95)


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
		if can_move and not is_stunned() and not _scanning:
			if dist > KEEP_MAX:
				velocity = _chase_velocity(player, delta)
			elif dist < KEEP_MIN:
				var away: Vector2 = (global_position - player.global_position).normalized()
				velocity = away * current_move_speed() * 0.78

		var step: float = action_delta(delta)
		if _scanning:
			_windup_left -= step
			if _windup_left > 0.14:
				var d: Vector2 = player.global_position - global_position
				if d.length_squared() > 0.01:
					_aim_dir = d.normalized()
			var t: float = 1.0 - clampf(_windup_left / SCAN_WINDUP, 0.0, 1.0)
			sprite.scale = _base_scale * (1.0 + 0.14 * sin(t * PI))
			sprite.modulate = status_tint().lerp(Color(0.65, 1.9, 1.65, 1.0), t * 0.85)
			queue_redraw()
			if _windup_left <= 0.0:
				_scanning = false
				sprite.scale = _base_scale
				sprite.modulate = status_tint()
				queue_redraw()
				_fire_twin_beams()
				_fire_timer = FIRE_INTERVAL
		elif dist <= FIRE_RANGE:
			_fire_timer -= step
			if _fire_timer <= 0.0:
				_scanning = true
				_windup_left = SCAN_WINDUP
				var d2: Vector2 = player.global_position - global_position
				_aim_dir = d2.normalized() if d2.length_squared() > 0.01 else Vector2.RIGHT
				var room := get_parent()
				if room is Node2D:
					SkillVisuals.ring(room as Node2D, global_position, BULLET_COLOR, 42.0, SCAN_WINDUP, 2.5)

	velocity += knockback_velocity
	if knockback_velocity.length() > 0.0:
		knockback_velocity = knockback_velocity.lerp(Vector2.ZERO, 10.0 * delta)
	move_and_slide()


func _fire_twin_beams() -> void:
	var room := get_parent()
	if room == null:
		return
	var perp: Vector2 = Vector2(-_aim_dir.y, _aim_dir.x)
	var dmg: int = scaled_damage(BULLET_DAMAGE)
	for side: float in [-1.0, 1.0]:
		var bullet := BulletScript.new()
		bullet.setup(_aim_dir, BULLET_SPEED, dmg, BULLET_COLOR, 6.5)
		room.add_child(bullet)
		bullet.global_position = global_position + _aim_dir * 20.0 + perp * (side * TWIN_OFFSET)
	if room is Node2D:
		SkillVisuals.burst(room as Node2D, global_position + _aim_dir * 18.0, BULLET_COLOR, 28.0, 0.22)


func network_cue() -> Variant:
	return _aim_dir if _scanning else null

func _read_cue(cue: Variant) -> void:
	_scanning = cue != null
	if _scanning:
		_aim_dir = cue
	queue_redraw()

func _draw() -> void:
	if not _scanning:
		return
	var perp: Vector2 = Vector2(-_aim_dir.y, _aim_dir.x)
	for side: float in [-1.0, 1.0]:
		var start_pt: Vector2 = perp * (side * TWIN_OFFSET)
		draw_dashed_line(start_pt, start_pt + _aim_dir * 140.0, Color(0.28, 1.0, 0.80, 0.65), 2.0, 8.0)


func _respawn() -> void:
	super._respawn()
	_scanning = false
	_windup_left = 0.0
	sprite.scale = _base_scale
	_fire_timer = FIRE_INTERVAL * randf_range(0.4, 0.95)
	queue_redraw()
