extends "res://scripts/enemy.gd"

## Второй босс: «Раствор» — фиолетово-бардовый блоб 2x2 клетки.
##
## Четыре атаки, выбираемые по кругу из перемешанной колоды:
##   1. Растворение: босс исчезает и появляется далеко от игрока за 2 секунды.
##   2. Самонаводящиеся сферы: три сферы по очереди преследуют игрока.
##   3. Юла: 2 секунды раскручивается, затем 6 секунд летит по прямой,
##      отскакивая от стен, со скоростью 5 клеток в секунду.
##   4. Призыв: вызывает 1–2 случайных врагов.
##
## Контактный урон — 25 (как у остальных боссов).

enum State {
	COOLDOWN,
	VANISH_OUT,
	VANISH_HIDDEN,
	VANISH_IN,
	ORBS,
	SPIN_WINDUP,
	SPIN_FLIGHT,
	SUMMON,
}

const CELL: float = 64.0
const FOOTPRINT_CELLS: int = 2
const FOOTPRINT_SIZE: float = CELL * FOOTPRINT_CELLS

# Атака 1: растворение. Сумма фаз ровно 2 секунды.
const VANISH_DURATION: float = 2.0
const VANISH_OUT_TIME: float = 0.8
const VANISH_HIDDEN_TIME: float = 0.4
const VANISH_IN_TIME: float = 0.8

# Атака 2: самонаводящиеся сферы.
const ORB_COUNT: int = 3
const ORB_INTERVAL: float = 0.35
const ORB_DAMAGE: int = 20
const ORB_SPEED: float = 260.0
const ORB_RADIUS: float = 10.0

# Атака 3: юла.
const SPIN_WINDUP_TIME: float = 2.0
const SPIN_FLIGHT_DURATION: float = 6.0
const SPIN_SPEED_CELLS: float = 5.0
const SPIN_SPEED: float = SPIN_SPEED_CELLS * CELL
const SPIN_WINDUP_ROTATION: float = TAU * 3.0
const SPIN_FLIGHT_ROTATION: float = TAU * 5.0

# Атака 4: призыв.
const SUMMON_MIN: int = 1
const SUMMON_MAX: int = 2
const SUMMON_WINDUP_TIME: float = 0.7
const SUMMON_TYPES: Array[String] = [
	"normal", "normal", "fast", "fast", "elite", "shooting", "jumping", "chaotic",
	"bomber", "charger", "spinner",
]

const COOLDOWN_MIN: float = 1.2
const COOLDOWN_MAX: float = 2.4

const OrbScript = preload("res://scripts/boss_orb.gd")

var _state: int = State.COOLDOWN
var _state_timer: float = 0.0
var _cooldown_left: float = 0.0

var _base_scale: Vector2 = Vector2.ONE
var _base_sprite_pos: Vector2 = Vector2.ZERO
var _base_sprite_rotation: float = 0.0
var _base_collision_mask: int = 0

var _invulnerable: bool = false
var _saved_contact_monitoring: bool = true

# Растворение.
var _vanish_target: Vector2 = Vector2.ZERO

# Сферы.
var _orbs_left: int = 0
var _orb_timer: float = 0.0

# Юла.
var _spin_dir: Vector2 = Vector2.ZERO
var _spin_time_left: float = 0.0

# Призыв.
var _summon_count: int = 0

# Колода атак: каждая атака выпадает до повтора.
var _attack_bag: Array[int] = []

# Собственный ГПСЧ для выбора точки растворения: не трогает глобальный
# генератор, чтобы юнит-тесты босса не влияли на генерацию этажей.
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
	_cooldown_left = randf_range(COOLDOWN_MIN, COOLDOWN_MAX)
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
		State.VANISH_OUT:
			_process_vanish_out(delta)
		State.VANISH_HIDDEN:
			_process_vanish_hidden(delta)
		State.VANISH_IN:
			_process_vanish_in(delta)
		State.ORBS:
			_process_orbs(delta)
		State.SPIN_WINDUP:
			_process_spin_windup(delta)
		State.SPIN_FLIGHT:
			_process_spin_flight(delta)
		State.SUMMON:
			_process_summon(delta)

	# Юла сама вызывает move_and_slide(), чтобы ловить столкновения.
	if _state == State.SPIN_FLIGHT:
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
	_cooldown_left = randf_range(COOLDOWN_MIN, COOLDOWN_MAX)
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

func _begin_invulnerability() -> void:
	if _invulnerable:
		return
	_invulnerable = true
	if hurtbox != null:
		hurtbox.set_deferred("monitoring", false)
		hurtbox.set_deferred("monitorable", false)
	if contact_hitbox != null:
		_saved_contact_monitoring = contact_hitbox.monitoring
		contact_hitbox.set_deferred("monitoring", false)
		contact_hitbox.set_deferred("monitorable", false)

func _end_invulnerability() -> void:
	if not _invulnerable:
		return
	_invulnerable = false
	if hurtbox != null and not is_respawning:
		hurtbox.set_deferred("monitoring", true)
		hurtbox.set_deferred("monitorable", true)
	if contact_hitbox != null and not is_respawning:
		contact_hitbox.set_deferred("monitoring", _saved_contact_monitoring)
		contact_hitbox.set_deferred("monitorable", _saved_contact_monitoring)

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
		_attack_bag = [0, 1, 2, 3]
		_attack_bag.shuffle()
	var attack: int = _attack_bag.pop_back()
	match attack:
		0:
			_start_vanish()
		1:
			_start_orbs()
		2:
			_start_spin_windup()
		_:
			_start_summon()

# ============================================
# АТАКА 1: РАСТВОРЕНИЕ
# ============================================

func _start_vanish() -> void:
	SoundManager.sfx(self, "fire_shield")
	_state = State.VANISH_OUT
	_state_timer = VANISH_OUT_TIME
	_vanish_target = _pick_vanish_target()
	velocity = Vector2.ZERO
	_begin_invulnerability()

func _process_vanish_out(delta: float) -> void:
	velocity = Vector2.ZERO
	_state_timer -= action_delta(delta)
	var t := 1.0 - clampf(_state_timer / VANISH_OUT_TIME, 0.0, 1.0)
	var tint := status_tint()
	sprite.modulate = Color(tint.r, tint.g, tint.b, 1.0 - t)
	sprite.scale = _base_scale * (1.0 - 0.7 * t)
	sprite.rotation = _base_sprite_rotation + TAU * 0.5 * t
	if _state_timer <= 0.0:
		_hide_boss()

func _hide_boss() -> void:
	global_position = _vanish_target
	collision_mask = 0
	if body_shape != null:
		body_shape.set_deferred("disabled", true)
	sprite.visible = false
	_state = State.VANISH_HIDDEN
	_state_timer = VANISH_HIDDEN_TIME

func _process_vanish_hidden(delta: float) -> void:
	velocity = Vector2.ZERO
	_state_timer -= action_delta(delta)
	if _state_timer <= 0.0:
		_start_reappear()

func _start_reappear() -> void:
	SoundManager.sfx(self, "glitch")
	collision_mask = _base_collision_mask
	if body_shape != null:
		body_shape.set_deferred("disabled", false)
	sprite.visible = true
	sprite.scale = _base_scale * 0.3
	sprite.rotation = _base_sprite_rotation - TAU * 0.5
	sprite.modulate = Color(status_tint().r, status_tint().g, status_tint().b, 0.0)
	_state = State.VANISH_IN
	_state_timer = VANISH_IN_TIME

func _process_vanish_in(delta: float) -> void:
	velocity = Vector2.ZERO
	_state_timer -= action_delta(delta)
	var t := 1.0 - clampf(_state_timer / VANISH_IN_TIME, 0.0, 1.0)
	var tint := status_tint()
	var overshoot := 1.0 + 0.12 * sin(t * PI)
	sprite.modulate = Color(tint.r, tint.g, tint.b, t)
	sprite.scale = _base_scale * (0.3 + 0.7 * t) * overshoot
	sprite.rotation = _base_sprite_rotation - TAU * 0.5 * (1.0 - t)
	if _state_timer <= 0.0:
		_end_invulnerability()
		_random_cooldown()

## Выбирает точку в дальней четверти комнаты от игрока.
func _pick_vanish_target() -> Vector2:
	var room := _room()
	if room == null:
		return global_position
	var player := _player()
	var player_pos := player.global_position if player != null else global_position

	var cells: Array = []
	if room.has_method("get_spawnable_grid_positions"):
		cells = room.get_spawnable_grid_positions()
	else:
		cells = RoomGrid.get_spawnable_cells({}, [])
	if cells.is_empty():
		return global_position

	var candidates: Array = []
	for cell in cells:
		candidates.append(room.to_global(RoomGrid.cell_to_world(cell)))
	candidates.sort_custom(func(a, b): return a.distance_squared_to(player_pos) > b.distance_squared_to(player_pos))
	var pick_count: int = maxi(1, int(ceil(float(candidates.size()) * 0.25)))
	var chosen: Vector2 = candidates[_rng.randi_range(0, pick_count - 1)]
	return _clamp_to_room(chosen)

# ============================================
# АТАКА 2: САМОНАВОДЯЩИЕСЯ СФЕРЫ
# ============================================

func _start_orbs() -> void:
	_state = State.ORBS
	_orbs_left = ORB_COUNT
	_orb_timer = 0.25
	velocity = Vector2.ZERO

func _process_orbs(delta: float) -> void:
	velocity = Vector2.ZERO
	var step := action_delta(delta)
	_orb_timer -= step
	var pulse := 1.0 + 0.05 * sin(float(Time.get_ticks_msec()) * 0.02)
	sprite.scale = _base_scale * pulse
	sprite.modulate = status_tint().lerp(Color(0.95, 0.45, 0.85), 0.35)
	if _orb_timer > 0.0:
		return
	if _orbs_left > 0:
		_fire_orb()
		_orbs_left -= 1
		_orb_timer = ORB_INTERVAL
	else:
		_random_cooldown()

func _fire_orb() -> void:
	SoundManager.sfx(self, "enemy_shoot")
	var room := _room()
	if room == null:
		return
	var player := _player()
	var dir := Vector2.DOWN
	if player != null:
		dir = (player.global_position - global_position).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.DOWN
	# Небольшой веер: сферы вылетают по одной, но не строго в одну линию.
	var index := ORB_COUNT - _orbs_left
	dir = dir.rotated(float(index - 1) * 0.32)

	var orb := OrbScript.new()
	orb.setup(dir, ORB_SPEED, scaled_damage(ORB_DAMAGE), Color(0.86, 0.35, 0.95, 1.0), ORB_RADIUS)
	room.add_child(orb)
	orb.global_position = global_position + dir * (FOOTPRINT_SIZE * 0.45)

# ============================================
# АТАКА 3: ЮЛА
# ============================================

func _start_spin_windup() -> void:
	_state = State.SPIN_WINDUP
	_state_timer = SPIN_WINDUP_TIME
	velocity = Vector2.ZERO

func _process_spin_windup(delta: float) -> void:
	velocity = Vector2.ZERO
	var step := action_delta(delta)
	_state_timer -= step
	var t := 1.0 - clampf(_state_timer / SPIN_WINDUP_TIME, 0.0, 1.0)
	sprite.rotation += SPIN_WINDUP_ROTATION * step
	sprite.scale = _base_scale * (1.0 + 0.15 * sin(t * PI))
	sprite.modulate = status_tint().lerp(Color(1.0, 0.55, 0.2), 0.35)
	if _state_timer <= 0.0:
		_start_spin_flight()

func _start_spin_flight() -> void:
	SoundManager.sfx(self, "skill_wind")
	_state = State.SPIN_FLIGHT
	_spin_time_left = SPIN_FLIGHT_DURATION
	var player := _player()
	_spin_dir = (player.global_position - global_position).normalized() if player != null else Vector2.DOWN
	if _spin_dir == Vector2.ZERO:
		_spin_dir = Vector2.DOWN
	# В полёте босс отскакивает только от стен и препятствий.
	collision_mask = OBSTACLE_LAYER | WALL_LAYER
	velocity = _spin_dir * SPIN_SPEED

func _process_spin_flight(delta: float) -> void:
	var step := action_delta(delta)
	_spin_time_left -= step
	sprite.rotation += SPIN_FLIGHT_ROTATION * step
	sprite.modulate = status_tint().lerp(Color(1.0, 0.45, 0.25), 0.45)
	velocity = _spin_dir * SPIN_SPEED * action_speed()
	move_and_slide()

	for i in range(get_slide_collision_count()):
		var collision := get_slide_collision(i)
		var collider := collision.get_collider()
		if collider is Node and (collider as Node).is_in_group("player"):
			continue
		var normal := collision.get_normal()
		if normal.length() > 0.001:
			_spin_dir = _spin_dir.bounce(normal.normalized()).normalized()
			global_position += normal.normalized() * 3.0
			velocity = _spin_dir * SPIN_SPEED * action_speed()
			break

	if _spin_time_left <= 0.0:
		_end_spin()

func _end_spin() -> void:
	collision_mask = _base_collision_mask
	velocity = Vector2.ZERO
	_reset_visual()
	var tween := create_tween()
	tween.tween_property(sprite, "scale", _base_scale * Vector2(1.15, 0.85), 0.06)
	tween.tween_property(sprite, "scale", _base_scale, 0.16)
	_random_cooldown()

# ============================================
# АТАКА 4: ПРИЗЫВ
# ============================================

func _start_summon() -> void:
	SoundManager.sfx(self, "skill_ice")
	_state = State.SUMMON
	_state_timer = SUMMON_WINDUP_TIME
	_summon_count = randi_range(SUMMON_MIN, SUMMON_MAX)
	velocity = Vector2.ZERO

func _process_summon(delta: float) -> void:
	velocity = Vector2.ZERO
	_state_timer -= action_delta(delta)
	var t := 1.0 - clampf(_state_timer / SUMMON_WINDUP_TIME, 0.0, 1.0)
	sprite.scale = _base_scale * (1.0 + 0.14 * sin(t * PI))
	sprite.modulate = status_tint().lerp(Color(0.45, 1.0, 0.6), 0.45)
	if _state_timer <= 0.0:
		_summon_enemies()
		_random_cooldown()

func _summon_enemies() -> void:
	var room := _room()
	if room == null or not room.has_method("summon_enemy"):
		return
	var excluded: Array = []
	excluded.append(room.world_to_grid(room.to_local(global_position)))
	var player := _player()
	if player != null:
		excluded.append(room.world_to_grid(room.to_local(player.global_position)))
	for child in room.get_children():
		if child == self or not (child is Node2D) or not child.is_in_group("enemy"):
			continue
		excluded.append(room.world_to_grid(room.to_local((child as Node2D).global_position)))

	for i in range(_summon_count):
		var cell: Vector2i = room.get_random_grid_position_excluding(excluded)
		var enemy_type: String = SUMMON_TYPES[randi() % SUMMON_TYPES.size()]
		var summoned: Node2D = room.summon_enemy(enemy_type, cell)
		if summoned != null:
			excluded.append(cell)
			SkillVisuals.summon_vortex(room, summoned.global_position)

# ============================================
# ПЕРЕОПРЕДЕЛЕНИЯ
# ============================================

func _respawn() -> void:
	super._respawn()
	_state = State.COOLDOWN
	_cooldown_left = randf_range(COOLDOWN_MIN, COOLDOWN_MAX)
	_state_timer = 0.0
	_orbs_left = 0
	_orb_timer = 0.0
	_spin_time_left = 0.0
	_spin_dir = Vector2.ZERO
	collision_mask = _base_collision_mask
	if body_shape != null:
		body_shape.set_deferred("disabled", false)
	_end_invulnerability()
	_reset_visual()

func _die() -> void:
	# Если смерть застала в исчезновении или полёте — вернуть видимость,
	# коллизии и нормальный визуал перед стандартной смертью.
	if body_shape != null:
		body_shape.set_deferred("disabled", false)
	collision_mask = _base_collision_mask
	_end_invulnerability()
	_reset_visual()
	super._die()

func apply_knockback(force: Vector2) -> void:
	# Во время полёта юла не должна сбиваться с курса.
	if _state == State.SPIN_FLIGHT:
		return
	knockback_velocity += force

func take_effect_damage(amount: int) -> void:
	if _invulnerable:
		return
	super.take_effect_damage(amount)
