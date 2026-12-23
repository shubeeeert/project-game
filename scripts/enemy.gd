extends CharacterBody2D

## Отбрасывание от удара мечом: достаточно заметное, но меньше шага игрока
## вперёд, чтобы серия из трёх ударов не выбивала цель из хитбокса.
const KNOCKBACK_FORCE = 120.0
const RESPAWN_TIME = 3.0
## Краткое оглушение после каждого попадания. Чуть дольше паузы комбо
## (0.3 с), чтобы все три удара гарантированно доставали одну цель.
const HIT_STUN_TIME: float = 0.35

# ⭐ ФИЗИЧЕСКИЕ СЛОИ (см. project.godot)
## 8 — тела врагов (не слипаются друг с другом), 16 — препятствия,
## 128 — стены и невидимые границы комнаты. Слой игрока (4) НЕ входит в
## маску: враг не должен физически блокировать игрока и «застревать» в нём.
const ENEMY_LAYER: int = 8
const OBSTACLE_LAYER: int = 16
const WALL_LAYER: int = 128

const EnemyNavigation = preload("res://scripts/enemy_navigation.gd")
const RoomGrid = preload("res://scripts/room_grid.gd")
const RETRO_FX_SHADER: Shader = preload("res://shaders/retro_entity_fx.gdshader")

# ⭐ НОВЫЕ СВОЙСТВА
@export var move_speed: float = 100.0
@export var contact_damage: int = 10
@export var can_move: bool = true  # ⭐ Может ли враг двигаться
@export var gold_reward: int = 3  # ⭐ Монеты за убийство
## Боссы не оглушаются обычными атаками — получают только отбрасывание.
## Флаг включается в сценах Boss1/Boss2/Boss3.
@export var stun_immune: bool = false

@onready var health = %HealthComponent
@onready var hurtbox = %HurtboxComponent
@onready var contact_hitbox = %ContactHitbox
@onready var sprite = %Sprite2D
@onready var body_shape = %BodyShape

var _fx_material: ShaderMaterial = null
var _hit_flash_tween: Tween = null
var _sprite_anim: AnimationPlayer = null
var _death_vfx_color: Color = Color(0.95, 0.38, 0.48, 1.0)

var spawn_position: Vector2
var knockback_velocity: Vector2 = Vector2.ZERO
var is_respawning: bool = false
var persistent_death: bool = false

## Сетевая идентификация врага внутри комнаты и режим зеркала клиента.
var network_id: int = 0
var network_mirror: bool = false
var _net_target_pos: Vector2 = Vector2.ZERO
var _net_target_rot: float = 0.0
var _net_has_target: bool = false

# ⭐ ЗАДЕРЖКА ДЕЙСТВИЙ
var action_delay_timer: float = 0.0
var is_action_delayed: bool = false

# Масштабирование от сложности забега: +20% урона и +20% HP за единицу сложности.
# Базовые значения запоминаются один раз, чтобы множители не накапливались.
var difficulty_value: float = 0.0
var damage_multiplier: float = 1.0
var health_multiplier: float = 1.0
var _base_contact_damage: int = -1
var _base_max_health: int = -1

# Навигация по сетке комнаты: враг огибает камни, а не упирается в них.
var _nav = null
var _nav_path: Array[Vector2i] = []
var _nav_index: int = 0
var _nav_target_cell: Vector2i = Vector2i(-1, -1)
var _nav_repath_timer: float = 0.0

# Поджог (эффект предметов): урон в секунду, оставшееся время, накопитель.
var _burn_dps: float = 0.0
var _burn_time_left: float = 0.0
var _burn_accum: float = 0.0

# Стихийные статусы: обморожение (-30% ко всем действиям), заморозка и обездвиживание.
const BURN_DURATION: float = 5.0
const CHILL_DURATION: float = 3.0
const FREEZE_DURATION: float = 1.0
const ROOT_DURATION: float = 1.5
const CHILL_SPEED_MULTIPLIER: float = 0.70

var _chill_time_left: float = 0.0
var _freeze_time_left: float = 0.0
var _stun_time_left: float = 0.0
var _root_time_left: float = 0.0

var _phase_started := false

func second_phase() -> bool:
	return health != null and health.current_health > 0 and health.current_health * 2 <= health.max_health

func _on_boss_health(_hp: int) -> void:
	if _phase_started or not second_phase():
		return
	_phase_started = true
	SkillVisuals.ring(get_parent(), global_position, Color("ff427e"), 124.0)
	SkillVisuals.camera_shake(self, 4.0, 0.19)
	preload("res://scripts/audio_event.gd").sfx(self, "glitch")

func _ready() -> void:
	add_to_group("enemy")
	# 8 — другие враги, 16 — твёрдые препятствия (камни), 128 — стены комнаты.
	collision_mask = ENEMY_LAYER | OBSTACLE_LAYER | WALL_LAYER
	
	spawn_position = global_position
	_base_contact_damage = contact_damage
	if health != null:
		_base_max_health = health.max_health
	configure_difficulty(GameManager.get_difficulty())
	hurtbox.damage_taken.connect(_on_damage_taken)
	if stun_immune:
		health.health_changed.connect(_on_boss_health)
	contact_hitbox.damage = contact_damage

	# Тень на полу и неоновая подсветка силуэта: враг читается на тёмном фоне.
	EntityVisuals.add_shadow(self, sprite, Color(0.0, 0.0, 0.0, 0.55))
	var tint := Color(0.20, 0.90, 1.00, 0.30)
	match name:
		"EliteEnemy", "Boss", "Boss1", "Boss2", "Boss3":
			tint = Color(1.00, 0.35, 0.75, 0.34)
		"FastEnemy":
			tint = Color(1.00, 0.85, 0.25, 0.30)
		"ShootingEnemy":
			tint = Color(0.75, 0.35, 1.00, 0.30)
		"JumpingEnemy":
			tint = Color(0.30, 1.00, 0.45, 0.28)
		"ChaoticEnemy":
			tint = Color(1.00, 0.45, 0.25, 0.28)
		"BomberEnemy":
			tint = Color(1.00, 0.30, 0.20, 0.30)
		"HealerEnemy":
			tint = Color(0.35, 1.00, 0.60, 0.28)
		"ChargerEnemy":
			tint = Color(0.35, 0.55, 1.00, 0.30)
		"SummonerEnemy":
			tint = Color(0.80, 0.40, 1.00, 0.30)
		"SpinnerEnemy":
			tint = Color(1.00, 0.92, 0.30, 0.28)
		"CapacitorEnemy":
			tint = Color(0.28, 0.96, 1.00, 0.34)
		"ResistorEnemy":
			tint = Color(1.00, 0.80, 0.28, 0.32)
		"DiodeEnemy":
			tint = Color(0.30, 1.00, 0.56, 0.32)
		"TransistorEnemy":
			tint = Color(1.00, 0.72, 0.24, 0.30)
		"OverclockEnemy":
			tint = Color(1.00, 0.38, 0.16, 0.36)
		"CursorEnemy":
			tint = Color(0.55, 0.94, 1.00, 0.34)
		"PopupEnemy":
			tint = Color(1.00, 0.34, 0.42, 0.34)
		"FolderEnemy":
			tint = Color(1.00, 0.82, 0.26, 0.32)
		"AntivirusEnemy":
			tint = Color(0.26, 1.00, 0.78, 0.34)
		"TrojanEnemy":
			tint = Color(0.92, 0.30, 1.00, 0.36)
	EntityVisuals.add_glow(self, sprite, tint)
	_death_vfx_color = Color(tint.r, tint.g, tint.b, 1.0)
	_sprite_anim = get_node_or_null("SpriteAnim") as AnimationPlayer
	if sprite != null and RETRO_FX_SHADER != null:
		_fx_material = ShaderMaterial.new()
		_fx_material.shader = RETRO_FX_SHADER
		sprite.material = _fx_material

## Применяет сложность забега к урону и здоровью врага.
## Метод можно вызвать до _ready(): тогда множители сохранятся и будут
## применены сразу после инициализации компонентов.
func configure_difficulty(value: float) -> void:
	difficulty_value = maxf(0.0, float(value))
	damage_multiplier = 1.0 + 0.2 * difficulty_value
	# Здоровье растёт в 2 раза быстрее прежних +10%: +20% HP за единицу
	# сложности (урон тоже +20%).
	health_multiplier = 1.0 + 0.2 * difficulty_value
	if _base_contact_damage >= 0:
		contact_damage = scaled_damage(_base_contact_damage)
	if contact_hitbox != null:
		contact_hitbox.damage = 0 if is_stunned() else contact_damage
	if health != null:
		if _base_max_health < 0:
			_base_max_health = health.max_health
		var scaled_max := scaled_health(_base_max_health)
		if health.max_health != scaled_max:
			health.max_health = scaled_max
			health.reset_health()

func scaled_damage(base_damage: int) -> int:
	if base_damage <= 0:
		return 0
	return maxi(1, int(round(float(base_damage) * damage_multiplier)))

func scaled_health(base_health: int) -> int:
	if base_health <= 0:
		return 1
	return maxi(1, int(round(float(base_health) * health_multiplier)))

## Клиент не запускает ИИ врага: только плавно интерполирует присланное состояние.
func set_network_mirror(value: bool) -> void:
	network_mirror = value
	if not value:
		return
	set_physics_process(false)
	set_process(true)
	if hurtbox != null:
		hurtbox.monitoring = false
		hurtbox.monitorable = false
	if contact_hitbox != null:
		contact_hitbox.monitoring = false
		contact_hitbox.monitorable = false
	if body_shape != null:
		body_shape.set_deferred("disabled", true)

func _process(delta: float) -> void:
	if not network_mirror or not _net_has_target or is_respawning:
		return
	var dx := _net_target_pos.x - global_position.x
	if sprite != null and not stun_immune and absf(dx) > 2.5:
		sprite.flip_h = (dx < 0.0)
	if global_position.distance_to(_net_target_pos) > 180.0:
		global_position = _net_target_pos
	else:
		global_position = global_position.lerp(_net_target_pos, 1.0 - exp(-delta * 21.0))
	rotation = lerp_angle(rotation, _net_target_rot, 1.0 - exp(-delta * 21.0))

## Применяет состояние врага из снапшота хоста.
func network_cue() -> Variant:
	return null

func _read_cue(_cue: Variant) -> void:
	pass

func network_apply_state(entry: Dictionary) -> void:
	if not network_mirror:
		return
	_read_cue(entry.get("cue"))
	var target: Vector2 = entry.get("pos", global_position)
	_net_target_pos = target
	_net_target_rot = float(entry.get("rot", rotation))
	var initial := not _net_has_target
	if initial:
		_net_has_target = true
		global_position = target
		rotation = _net_target_rot
	var max_hp := int(entry.get("max_hp", health.max_health))
	if entry.has("pose") and sprite != null:
		sprite.transform = entry.pose
		sprite.modulate = entry.tint
	var hp := int(entry.get("hp", health.current_health))
	if hp < health.current_health and not initial:
		SkillVisuals.hit_spark(get_parent(), global_position)
		preload("res://scripts/audio_event.gd").sfx(self, "enemy_hit")
	health.set_network_state(hp,max_hp,hp <= 0)
	var respawning := bool(entry.get("respawning", false))
	if respawning != is_respawning:
		is_respawning = respawning
		if sprite != null:
			sprite.visible = not respawning

func _physics_process(delta: float) -> void:
	if is_respawning:
		return
	
	_process_statuses(delta)

	# ⭐ ОБНОВЛЯЕМ ТАЙМЕР ЗАДЕРЖКИ (замедляется вместе с действиями врага)
	if is_action_delayed:
		action_delay_timer -= action_delta(delta)
		if action_delay_timer <= 0:
			action_delay_timer = 0.0
			is_action_delayed = false
	
	# ⭐ ДВИЖЕНИЕ (только если нет задержки и can_move = true)
	if can_act() and can_move:
		var player = CombatTargets.nearest_player(get_tree(), global_position)
		if player is Node2D:
			velocity = _chase_velocity(player as Node2D, delta)
		else:
			velocity = Vector2.ZERO
	else:
		velocity = Vector2.ZERO
	
	# Отбрасывание
	if knockback_velocity.length() > 0:
		velocity += knockback_velocity
		knockback_velocity = knockback_velocity.lerp(Vector2.ZERO, 10 * delta)
	
	move_and_slide()
	if sprite != null and not stun_immune and absf(velocity.x) > 8.0:
		sprite.flip_h = (velocity.x < 0.0)

# ============================================
# НАВИГАЦИЯ: ОБХОД ПРЕПЯТСТВИЙ
# ============================================
## Возвращает скорость преследования. Если прямой путь свободен — идём напрямую,
## иначе строим маршрут по сетке комнаты и идём через его точки.
func _chase_velocity(player: Node2D, delta: float) -> Vector2:
	var room := get_parent() as Node2D
	if room == null:
		return _direction_to(player.global_position) * current_move_speed()

	if _nav == null:
		_nav = EnemyNavigation.for_room(room)
	var local_self: Vector2 = room.to_local(global_position)
	var local_player: Vector2 = room.to_local(player.global_position)

	# Прямая видимость: препятствий между врагом и игроком нет.
	if _nav == null or _nav.has_line_of_sight(local_self, local_player):
		_nav_path.clear()
		_nav_index = 0
		return _direction_to(player.global_position) * current_move_speed()

	var self_cell: Vector2i = _nav.world_to_cell(local_self)
	var target_cell: Vector2i = _nav.world_to_cell(local_player)
	_nav_repath_timer -= delta
	var target_changed: bool = target_cell != _nav_target_cell
	var path_exhausted: bool = _nav_index >= _nav_path.size()
	if _nav_repath_timer <= 0.0 or target_changed or path_exhausted:
		_nav_path = _nav.find_path(self_cell, target_cell)
		_nav_index = 1 if _nav_path.size() > 1 else 0
		_nav_target_cell = target_cell
		_nav_repath_timer = EnemyNavigation.REPATH_INTERVAL

	if _nav_index >= _nav_path.size():
		# Маршрута нет — пробуем идти напрямую (физика всё равно удержит у стены).
		return _direction_to(player.global_position) * current_move_speed()

	var waypoint_local: Vector2 = _nav.cell_to_world(_nav_path[_nav_index])
	if local_self.distance_to(waypoint_local) < 10.0 and _nav_index + 1 < _nav_path.size():
		_nav_index += 1
		waypoint_local = _nav.cell_to_world(_nav_path[_nav_index])
	var waypoint_global: Vector2 = room.to_global(waypoint_local)
	var to_waypoint: Vector2 = waypoint_global - global_position
	if to_waypoint.length() < 0.001:
		return Vector2.ZERO
	return to_waypoint.normalized() * current_move_speed()


func _direction_to(target_global: Vector2) -> Vector2:
	var offset: Vector2 = target_global - global_position
	if offset.length() < 0.001:
		return Vector2.ZERO
	return offset.normalized()


# ⭐ НОВЫЙ МЕТОД: установить задержку действий
func set_action_delay(delay: float) -> void:
	action_delay_timer = delay
	is_action_delayed = true

# ⭐ ПРОВЕРКА: может ли враг действовать. Оглушение от обычной атаки
# останавливает только движение; стрелять и использовать способности можно.
func can_act() -> bool:
	return not is_action_delayed and not is_frozen()

## Множитель скорости действий: обморожение замедляет на 30%.
func action_speed() -> float:
	if is_frozen():
		return 0.0
	if _chill_time_left > 0.0:
		return CHILL_SPEED_MULTIPLIER
	return 1.0

func action_delta(delta: float) -> float:
	return delta * action_speed()

func current_move_speed() -> float:
	if is_stunned() or is_rooted():
		return 0.0
	return move_speed * action_speed()

func _on_damage_taken(damage: int, hitbox: HitboxComponent, was_fatal: bool) -> void:
	_trigger_hit_vfx(damage)
	if was_fatal:
		_die()
	else:
		# Сначала выключаем контактный урон, затем отбрасываем: игрок,
		# нанёсший успешный удар, не должен пострадать от этой же цели.
		apply_stun(HIT_STUN_TIME)
		_apply_knockback(hitbox)

func _trigger_hit_vfx(damage: int) -> void:
	if _fx_material != null and is_inside_tree():
		if _hit_flash_tween != null and _hit_flash_tween.is_valid():
			_hit_flash_tween.kill()
		_fx_material.set_shader_parameter("flash_amount", 1.0)
		_hit_flash_tween = create_tween()
		_hit_flash_tween.tween_method(
			func(v: float):
				if _fx_material != null:
					_fx_material.set_shader_parameter("flash_amount", v),
			1.0, 0.0, 0.14
		)
	var parent := get_parent()
	if parent is Node2D and get_tree() != null:
		SkillVisuals.hit_spark(parent as Node2D, global_position, Color(1.0, 0.94, 0.62, 1.0), 46.0)
		preload("res://scripts/audio_event.gd").sfx(self, "enemy_hit")
		if damage > 0:
			SkillVisuals.damage_popup(parent as Node2D, global_position, damage)

## Инструменты разработчика: гарантированно убрать врага из комнаты и
## засчитать его смерть, даже если он не был помечен как persistent.
func debug_kill() -> void:
	if is_respawning:
		return
	persistent_death = true
	_die()

func _die() -> void:
	if is_respawning:
		return
	is_respawning = true
	_stun_time_left = 0.0
	var parent_node := get_parent()
	if parent_node is Node2D and get_tree() != null:
		var poof_scale := 128.0 if stun_immune else 76.0
		SkillVisuals.death_poof(parent_node as Node2D, global_position, _death_vfx_color, poof_scale)
		preload("res://scripts/audio_event.gd").sfx(self, "boss_death" if stun_immune else "enemy_death")
	if persistent_death:
		_give_xp_to_player()
		_give_gold_to_player()
		_grant_random_reward()
		RoomManager.on_enemy_died()
		queue_free()
		return
	set_physics_process(false)
	sprite.visible = false
	body_shape.set_deferred("disabled", true)
	hurtbox.set_deferred("monitoring", false)
	hurtbox.set_deferred("monitorable", false)
	contact_hitbox.set_deferred("monitoring", false)
	contact_hitbox.set_deferred("monitorable", false)
	
	await get_tree().create_timer(RESPAWN_TIME).timeout
	_respawn()

func _respawn() -> void:
	global_position = spawn_position
	health.reset_health()
	remove_burn()
	remove_chill()
	_freeze_time_left = 0.0
	_stun_time_left = 0.0
	_root_time_left = 0.0
	contact_hitbox.damage = contact_damage
	sprite.modulate = Color.WHITE
	if _fx_material != null:
		_fx_material.set_shader_parameter("flash_amount", 0.0)
		_fx_material.set_shader_parameter("burn_amount", 0.0)
		_fx_material.set_shader_parameter("chill_amount", 0.0)
		_fx_material.set_shader_parameter("freeze_amount", 0.0)
	if _sprite_anim != null:
		_sprite_anim.speed_scale = 1.0
	# Позиция изменилась — старый маршрут больше не актуален.
	_nav_path.clear()
	_nav_index = 0
	_nav_repath_timer = 0.0
	
	set_physics_process(true)
	sprite.visible = true
	body_shape.set_deferred("disabled", false)
	hurtbox.set_deferred("monitoring", true)
	hurtbox.set_deferred("monitorable", true)
	contact_hitbox.set_deferred("monitoring", true)
	contact_hitbox.set_deferred("monitorable", true)
	
	knockback_velocity = Vector2.ZERO
	is_respawning = false

func _apply_knockback(hitbox: HitboxComponent) -> void:
	# Отталкиваем от центра игрока, а не от центра хитбокса меча. Когда враг
	# подошёл вплотную, он оказывается позади хитбокса: старый расчёт толкал
	# его прямо в игрока, и враг «прилипал», продолжая бить контактным уроном.
	var owner_node := hitbox.get_owner()
	var origin: Vector2 = hitbox.global_position
	if owner_node is Node2D:
		origin = (owner_node as Node2D).global_position
	var direction := global_position - origin
	if direction.length_squared() < 0.01:
		# Полное совпадение центров: используем направление самого удара.
		direction = hitbox.global_position - origin
	if direction.length_squared() < 0.01:
		direction = Vector2.RIGHT
	direction = direction.normalized()

	# Игрока не отталкиваем: удар сам делает небольшой шаг вперёд, и
	# ответная отдача ломала бы дистанцию комбо. Безопасность даёт
	# оглушение и краткие i-frames атаки.
	knockback_velocity = direction * KNOCKBACK_FORCE

func apply_knockback(force: Vector2) -> void:
	knockback_velocity = force

# ============================================
# ПОДЖОГ И УРОН ОТ ЭФФЕКТОВ
# ============================================
## Поджог от предметов: dps урона в секунду на duration секунд.
## Повторный поджог обновляет силу и продлевает время, но не суммируется.
func apply_burn(dps: float, duration: float) -> void:
	if is_respawning or health.is_dead():
		return
	_burn_dps = maxf(_burn_dps, dps)
	_burn_time_left = maxf(_burn_time_left, duration)
	_refresh_status_tint()

func remove_burn() -> void:
	_burn_time_left = 0.0
	_burn_dps = 0.0
	_burn_accum = 0.0
	_refresh_status_tint()

func is_burning() -> bool:
	return _burn_time_left > 0.0

func burn_dps() -> float:
	return _burn_dps

## Ветер по горящему врагу обновляет горение, не меняя его силу.
func refresh_burn(duration: float = BURN_DURATION) -> void:
	if _burn_time_left <= 0.0 or is_respawning or health.is_dead():
		return
	_burn_time_left = maxf(_burn_time_left, duration)
	_refresh_status_tint()

## Обморожение: все действия и перемещение врага замедляются на 30%.
func apply_chill(duration: float = CHILL_DURATION) -> void:
	if is_respawning or health.is_dead():
		return
	_chill_time_left = maxf(_chill_time_left, duration)
	_refresh_status_tint()

func remove_chill() -> void:
	_chill_time_left = 0.0
	_refresh_status_tint()

func is_chilled() -> bool:
	return _chill_time_left > 0.0

func freeze(duration: float = FREEZE_DURATION) -> void:
	if is_respawning or health.is_dead():
		return
	_freeze_time_left = maxf(_freeze_time_left, duration)
	_refresh_status_tint()

func is_frozen() -> bool:
	return _freeze_time_left > 0.0

## Обездвиживание: враг не может двигаться, но сохраняет способность атаковать.
func apply_root(duration: float = ROOT_DURATION) -> void:
	if duration <= 0.0 or is_respawning or health == null or health.is_dead():
		return
	_root_time_left = maxf(_root_time_left, duration)

func is_rooted() -> bool:
	return _root_time_left > 0.0

## Краткое оглушение от попадания мечом: враг не двигается и не наносит
## контактный урон, пока действует оглушение.
func is_stunned() -> bool:
	return _stun_time_left > 0.0

func apply_stun(duration: float = HIT_STUN_TIME) -> void:
	if stun_immune or duration <= 0.0 or is_respawning or health == null or health.is_dead():
		return
	_stun_time_left = maxf(_stun_time_left, duration)
	if contact_hitbox != null:
		# Ноль урона страхует от гонки сигналов, а monitorable убирает
		# контактную зону из восприятия hurtbox игрока.
		contact_hitbox.damage = 0
		contact_hitbox.set_deferred("monitorable", false)
	if sprite != null:
		sprite.modulate = status_tint()

## Тик оглушения. По окончании возвращаем контактный урон, если враг жив.
func _process_stun(delta: float) -> void:
	if _stun_time_left <= 0.0:
		return
	_stun_time_left = maxf(0.0, _stun_time_left - delta)
	if _stun_time_left > 0.0:
		return
	if is_respawning or health == null or health.is_dead():
		return
	if contact_hitbox != null:
		contact_hitbox.damage = contact_damage

func status_tint() -> Color:
	if is_frozen():
		return Color(0.55, 0.78, 1.0)
	if is_stunned():
		return Color(1.25, 1.25, 1.15)
	if is_burning() and is_chilled():
		return Color(0.85, 0.75, 1.0)
	if is_chilled():
		return Color(0.55, 0.88, 1.0)
	if is_burning():
		return Color(1.0, 0.6, 0.25)
	return Color.WHITE

func _refresh_status_tint() -> void:
	if sprite != null:
		sprite.modulate = status_tint()
	if _fx_material != null:
		_fx_material.set_shader_parameter("burn_amount", 1.0 if is_burning() else 0.0)
		_fx_material.set_shader_parameter("chill_amount", 1.0 if is_chilled() else 0.0)
		_fx_material.set_shader_parameter("freeze_amount", 1.0 if is_frozen() else 0.0)
	if _sprite_anim != null:
		_sprite_anim.speed_scale = 0.0 if is_frozen() else (CHILL_SPEED_MULTIPLIER if is_chilled() else 1.0)
	# Заморозка и оглушение полностью выключают контактный урон.
	if contact_hitbox != null:
		contact_hitbox.monitorable = not is_frozen() and not is_stunned()

func _process_statuses(delta: float) -> void:
	_process_burn(delta)
	_process_stun(delta)
	if _chill_time_left > 0.0:
		_chill_time_left = maxf(0.0, _chill_time_left - delta)
	if _freeze_time_left > 0.0:
		_freeze_time_left = maxf(0.0, _freeze_time_left - delta)
	if _root_time_left > 0.0:
		_root_time_left = maxf(0.0, _root_time_left - delta)
	_refresh_status_tint()

func _process_burn(delta: float) -> void:
	if _burn_time_left <= 0.0:
		return
	_burn_time_left -= delta
	_burn_accum += _burn_dps * delta
	var whole := int(_burn_accum)
	if whole > 0:
		_burn_accum -= float(whole)
		take_effect_damage(whole)
	if _burn_time_left <= 0.0:
		_burn_time_left = 0.0
		_burn_dps = 0.0
		_burn_accum = 0.0
		_refresh_status_tint()

## Урон от эффектов (молния, поджог): игнорирует неуязвимость и не даёт её,
## чтобы периодический урон не блокировал обычные атаки игрока.
func take_effect_damage(amount: int) -> void:
	# Клиент только отображает бой: урон и смерти считает хост. Навыки
	# клиента попадают в зеркала врагов напрямую, минуя hurtbox, поэтому
	# проверка нужна и здесь.
	var network := get_node_or_null("/root/NetworkManager")
	if network != null and network.has_method("is_client") and network.is_client():
		return
	if amount <= 0 or is_respawning or health.is_dead():
		return
	var fatal: bool = health.take_damage(amount, true, false)
	if _fx_material != null and is_inside_tree():
		if _hit_flash_tween != null and _hit_flash_tween.is_valid():
			_hit_flash_tween.kill()
		_fx_material.set_shader_parameter("flash_amount", 0.72)
		_hit_flash_tween = create_tween()
		_hit_flash_tween.tween_method(
			func(v: float):
				if _fx_material != null:
					_fx_material.set_shader_parameter("flash_amount", v),
			0.72, 0.0, 0.11
		)
	var parent := get_parent()
	if parent is Node2D and get_tree() != null:
		var pop_col := Color(1.0, 0.62, 0.24, 1.0) if is_burning() else (Color(0.55, 0.90, 1.0, 1.0) if is_chilled() else Color(0.96, 0.98, 1.0, 1.0))
		SkillVisuals.damage_popup(parent as Node2D, global_position, amount, false, pop_col)
	if fatal:
		_die()

func _give_xp_to_player() -> void:
	var flawless: bool = get_parent().get("_flawless") == true
	XPComponent.award(get_tree(), XPComponent.enemy_base(scene_file_path, is_in_group("summoned_minion"), flawless))

func _give_gold_to_player() -> void:
	if gold_reward <= 0:
		return
	GameManager.grant_coins(gold_reward)

## Шанс 1% на дополнительную награду за убийство: ключ или сундук.
func _grant_random_reward() -> void:
	var reward := GameManager.roll_enemy_kill_reward()
	match reward:
		"key":
			GameManager.add_key()
			GameManager.show_message("Удача: ключ!")
		"chest":
			RoomManager.spawn_reward_chest(to_global(Vector2.ZERO))
			GameManager.show_message("Удача: сундук!")
