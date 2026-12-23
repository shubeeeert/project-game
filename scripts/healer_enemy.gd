extends "res://scripts/enemy.gd"

## Слайм-лекарь: держится позади союзников и лечит самого раненого врага
## рядом с зелёным энергетическим лучом и 32-битной аурой лечения.

const CELL: float = 64.0
const KEEP_MIN: float = 2.5 * CELL
const KEEP_MAX: float = 4.5 * CELL
const HEAL_RADIUS: float = 3.0 * CELL
const HEAL_INTERVAL: float = 4.0
const CAST_TIME: float = 0.5
const HEAL_AMOUNT: int = 20
const HEAL_COLOR: Color = Color(0.35, 1.0, 0.65, 0.9)

const SkillVisuals = preload("res://scripts/skill_visuals.gd")

var _heal_timer: float = 0.0
var _cast_left: float = 0.0
var _remote_endpoint := Vector2.ZERO
var _heal_target: Node2D = null
var _base_scale: Vector2 = Vector2.ONE

func _ready() -> void:
	super._ready()
	_base_scale = sprite.scale
	_heal_timer = HEAL_INTERVAL * randf_range(0.6, 1.0)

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
		if _cast_left > 0.0:
			if not is_stunned() and not is_frozen():
				_cast_left -= action_delta(delta)
			var t := 1.0 - clampf(_cast_left / CAST_TIME, 0.0, 1.0)
			sprite.scale = _base_scale * (1.0 + 0.14 * sin(t * PI))
			sprite.modulate = status_tint().lerp(Color(0.5, 1.4, 0.8), 0.55)
			queue_redraw()
			if _cast_left <= 0.0:
				sprite.scale = _base_scale
				sprite.modulate = status_tint()
				_apply_heal()
				queue_redraw()
		else:
			if can_move and not is_stunned():
				var dist := global_position.distance_to(player.global_position)
				if dist < KEEP_MIN:
					var diff := global_position - player.global_position
					var away := diff.normalized() if diff.length_squared() > 0.0001 else Vector2.RIGHT
					velocity = away * current_move_speed() * 0.9
				elif dist > KEEP_MAX:
					velocity = _chase_velocity(player, delta)
			if not is_stunned() and not is_frozen():
				_heal_timer -= action_delta(delta)
				if _heal_timer <= 0.0:
					var target := _find_heal_target()
					if target != null:
						_heal_target = target
						_cast_left = CAST_TIME
					else:
						_heal_timer = 0.5

	velocity += knockback_velocity
	if knockback_velocity.length() > 0.0:
		knockback_velocity = knockback_velocity.lerp(Vector2.ZERO, 10.0 * delta)
	move_and_slide()
	if sprite != null and absf(velocity.x) > 8.0:
		sprite.flip_h = (velocity.x < 0.0)

func network_cue() -> Variant:
	return _heal_target.global_position if _cast_left > 0 and is_instance_valid(_heal_target) else null

func _read_cue(cue: Variant) -> void:
	_cast_left = 1.0 if cue != null else 0.0
	if cue != null:
		_remote_endpoint = cue
	queue_redraw()

func _draw() -> void:
	if _cast_left > 0.0 and (network_mirror or is_instance_valid(_heal_target)):
		var target_local := to_local(_remote_endpoint if network_mirror else _heal_target.global_position)
		draw_line(Vector2.ZERO, target_local, Color(0.35, 1.0, 0.65, 0.45), 6.0, false)
		draw_line(Vector2.ZERO, target_local, Color(0.88, 1.0, 0.94, 0.85), 2.0, false)

func _find_heal_target() -> Node2D:
	var best: Node2D = null
	var best_missing: int = 0
	var room := get_parent()
	for node in get_tree().get_nodes_in_group("enemy"):
		if node == self or not (node is Node2D) or node.get_parent() != room:
			continue
		if node.is_respawning:
			continue
		var other_health = node.get("health")
		if other_health == null or other_health.is_dead():
			continue
		var missing: int = int(other_health.max_health) - int(other_health.current_health)
		if missing <= 0:
			continue
		if global_position.distance_to((node as Node2D).global_position) > HEAL_RADIUS:
			continue
		if missing > best_missing:
			best_missing = missing
			best = node as Node2D
	return best

func _apply_heal() -> void:
	var target := _heal_target
	_heal_target = null
	_heal_timer = HEAL_INTERVAL
	# Если прежняя цель успела погибнуть, ищем другого раненого союзника.
	if not is_instance_valid(target) or target.get("is_respawning") == true:
		target = _find_heal_target()
	if not is_instance_valid(target):
		return
	var target_health = target.get("health")
	if target_health == null or target_health.is_dead():
		return
	target_health.heal(HEAL_AMOUNT)
	var room := get_parent() as Node2D
	if room != null:
		SkillVisuals.heal_pulse(room, target.global_position, HEAL_AMOUNT)

func _respawn() -> void:
	super._respawn()
	_cast_left = 0.0
	_heal_target = null
	sprite.scale = _base_scale
	_heal_timer = HEAL_INTERVAL * randf_range(0.6, 1.0)
	queue_redraw()
