extends "res://scripts/enemy.gd"

## Слайм-призыватель: держится на дистанции и вызывает миньонов.
## Призванные враги учитываются комнатой, поэтому зачистка не откроется,
## пока не убить и призывателя, и его свиту. Миньонов не больше четырёх.

const CELL: float = 64.0
const KEEP_MIN: float = 3.0 * CELL
const KEEP_MAX: float = 5.5 * CELL
const SUMMON_RANGE: float = 7.0 * CELL
const SUMMON_INTERVAL: float = 6.0
const SUMMON_WINDUP: float = 0.6
const MAX_MINIONS: int = 4
const MINION_TYPES: Array[String] = ["normal", "fast"]
const MINION_SCENES: Dictionary = {
	"normal": "res://scenes/enemies/Enemy.tscn",
	"fast": "res://scenes/enemies/FastEnemy.tscn",
}

var _summon_timer: float = 0.0
var _cast_left: float = 0.0
var _minions: Array = []
var _base_scale: Vector2 = Vector2.ONE

func _ready() -> void:
	super._ready()
	_base_scale = sprite.scale
	_summon_timer = SUMMON_INTERVAL * randf_range(0.7, 1.0)

func alive_minion_count() -> int:
	var alive: Array = []
	for minion in _minions:
		if is_instance_valid(minion) and not minion.is_queued_for_deletion() and not minion.is_respawning:
			alive.append(minion)
	_minions = alive
	return alive.size()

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
			var t := 1.0 - clampf(_cast_left / SUMMON_WINDUP, 0.0, 1.0)
			sprite.scale = _base_scale * (1.0 + 0.16 * sin(t * PI))
			sprite.modulate = status_tint().lerp(Color(0.85, 0.5, 1.6), 0.55)
			if _cast_left <= 0.0:
				sprite.scale = _base_scale
				sprite.modulate = status_tint()
				_summon_minions()
		else:
			if can_move and not is_stunned():
				var dist := global_position.distance_to(player.global_position)
				if dist < KEEP_MIN:
					var away := (global_position - player.global_position).normalized()
					velocity = away * current_move_speed()
				elif dist > KEEP_MAX:
					velocity = _chase_velocity(player, delta)
			if not is_stunned() and not is_frozen():
				_summon_timer -= action_delta(delta)
				if _summon_timer <= 0.0:
					var dist2 := global_position.distance_to(player.global_position)
					if dist2 <= SUMMON_RANGE and alive_minion_count() < MAX_MINIONS:
						_cast_left = SUMMON_WINDUP
					else:
						_summon_timer = 0.75

	velocity += knockback_velocity
	if knockback_velocity.length() > 0.0:
		knockback_velocity = knockback_velocity.lerp(Vector2.ZERO, 10.0 * delta)
	move_and_slide()
	if sprite != null and absf(velocity.x) > 8.0:
		sprite.flip_h = (velocity.x < 0.0)

func _summon_minions() -> void:
	preload("res://scripts/audio_event.gd").sfx(self, "skill_ice")
	_summon_timer = SUMMON_INTERVAL
	var room := get_parent()
	if room == null:
		return
	if room is Node2D:
		SkillVisuals.burst(room as Node2D, global_position, Color(0.84, 0.40, 1.0, 1.0), 34.0, 0.30)
	var count := randi_range(1, 2)
	for i in range(count):
		if alive_minion_count() >= MAX_MINIONS:
			break
		var minion = _spawn_minion(room)
		if minion != null:
			_minions.append(minion)
			if room is Node2D and minion is Node2D:
				SkillVisuals.summon_vortex(room as Node2D, (minion as Node2D).global_position)

func _spawn_minion(room):
	var kind: String = MINION_TYPES[randi() % MINION_TYPES.size()]
	# В реальной комнате используем её спавн: миньон попадёт в active_enemies.
	if room.has_method("summon_enemy"):
		var cell: Vector2i = _minion_cell(room)
		if cell != Vector2i(-1, -1):
			var summoned = room.summon_enemy(kind, cell)
			if summoned != null:
				summoned.add_to_group("summoned_minion")
				return summoned
	# Фолбэк для тестов и нестандартных владельцев.
	var path := String(MINION_SCENES.get(kind, MINION_SCENES["normal"]))
	var scene: PackedScene = load(path)
	if scene == null:
		return null
	var minion = scene.instantiate()
	room.add_child(minion)
	var spawn_offset := Vector2(CELL, 0).rotated(randf() * TAU)
	minion.global_position = global_position + spawn_offset
	minion.persistent_death = true
	if minion.has_method("set_action_delay"):
		minion.set_action_delay(0.4)
	minion.add_to_group("summoned_minion")
	return minion

func _minion_cell(room) -> Vector2i:
	if not (room is Node2D) or not room.has_method("world_to_grid") or not room.has_method("is_valid_grid_pos"):
		return Vector2i(-1, -1)
	var self_cell: Vector2i = room.world_to_grid(room.to_local(global_position))
	var player := CombatTargets.nearest_player(get_tree(), global_position)
	var player_cell := Vector2i(-9, -9)
	if player != null:
		player_cell = room.world_to_grid(room.to_local(player.global_position))
	var candidates: Array[Vector2i] = [
		self_cell + Vector2i(1, 0), self_cell + Vector2i(-1, 0),
		self_cell + Vector2i(0, 1), self_cell + Vector2i(0, -1),
		self_cell + Vector2i(1, 1), self_cell + Vector2i(-1, 1),
		self_cell + Vector2i(1, -1), self_cell + Vector2i(-1, -1),
	]
	candidates.shuffle()
	for cell in candidates:
		if cell == player_cell:
			continue
		if room.is_valid_grid_pos(cell):
			return cell
	return Vector2i(-1, -1)

func _respawn() -> void:
	super._respawn()
	_cast_left = 0.0
	_summon_timer = SUMMON_INTERVAL * randf_range(0.7, 1.0)
	sprite.scale = _base_scale
	_minions.clear()
