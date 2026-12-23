extends "res://scripts/enemy.gd"

## Этаж 3 («Рабочий стол») — Враг «Попап» (Окно ошибки):
## Внезапно «всплывает» (телепортируется) на свободную клетку комнаты на средней
## дистанции от игрока и выпускает красный снаряд системной ошибки.

const BulletScript = preload("res://scripts/enemy_bullet.gd")

const CELL: float = 64.0
const POPUP_INTERVAL: float = 3.2
const TELEGRAPH_TIME: float = 0.50
const BULLET_SPEED: float = 290.0
const BULLET_DAMAGE: int = 10
const BULLET_COLOR: Color = Color(1.0, 0.28, 0.36, 1.0)

var _popup_timer: float = 0.0
var _telegraph_left: float = 0.0
var _teleport_target: Vector2 = Vector2.ZERO
var _telegraphing: bool = false
var _base_scale: Vector2 = Vector2.ONE


func _ready() -> void:
	move_speed = 70.0
	contact_damage = 10
	gold_reward = 6
	super._ready()
	_base_scale = sprite.scale
	_popup_timer = POPUP_INTERVAL * randf_range(0.4, 0.9)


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
		if _telegraphing:
			_telegraph_left -= step
			var t: float = 1.0 - clampf(_telegraph_left / TELEGRAPH_TIME, 0.0, 1.0)
			sprite.scale = _base_scale * Vector2(1.0 - 0.35 * t, 1.0 + 0.25 * t)
			sprite.modulate = status_tint().lerp(Color(1.8, 0.55, 0.65, 0.65), t)
			if _telegraph_left <= 0.0:
				_execute_popup(player)
		else:
			if can_move and not is_stunned():
				var dist: float = global_position.distance_to(player.global_position)
				if dist < 2.5 * CELL:
					var away: Vector2 = (global_position - player.global_position).normalized()
					velocity = away * current_move_speed()
				elif dist > 5.2 * CELL:
					velocity = _chase_velocity(player, delta)
			_popup_timer -= step
			if _popup_timer <= 0.0:
				_begin_popup_telegraph(player)

	velocity += knockback_velocity
	if knockback_velocity.length() > 0.0:
		knockback_velocity = knockback_velocity.lerp(Vector2.ZERO, 10.0 * delta)
	move_and_slide()


func _begin_popup_telegraph(player: Node2D) -> void:
	_teleport_target = _pick_popup_spot(player)
	_telegraphing = true
	_telegraph_left = TELEGRAPH_TIME
	var room := get_parent()
	if room is Node2D:
		SkillVisuals.ring(room as Node2D, _teleport_target, Color(0.28, 0.66, 1.0, 0.92), 34.0, TELEGRAPH_TIME, 3.5)


func _execute_popup(player: Node2D) -> void:
	preload("res://scripts/audio_event.gd").sfx(self, "glitch")
	_telegraphing = false
	_popup_timer = POPUP_INTERVAL
	var room := get_parent()
	if room is Node2D:
		SkillVisuals.burst(room as Node2D, global_position, Color(0.32, 0.68, 1.0, 0.9), 24.0, 0.20)
	global_position = _teleport_target
	_nav_path.clear()
	_nav_index = 0
	sprite.scale = _base_scale * 1.24
	sprite.modulate = status_tint()
	var tw := create_tween()
	tw.tween_property(sprite, "scale", _base_scale, 0.14)
	if room is Node2D:
		SkillVisuals.ring(room as Node2D, global_position, BULLET_COLOR, 38.0, 0.30, 4.0)
	_fire_error_bolt(player)


func _fire_error_bolt(player: Node2D) -> void:
	var room := get_parent()
	if room == null or player == null:
		return
	var dir: Vector2 = (player.global_position - global_position).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.RIGHT
	var bullet := BulletScript.new()
	bullet.setup(dir, BULLET_SPEED, scaled_damage(BULLET_DAMAGE), BULLET_COLOR, 7.0)
	room.add_child(bullet)
	bullet.global_position = global_position + dir * 20.0


func _pick_popup_spot(player: Node2D) -> Vector2:
	var room := get_parent()
	if room is Node2D and room.has_method("world_to_grid") and room.has_method("grid_to_world") and room.has_method("is_valid_grid_pos"):
		var p_cell: Vector2i = room.world_to_grid(room.to_local(player.global_position))
		var best_candidates: Array[Vector2i] = []
		for dx in range(-4, 5):
			for dy in range(-4, 5):
				var dist_sq: int = dx * dx + dy * dy
				if dist_sq < 6 or dist_sq > 20:
					continue
				var c: Vector2i = p_cell + Vector2i(dx, dy)
				if room.is_valid_grid_pos(c):
					best_candidates.append(c)
		if not best_candidates.is_empty():
			var chosen: Vector2i = best_candidates[randi() % best_candidates.size()]
			var local_pos: Vector2 = room.grid_to_world(chosen)
			return (room as Node2D).to_global(local_pos)
	return global_position


func _respawn() -> void:
	super._respawn()
	_telegraphing = false
	_telegraph_left = 0.0
	sprite.scale = _base_scale
	_popup_timer = POPUP_INTERVAL * randf_range(0.4, 0.9)
