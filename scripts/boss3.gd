extends "res://scripts/enemy.gd"

## Третий босс: «Микросхема» — тёмно-бардовый трёхглазый блоб 2x2 клетки.
##
## Три атаки, выбираемые из перемешанной колоды со случайными паузами:
##   1. Рычание: 5 секунд рычит, с потолка падают куски микросхем (урон 20).
##   2. Лазеры: 3 поочерёдных выстрела в игрока. Лазер отражается от стен
##      и препятствий и летит до 15 клеток (урон 30).
##   3. Яростные прыжки: 5–7 быстрых прыжков по комнате. После каждого
##      приземления босс сотрясает землю и выпускает 4 лазера в стороны.
##
## Контактный урон — 25 (как у остальных боссов).

enum State {
	COOLDOWN,
	ROAR,
	LASERS,
	JUMP_PREP,
	JUMP_AIR,
	JUMP_PAUSE,
}

const CELL: float = 64.0
const FOOTPRINT_CELLS: int = 2
const FOOTPRINT_SIZE: float = CELL * FOOTPRINT_CELLS

# Атака 1: рычание.
const ROAR_DURATION: float = 5.0
const ROAR_DEBRIS_MIN: float = 0.30
const ROAR_DEBRIS_MAX: float = 0.52
const ROAR_DEBRIS_DAMAGE: int = 20
const ROAR_PLAYER_BIAS: float = 0.4

# Атака 2: лазеры.
const LASER_SHOTS: int = 3
const LASER_DAMAGE: int = 30
const LASER_RANGE_CELLS: int = 15
const LASER_WINDUP_TIME: float = 0.45
const LASER_SHOT_INTERVAL: float = 0.38
const LASER_COLOR: Color = Color(1.0, 0.28, 0.55, 1.0)

# Атака 3: яростные прыжки.
const JUMP_COUNT_MIN: int = 5
const JUMP_COUNT_MAX: int = 7
const JUMP_PREP_TIME: float = 0.55
const JUMP_AIR_TIME: float = 0.28
const JUMP_HEIGHT: float = 110.0
const JUMP_PAUSE_TIME: float = 0.14
const JUMP_LASERS: int = 4
const JUMP_LASER_DAMAGE: int = 30
const JUMP_LASER_COLOR: Color = Color(1.0, 0.55, 0.2, 1.0)

const COOLDOWN_MIN: float = 1.2
const COOLDOWN_MAX: float = 2.4

const LaserScript = preload("res://scripts/boss_laser.gd")
const DebrisScript = preload("res://scripts/boss_debris.gd")
const ShockwaveScript = preload("res://scripts/boss_shockwave.gd")

var _state: int = State.COOLDOWN
var _state_timer: float = 0.0
var _cooldown_left: float = 0.0

var _base_scale: Vector2 = Vector2.ONE
var _base_sprite_pos: Vector2 = Vector2.ZERO
var _base_sprite_rotation: float = 0.0
var _base_collision_mask: int = 0

# Рычание.
var _debris_timer: float = 0.0
var _roar_time: float = 0.0

# Лазеры.
var _shots_left: int = 0
var _shot_timer: float = 0.0

# Прыжки.
var _jumps_left: int = 0
var _jump_start: Vector2 = Vector2.ZERO
var _jump_end: Vector2 = Vector2.ZERO
var _jump_time: float = 0.0
var _jump_landed: bool = false

# Счётчики для тестов и отладки.
var debris_spawned: int = 0
var lasers_fired: int = 0
var jumps_done: int = 0

# Колода атак и собственный ГПСЧ: не трогаем глобальный генератор, чтобы
# юнит-тесты босса не влияли на генерацию этажей.
var _attack_bag: Array[int] = []
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	super._ready()
	_base_scale = sprite.scale
	_base_sprite_pos = sprite.position
	_base_sprite_rotation = sprite.rotation
	_base_collision_mask = collision_mask
	# Босс не использует базовое преследование.
	can_move = false
	_rng.randomize()
	_cooldown_left = _rng.randf_range(COOLDOWN_MIN, COOLDOWN_MAX)
	_state = State.COOLDOWN
	_state_timer = 0.0

func _physics_process(delta: float) -> void:
	if is_respawning:
		return

	_process_statuses(delta)

	if is_action_delayed:
		action_delay_timer -= action_delta(delta)
		if action_delay_timer <= 0.0:
			action_delay_timer = 0.0
			is_action_delayed = false

	if not can_act():
		velocity = Vector2.ZERO
		if knockback_velocity.length() > 0.0:
			knockback_velocity = knockback_velocity.lerp(Vector2.ZERO, 10.0 * delta)
		move_and_slide()
		return

	match _state:
		State.COOLDOWN:
			_process_cooldown(delta)
		State.ROAR:
			_process_roar(delta)
		State.LASERS:
			_process_lasers(delta)
		State.JUMP_PREP:
			_process_jump_prep(delta)
		State.JUMP_AIR:
			_process_jump_air(delta)
		State.JUMP_PAUSE:
			_process_jump_pause(delta)

	# В воздухе позиция задаётся вручную, физическое движение не нужно.
	if _state == State.JUMP_AIR:
		return

	if knockback_velocity.length() > 0.1:
		velocity += knockback_velocity
		knockback_velocity = knockback_velocity.lerp(Vector2.ZERO, 10.0 * delta)
	elif knockback_velocity.length() > 0.0:
		knockback_velocity = knockback_velocity.lerp(Vector2.ZERO, 10.0 * delta)
	move_and_slide()

# ============================================
# УТИЛИТЫ
# ============================================

func _player() -> Node2D:
	if not is_inside_tree():
		return null
	var p := CombatTargets.nearest_player(get_tree(), global_position)
	return p as Node2D if p is Node2D else null

func _room() -> Node2D:
	return get_parent() as Node2D

func _random_cooldown() -> void:
	_cooldown_left = _rng.randf_range(COOLDOWN_MIN, COOLDOWN_MAX)
	_state = State.COOLDOWN
	_state_timer = 0.0
	_reset_visual()

func _reset_visual() -> void:
	if is_instance_valid(sprite):
		sprite.visible = true
		sprite.scale = _base_scale
		sprite.position = _base_sprite_pos
		sprite.rotation = _base_sprite_rotation
		sprite.modulate = status_tint()

func _clamp_to_room(global_pos: Vector2) -> Vector2:
	var room := _room()
	if room == null:
		return global_pos
	var local := room.to_local(global_pos)
	return room.to_global(_clamp_boss_center_local(local))

func _clamp_boss_center_local(local_pos: Vector2) -> Vector2:
	var half := FOOTPRINT_SIZE * 0.5
	var min_x := -RoomGrid.ROOM_WIDTH * 0.5 + RoomGrid.WALL_THICKNESS + half
	var max_x := RoomGrid.ROOM_WIDTH * 0.5 - RoomGrid.WALL_THICKNESS - half
	var min_y := -RoomGrid.ROOM_HEIGHT * 0.5 + RoomGrid.WALL_THICKNESS + half
	var max_y := RoomGrid.ROOM_HEIGHT * 0.5 - RoomGrid.WALL_THICKNESS - half
	return Vector2(clampf(local_pos.x, min_x, max_x), clampf(local_pos.y, min_y, max_y))

func _shake_ground(strength: float, duration: float) -> void:
	if not is_inside_tree():
		return
	var camera := get_tree().get_first_node_in_group("game_camera")
	if camera != null and camera.has_method("shake"):
		camera.shake(strength, duration)

func _spawn_shockwave(radius: float, duration: float, color: Color) -> void:
	var room := _room()
	if room == null:
		return
	var wave := ShockwaveScript.new()
	wave.setup(radius, duration, color)
	room.add_child(wave)
	wave.global_position = global_position

# ============================================
# COOLDOWN / ВЫБОР АТАКИ
# ============================================

func _process_cooldown(delta: float) -> void:
	velocity = Vector2.ZERO
	_reset_visual()
	_cooldown_left -= action_delta(delta)
	if _cooldown_left > 0.0:
		return
	_choose_attack()

func _choose_attack() -> void:
	var p := _player()
	if p == null:
		_cooldown_left = 0.2
		return
	if _attack_bag.is_empty():
		_shuffle_attack_bag()
	var attack: int = _attack_bag.pop_back()
	match attack:
		0:
			_start_roar()
		1:
			_start_lasers()
		_:
			_start_jump_sequence()

func _shuffle_attack_bag() -> void:
	_attack_bag = [0, 1, 2]
	for i in range(_attack_bag.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp: int = _attack_bag[i]
		_attack_bag[i] = _attack_bag[j]
		_attack_bag[j] = tmp

# ============================================
# АТАКА 1: РЫЧАНИЕ
# ============================================

func _start_roar() -> void:
	SoundManager.sfx(self, "boss_death")
	_state = State.ROAR
	_state_timer = ROAR_DURATION
	_debris_timer = 0.25
	_roar_time = 0.0
	velocity = Vector2.ZERO
	_shake_ground(3.0, 0.25)
	_spawn_shockwave(130.0, 0.45, Color(1.0, 0.35, 0.25, 0.9))

func _process_roar(delta: float) -> void:
	velocity = Vector2.ZERO
	var step := action_delta(delta)
	_state_timer -= step
	_roar_time += step

	var pulse := 1.0 + 0.06 * sin(_roar_time * 18.0)
	sprite.scale = _base_scale * pulse
	sprite.position = _base_sprite_pos + Vector2(sin(_roar_time * 37.0) * 2.0, 0)
	sprite.modulate = status_tint().lerp(Color(1.0, 0.35, 0.25), 0.45 + 0.12 * sin(_roar_time * 10.0))

	_debris_timer -= step
	if _debris_timer <= 0.0:
		_spawn_debris()
		_debris_timer = _rng.randf_range(ROAR_DEBRIS_MIN, ROAR_DEBRIS_MAX)
		if _rng.randf() < 0.25:
			_shake_ground(1.5, 0.08)

	if _state_timer <= 0.0:
		_random_cooldown()

func _spawn_debris() -> void:
	var room := _room()
	if room == null:
		return
	var inner_half := RoomGrid.ROOM_WIDTH * 0.5 - RoomGrid.WALL_THICKNESS - 32.0
	var local_x := _rng.randf_range(-inner_half, inner_half)
	var player := _player()
	if player != null and _rng.randf() < ROAR_PLAYER_BIAS:
		var player_local := room.to_local(player.global_position)
		local_x = clampf(player_local.x, -inner_half, inner_half)
	var debris = DebrisScript.new()
	debris.setup(local_x, scaled_damage(ROAR_DEBRIS_DAMAGE),
		_rng.randf_range(0.4, 0.6))
	room.add_child(debris)
	debris_spawned += 1

# ============================================
# АТАКА 2: ЛАЗЕРЫ
# ============================================

func _start_lasers() -> void:
	_state = State.LASERS
	_shots_left = LASER_SHOTS
	_shot_timer = LASER_WINDUP_TIME
	velocity = Vector2.ZERO

func _process_lasers(delta: float) -> void:
	velocity = Vector2.ZERO
	var step := action_delta(delta)
	_shot_timer -= step
	var charge := 1.0 - clampf(_shot_timer / LASER_WINDUP_TIME, 0.0, 1.0)
	sprite.scale = _base_scale * (1.0 + 0.08 * sin(charge * PI))
	sprite.modulate = status_tint().lerp(Color(1.0, 0.3, 0.55), 0.35 + 0.25 * charge)

	if _shot_timer > 0.0:
		return
	if _shots_left > 0:
		_fire_laser_at_player()
		_shots_left -= 1
		_shot_timer = LASER_SHOT_INTERVAL
		_shake_ground(1.2, 0.06)
	else:
		_random_cooldown()

func _fire_laser_at_player() -> void:
	var player := _player()
	var dir := Vector2.DOWN
	if player != null:
		dir = (player.global_position - global_position).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.DOWN
	_fire_laser(dir, LASER_DAMAGE, LASER_COLOR)

func _fire_laser(direction: Vector2, base_damage: int, color: Color) -> void:
	SoundManager.sfx(self, "skill_ice")
	var room := _room()
	if room == null:
		return
	var dir := direction.normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.RIGHT
	var laser = LaserScript.new()
	laser.setup(dir, scaled_damage(base_damage), color, LASER_RANGE_CELLS)
	room.add_child(laser)
	laser.global_position = global_position + dir * (FOOTPRINT_SIZE * 0.32)
	lasers_fired += 1

# ============================================
# АТАКА 3: ЯРОСТНЫЕ ПРЫЖКИ
# ============================================

func _start_jump_sequence() -> void:
	_state = State.JUMP_PREP
	_state_timer = JUMP_PREP_TIME
	_jumps_left = _rng.randi_range(JUMP_COUNT_MIN, JUMP_COUNT_MAX)
	_jump_time = 0.0
	_jump_landed = false
	velocity = Vector2.ZERO
	_shake_ground(2.0, 0.15)

func _process_jump_prep(delta: float) -> void:
	velocity = Vector2.ZERO
	_state_timer -= action_delta(delta)
	var t := 1.0 - clampf(_state_timer / JUMP_PREP_TIME, 0.0, 1.0)
	sprite.scale = _base_scale * Vector2(1.0 + 0.16 * t, 1.0 - 0.22 * t)
	sprite.position = _base_sprite_pos + Vector2(0, 6.0 * t)
	sprite.modulate = status_tint().lerp(Color(1.0, 0.55, 0.2), t)
	if _state_timer <= 0.0:
		_start_jump_air()

func _start_jump_air() -> void:
	SoundManager.sfx(self, "dash")
	_state = State.JUMP_AIR
	_jump_start = global_position
	_jump_end = _pick_jump_target()
	_jump_time = 0.0
	_jump_landed = false
	# В воздухе не цепляем стены и препятствия: позиция задаётся вручную.
	collision_mask = 0
	velocity = Vector2.ZERO

func _process_jump_air(delta: float) -> void:
	var step := action_delta(delta)
	_jump_time += step
	var t := clampf(_jump_time / maxf(JUMP_AIR_TIME, 0.01), 0.0, 1.0)
	global_position = _jump_start.lerp(_jump_end, t)
	var arc := sin(t * PI) * JUMP_HEIGHT
	sprite.position = _base_sprite_pos + Vector2(0, -arc)
	sprite.scale = _base_scale * Vector2(1.0 - 0.06 * sin(t * PI), 1.0 + 0.10 * sin(t * PI))
	sprite.modulate = status_tint().lerp(Color(1.0, 0.6, 0.25), 0.25)
	velocity = Vector2.ZERO
	if t >= 1.0:
		_land_jump()

func _land_jump() -> void:
	SoundManager.sfx(self, "explosion")
	if _jump_landed:
		return
	_jump_landed = true
	global_position = _jump_end
	collision_mask = _base_collision_mask
	sprite.position = _base_sprite_pos
	sprite.scale = _base_scale
	jumps_done += 1
	_shake_ground(6.0, 0.18)
	_spawn_shockwave(120.0, 0.35, Color(1.0, 0.45, 0.2, 0.9))
	_fire_jump_lasers()

	var tween := create_tween()
	tween.tween_property(sprite, "scale", _base_scale * Vector2(1.3, 0.7), 0.05)
	tween.tween_property(sprite, "scale", _base_scale, 0.16)

	_jumps_left -= 1
	if _jumps_left > 0:
		_state = State.JUMP_PAUSE
		_state_timer = JUMP_PAUSE_TIME
	else:
		_random_cooldown()

func _process_jump_pause(delta: float) -> void:
	velocity = Vector2.ZERO
	_state_timer -= action_delta(delta)
	if _state_timer <= 0.0:
		_start_jump_air()

func _fire_jump_lasers() -> void:
	var directions: Array[Vector2] = [
		Vector2(1.0, 1.0).normalized(),
		Vector2(-1.0, 1.0).normalized(),
		Vector2(-1.0, -1.0).normalized(),
		Vector2(1.0, -1.0).normalized(),
	]
	for dir in directions:
		_fire_laser(dir, JUMP_LASER_DAMAGE, JUMP_LASER_COLOR)

## Выбирает случайную точку комнаты, не занятую камнем и не совпадающую
## с текущей позицией босса или клеткой игрока.
func _pick_jump_target() -> Vector2:
	var room := _room()
	if room == null:
		return global_position

	var excluded: Array = []
	if room.has_method("get_spawnable_grid_positions"):
		for obstacle in room.room_data.get("obstacles", []):
			if obstacle.has("grid_x") and obstacle.has("grid_y"):
				excluded.append(Vector2i(int(obstacle["grid_x"]), int(obstacle["grid_y"])))
		var cells: Array = room.get_spawnable_grid_positions(excluded)
		if cells.is_empty():
			return global_position
		var player := _player()
		var candidates: Array = []
		for cell in cells:
			var world: Vector2 = room.to_global(RoomGrid.cell_to_world(cell))
			if world.distance_to(global_position) < CELL * 2.0:
				continue
			if player != null and world.distance_to(player.global_position) < CELL * 1.5:
				continue
			candidates.append(world)
		if candidates.is_empty():
			for cell in cells:
				candidates.append(room.to_global(RoomGrid.cell_to_world(cell)))
		var target: Vector2 = candidates[_rng.randi_range(0, candidates.size() - 1)]
		return _clamp_to_room(target)

	# Запасной вариант для тестового окружения без комнаты.
	var fallback := RoomGrid.get_spawnable_cells({}, excluded)
	if fallback.is_empty():
		return global_position
	return room.to_global(RoomGrid.cell_to_world(fallback[_rng.randi_range(0, fallback.size() - 1)]))

# ============================================
# ПЕРЕОПРЕДЕЛЕНИЯ
# ============================================

func _respawn() -> void:
	super._respawn()
	_state = State.COOLDOWN
	_cooldown_left = _rng.randf_range(COOLDOWN_MIN, COOLDOWN_MAX)
	_state_timer = 0.0
	_debris_timer = 0.0
	_shots_left = 0
	_shot_timer = 0.0
	_jumps_left = 0
	_jump_time = 0.0
	_jump_landed = false
	collision_mask = _base_collision_mask
	_reset_visual()

func _die() -> void:
	collision_mask = _base_collision_mask
	_reset_visual()
	super._die()

func apply_knockback(force: Vector2) -> void:
	# В прыжке босс не должен сбиваться с дуги.
	if _state == State.JUMP_AIR:
		return
	knockback_velocity += force
