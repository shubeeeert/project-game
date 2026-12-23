extends CharacterBody2D

const SPEED = 300.0

## Характеристики игрока и собранные предметы (дубликаты складываются).
signal item_added(item_id: String, count: int)
## Рывок ветра: сигнал для нанесения урона задетым врагам.
signal dash_hit(enemy: Node2D)
signal dash_finished

var stats: PlayerStats = null
var items: Dictionary = {}

## Исходная геометрия хитбокса меча из сцены; дальность атаки масштабирует её.
const NATIVE_HITBOX_POS: Vector2 = Vector2(52, 0)
const NATIVE_HITBOX_SIZE: Vector2 = Vector2(104, 88)
const NATIVE_HITBOX_REACH: float = 78.0
const NATIVE_SWORD_SCALE: float = 2.4

var can_attack: bool = true
var knockback_velocity: Vector2 = Vector2.ZERO
var is_dead: bool = false
var is_falling: bool = false

# ============================================
# СЕТЕВОЙ РЕЖИМ
# ============================================
## 1 — хост, 2 — клиент (в одиночной игре остаётся 0).
var network_id: int = 0
## Узел не читает локальную мышь/клавиатуру: на хосте так управляется
## второй игрок, на клиенте — персонаж хоста.
var network_remote: bool = false
## Клиентское зеркало: позиция и состояние приходят из снапшотов.
var network_follow_snapshot: bool = false
## Последний ввод удалённого игрока (движение и прицел).
var network_input: Dictionary = {"x": 0.0, "y": 0.0, "aim": Vector2.RIGHT}
var _network_items_snapshot: Dictionary = {}
var _net_target_pos: Vector2 = Vector2.ZERO
var _net_has_target: bool = false


var is_attacking: bool = false

# ============================================
# РЫВОК ВЕТРА
# ============================================
const DASH_HIT_RADIUS: float = 34.0
## Камни, стены комнаты и невидимые блоки за её границей. Рывок проходит
## сквозь врагов, но упирается в эти твёрдые слои.
const DASH_SOLID_LAYER: int = 16 | 128
## Допустимое заглубление в стену/камень (px). Если игрок оказался внутри
## твёрдого препятствия глубже, он возвращается в последнюю безопасную точку.
const SOLID_OVERLAP_TOLERANCE: float = 1.5
## Цвет подключившегося второго игрока: красный фильтр поверх спрайта.
const JOINED_PLAYER_TINT: Color = Color(1.0, 0.38, 0.38, 1.0)
## Цвет следа рывка по умолчанию (ветер). Навык может передать свой цвет.
const DEFAULT_DASH_TRAIL_COLOR: Color = Color(0.45, 1.0, 0.72, 1.0)

var is_dashing: bool = false
var _dash_direction: Vector2 = Vector2.ZERO
var _dash_speed: float = 0.0
var _dash_time_left: float = 0.0
var _dash_mask_before: int = 0
var _dash_hits: Dictionary = {}
var _dash_trail_timer: float = 0.0
var _dash_trail_color: Color = DEFAULT_DASH_TRAIL_COLOR
## Последняя позиция, где тело игрока не пересекалось со стенами/камнями.
## Нужна как страховка после рывка, сетевого снапшота или смены комнаты.
var _last_safe_position: Vector2 = Vector2.ZERO
var _invisibility_tween: Tween = null


# ============================================
# ВЗМАХ МЕЧОМ
# ============================================
const COMBO_LENGTH := 3
const COMBO_WINDOW := 0.75
const COMBO_RECOVERY := 0.42
const COMBO_HIT_INTERVAL := 0.30
const ATTACK_LUNGE_IMPULSE := 140.0
const ATTACK_IFRAME_TIME := 0.065
const ATTACK_IDLE_RETURN := 0.14
const SWING_ARC := 2.36
const NUNCHAKU_SWING_ARC: float = 2.6
## Дополнительный удар достаёт вдвое дальше обычной атаки.
const NUNCHAKU_RANGE_MULTIPLIER: float = 2.0

## Поза «в ножнах»: меч висит за спиной игрока и летает за ним.
## Меч висит у игрока: немного позади прицела и всегда ниже персонажа.
## Смещение считается в координатах игрока, поэтому меч не кувыркается,
## когда курсор пересекает игрока или верхнюю полуплоскость.
const SCABBARD_BACK: float = 8.0
const SCABBARD_DROP: float = 12.0
const SCABBARD_ROT: float = 0.3
const SCABBARD_SCALE: Vector2 = Vector2(0.8, 0.8)

## Плавное следование пивота за курсором, независимое от частоты кадров.
const AIM_SMOOTHING: float = 18.0
const AIM_MAX_SPEED: float = 14.0  # предельная угловая скорость, рад/с

# ============================================
# РЎРЎР«Р›РљР РќРђ РЈР—Р›Р«
# ============================================
@onready var hitbox_area: Area2D = %HitboxArea
@onready var hitbox_shape: CollisionShape2D = %HitboxArea/CollisionShape2D
@onready var attack_pivot: Node2D = %AttackPivot
@onready var body_shape: CollisionShape2D = $BodyShape
@onready var health = %HealthComponent
@onready var hurtbox = %HurtboxComponent
@onready var skill_manager = $SkillManager
@onready var animated_sprite = $AnimatedSprite2D
@onready var sword_pivot: Node2D = %SwordPivot
@onready var sword: Node2D = %Sword
@onready var sword_sprite: Sprite2D = %SwordSprite
@onready var sword_glow: Sprite2D = %SwordGlow
@onready var sword_trail = %SwordTrail

## Последнее направление взгляда/взмаха (для паузы и мелких поправок).
var aim_direction: Vector2 = Vector2.RIGHT
var _aim_angle: float = 0.0
var _strike_tween: Tween
var _recover_tween: Tween
## Комбо: номер удара в текущей серии (0 — серия не начата), окно на
## следующий клик и восстановление после третьего удара. Клик во время
## взмаха запоминается и запускает следующий удар сразу после него.
var _combo_hits_done: int = 0
var _combo_window_left: float = 0.0
var _combo_recovery_left: float = 0.0
var _combo_hit_cooldown_left: float = 0.0
var _attack_buffered := false
var _queued_direction := Vector2.RIGHT
var _swing_direction := Vector2.RIGHT
## Угол, на котором остановился меч. Следующий удар серии начинает движение
## ровно отсюда, поэтому между ударами меч не возвращается в исходную позу.
var _blade_angle: float = 0.0
## Враги, уже задетые текущим взмахом: эффекты не должны срабатывать дважды.
var _attack_hit_targets: Dictionary = {}
var _nunchaku_damage: float = 0.0

## Окно игры в фокусе. Когда игрок свернул игру, прицел по курсору
## не обновляется — иначе меч продолжал бы следить за мышью в других окнах.
var _window_focused: bool = true

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN:
			_window_focused = true
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			_window_focused = false
			_attack_buffered = false

func _ready() -> void:
	add_to_group("player")
	_initialize_stats()
	_window_focused = DisplayServer.window_is_focused()
	
	# Меч всегда на виду: в покое он «летает» за игроком, но не наносит урон.
	sword_sprite.visible = true
	_aim_angle = aim_direction.angle()
	sword_pivot.rotation = _aim_angle
	_blade_angle = _aim_angle
	
	if hitbox_area:
		hitbox_area.monitoring = false
		hitbox_area.monitorable = true
	if hitbox_shape:
		hitbox_shape.disabled = true
	
	# Маска уже настроена в player.tscn: стены/границы (128) и препятствия (16).
	# Враг (8) не должен быть твёрдым для игрока — иначе он «застревает»
	# между игроком и мечом и постоянно наносит контактный урон.
	sword_scabbard_pose()
	sword_trail.reset()
	sword_glow.modulate = Color(1.0, 0.82, 0.42, 0.35)
	_last_safe_position = global_position
	# У подключившегося игрока (network_id = 2) спрайт красный. Для
	# заспавненного зеркала id уже выставлен до add_child, поэтому _ready
	# успевает применить фильтр; локальному игроку main.gd вызовет метод
	# повторно после назначения network_id.
	apply_network_tint()

	# Тень и неоновая подсветка: игрок остаётся заметным на тёмном полу.
	EntityVisuals.add_shadow(self, animated_sprite, Color(0.0, 0.0, 0.0, 0.60), Vector2(64, 64))
	EntityVisuals.add_glow(self, animated_sprite, Color(0.25, 0.95, 1.00, 0.32), Vector2(64, 64), 2.1)
	
	
	health.died.connect(_on_player_died)
	hurtbox.damage_taken.connect(_on_damage_taken)
	health.damage_taken.connect(_on_health_damage_taken)
	# Слой 32 выделен под пули врагов: их слушает только hurtbox игрока,
	# поэтому пули не задевают других врагов (см. enemy_bullet.gd).
	hurtbox.collision_mask = hurtbox.collision_mask | 32
	hitbox_area.area_entered.connect(_on_attack_hit)
	RoomManager.room_changed.connect(_on_room_changed)

func _initialize_stats() -> void:
	stats = PlayerStats.new()
	stats.name = "PlayerStats"
	add_child(stats)
	stats.stats_changed.connect(_on_stats_changed)
	_on_stats_changed()

func _on_stats_changed() -> void:
	hitbox_area.damage = int(round(stats.damage))
	_apply_attack_range()

## Дальность атаки — доля клетки (базовая 1.00 = 64 px). Масштабируем хитбокс
## и меч относительно исходной геометрии сцены.
func _apply_attack_range() -> void:
	var reach_px: float = stats.attack_range * RoomGrid.CELL_SIZE
	var factor: float = reach_px / NATIVE_HITBOX_REACH
	hitbox_area.position = NATIVE_HITBOX_POS * factor
	var rect := hitbox_shape.shape as RectangleShape2D
	if rect:
		rect.size = Vector2(NATIVE_HITBOX_SIZE.x * factor, NATIVE_HITBOX_SIZE.y * factor)
	sword_sprite.scale = Vector2.ONE * (NATIVE_SWORD_SCALE * factor)
	sword_glow.scale = sword_sprite.scale * 1.08

const Relics := preload("res://scripts/relics.gd")
var hive_hits := 0
const DODGE_DELAY := 1.65
var dodge_left := 0.0

func try_dodge(direction: Vector2) -> bool:
	if dodge_left > 0.0 or network_follow_snapshot or is_falling or is_dead or is_dashing:
		return false
	if direction.is_zero_approx():
		direction = aim_direction
	if not start_dash(direction, 106.0, 0.17, Color("58f8d7")):
		return false
	grant_invincibility(0.21)
	dodge_left = DODGE_DELAY
	Relics.nova(self,"mirror", stats.damage * 0.65)
	if not network_remote and NetworkManager.is_coop():
		NetworkManager.send_dodge(direction)
	return true

func _physics_process(delta: float) -> void:
	# На паузе (или после смерти/падения) игрок не двигается.
	if get_tree().paused:
		return
	if is_dead or is_falling:
		return
	_update_combo(delta)
	dodge_left = maxf(0.0, dodge_left - delta)
	if not network_remote and _window_focused and Input.is_action_just_pressed("evade"):
		try_dodge(Input.get_vector("a", "d", "w", "s"))
	if network_follow_snapshot:
		# Позицию зеркала задаёт снапшот хоста.
		return

	# Движение
	# Рывок ветра управляет позицией сам и не реагирует на обычное движение.
	if is_dashing:
		_update_dash(delta)
		_guard_solid_overlap()
		return

	var direction := Vector2.ZERO
	if network_remote and NetworkManager.is_host():
		direction = Vector2(network_input.get("x",0.0),network_input.get("y",0.0)).limit_length()
	elif _window_focused:
		direction = Input.get_vector("a","d","w","s")
	velocity = direction * SPEED * stats.move_speed + knockback_velocity
	knockback_velocity *= exp(-15.0 * delta)
	if knockback_velocity.length_squared() < .01:
		knockback_velocity = Vector2.ZERO
	move_and_slide()
	_guard_solid_overlap()


	var lock_anim: bool = (animated_sprite.animation == &"attack" or animated_sprite.animation == &"hurt") and animated_sprite.is_playing()
	if not lock_anim:
		if velocity.length() > 0:
			if animated_sprite.animation != &"walk":
				animated_sprite.play(&"walk")
		else:
			if animated_sprite.animation != &"idle":
				animated_sprite.play(&"idle")
		
		
		
func _process(delta: float) -> void:
	if get_tree().paused:
		return
	if is_dead or is_falling:
		return
	if _net_has_target:
		var dist := global_position.distance_to(_net_target_pos)
		if network_follow_snapshot or network_remote:
			if dist > 180.0:
				global_position = _net_target_pos
			else:
				global_position = global_position.lerp(_net_target_pos, clampf(delta * 20.0, 0.0, 1.0))
		else:
			# Локальное предсказание второго игрока: мягкая коррекция без рывков назад.
			var moving_locally := velocity.length_squared() > 16.0
			if dist > 140.0:
				global_position = _net_target_pos
			elif moving_locally and dist > 32.0:
				global_position = global_position.lerp(_net_target_pos, clampf(delta * 6.0, 0.0, 1.0))
			elif not moving_locally and dist > 4.0:
				global_position = global_position.lerp(_net_target_pos, clampf(delta * 12.0, 0.0, 1.0))
	# Прицел по курсору — только когда окно игры в фокусе.
	# Свёрнутая игра не должна следить за мышью в других окнах.
	if network_remote or network_follow_snapshot:
		var network_aim: Vector2 = network_input.get("aim", aim_direction)
		if network_aim.length_squared() > 0.0001:
			aim_direction = network_aim.normalized()
	elif _window_focused:
		var mouse_direction: Vector2 = (get_global_mouse_position() - global_position).normalized()
		if mouse_direction != Vector2.ZERO:
			aim_direction = mouse_direction
	if aim_direction.x > 0 and animated_sprite.flip_h:
		animated_sprite.flip_h = false
	elif aim_direction.x < 0 and not animated_sprite.flip_h:
		animated_sprite.flip_h = true

	# Меч висит позади игрока, когда не бьёт.
	# Угол сглаживается постоянно, в том числе во время взмаха: после удара
	# пивот вернётся к актуальному направлению без рывка.
	_update_aim_angle(delta)
	# Между ударами серии меч остаётся там, где закончил взмах. В покое или
	# после восстановления он снова следует за прицелом.
	if not is_attacking and not _is_returning() and (
			_combo_hits_done == 0 or _combo_recovery_left > 0.0):
		sword_pivot.rotation = _aim_angle
		_blade_angle = _aim_angle
		sword_scabbard_pose()


func _input(event: InputEvent) -> void:
	if network_remote or network_follow_snapshot or not _window_focused or _is_paused():
		return
	if event.is_action_pressed("attack", false):
		if event is InputEventMouseButton:
			var control := get_viewport().gui_get_hovered_control()
			while control != null:
				if control is BaseButton or control is LineEdit or control is Range:
					return
				control = control.get_parent_control()
			var cursor: Vector2 = get_canvas_transform().affine_inverse() * event.position
			if not cursor.is_equal_approx(global_position):
				aim_direction = global_position.direction_to(cursor)
		start_attack()

func _is_paused() -> bool:
	var tree := get_tree()
	return tree == null or tree.paused

# ============================================
# СЕТЕВОЕ СОСТОЯНИЕ ИГРОКА
# ============================================
## Сообщает второму игроку о начале взмаха: у него проигрывается только
## визуальная атака без собственного урона.
func _sync_attack_start() -> void:
	var network := get_node_or_null("/root/NetworkManager")
	if network == null or not network.has_method("is_coop") or not network.is_coop():
		return
	if network.is_host() and network_id == 1:
		if network.has_method("host_broadcast_attack"):
			network.host_broadcast_attack(network_id, _swing_direction)
	elif network.is_client() and network_id == 2:
		if network.has_method("client_send_attack"):
			network.client_send_attack(_swing_direction)

## Применяет снапшот игрока от хоста (только клиент).
func network_apply_state(state: Dictionary) -> void:
	if state.is_empty():
		return
	# Снимок, отправленный до локального нажатия, не должен снимать его перезарядку.
	if network_remote or int(state.get("serial", -1)) == NetworkManager.action_serial:
		dodge_left = float(state.get("evade", dodge_left))
		var cooldowns: PackedFloat32Array = state.get("cooldowns", PackedFloat32Array())
		for i in mini(cooldowns.size(), skill_manager.skill_slots.size()):
			var ability: Skill = skill_manager.skill_slots[i]
			if ability and cooldowns[i] >= 0.0:
				ability.current_cooldown = cooldowns[i]
				ability.is_ready = cooldowns[i] <= 0.0
	var target: Vector2 = state.get("pos", global_position)
	_net_target_pos = target
	if not _net_has_target:
		_net_has_target = true
		if network_follow_snapshot or network_remote:
			global_position = target
	elif global_position.distance_to(target) > 160.0:
		global_position = target

	# Прицел и анимацию ходьбы/покоя из снапшота применяем ТОЛЬКО к зеркалу
	# удалённого игрока — локальный игрок 2 управляет своим прицелом и атакой сам.
	if network_follow_snapshot or network_remote:
		var aim: Vector2 = state.get("aim", aim_direction)
		if aim.length_squared() > 0.0001:
			aim_direction = aim.normalized()
		network_input["aim"] = aim_direction
		var moving := bool(state.get("moving", false))
		if animated_sprite != null:
			if aim_direction.x > 0:
				animated_sprite.flip_h = false
			elif aim_direction.x < 0:
				animated_sprite.flip_h = true
			if not is_dead and not is_falling:
				var lock_anim: bool = (animated_sprite.animation == &"attack" or animated_sprite.animation == &"hurt") and animated_sprite.is_playing()
				if not lock_anim:
					var want_animation := "walk" if moving else "idle"
					if state.get("dashing",false) and animated_sprite.sprite_frames.has_animation(&"dash"):
						want_animation = "dash"
					if animated_sprite.animation != want_animation:
						animated_sprite.play(want_animation)

	if health != null:
		health.set_network_state(
			int(state.get("hp", health.current_health)),
			int(state.get("max_hp", health.max_health)),
			bool(state.get("dead", false))
		)
	if xp_component() != null:
		xp_component().set_network_state(
			int(state.get("level", 1)),
			float(state.get("xp", 0.0))
		)
	var new_items: Dictionary = state.get("items", {})
	if new_items != _network_items_snapshot:
		_network_items_snapshot = new_items.duplicate(true)
		items = _network_items_snapshot.duplicate(true)
		var item_stats: Dictionary = state.get("stats", {})
		if stats != null and not item_stats.is_empty():
			stats.damage = float(item_stats.get("damage", stats.damage))
			stats.attack_speed = float(item_stats.get("attack_speed", stats.attack_speed))
			stats.move_speed = float(item_stats.get("move_speed", stats.move_speed))
			stats.attack_range = float(item_stats.get("attack_range", stats.attack_range))
			stats.stats_changed.emit()
		item_added.emit("", 0)

	var dead := bool(state.get("dead", false))
	if dead and not is_dead:
		_on_player_died()
	elif not dead and is_dead:
		network_revive()

## Возрождение после победы над боссом или по команде хоста.
func network_revive() -> void:
	if health != null:
		health.reset_health()
	is_dead = false
	is_falling = false
	if animated_sprite != null:
		animated_sprite.visible = true
		animated_sprite.modulate = Color.WHITE
	sword_sprite.visible = true
	sword_scabbard_pose()
	hurtbox.set_deferred("monitoring", true)
	hurtbox.set_deferred("monitorable", true)
	set_physics_process(true)
	set_process(true)
	set_process_input(true)

const PLAYER2_SHEET: Texture2D = preload("res://sprites/abyss/frames/hero2.png")
const PLAYER2_AXE: Texture2D = preload("res://sprites/abyss/frames/Axe.png")

## Уникальный спрайт-лист (красный квадрат со светящимся ядром) и топор для
## второго игрока (network_id = 2).
func apply_network_tint() -> void:
	if animated_sprite == null:
		return
	var skin := PLAYER2_SHEET if network_id == 2 else preload("res://sprites/abyss/frames/hero1.png")
	var weapon := PLAYER2_AXE if network_id == 2 else preload("res://sprites/abyss/frames/Sword.png")
	animated_sprite.self_modulate = Color.WHITE
	var frames := animated_sprite.sprite_frames.duplicate(true) as SpriteFrames
	for anim in frames.get_animation_names():
		for i in frames.get_frame_count(anim):
			var src := frames.get_frame_texture(anim, i) as AtlasTexture
			if src:
				var copy := src.duplicate() as AtlasTexture
				copy.atlas = skin
				frames.set_frame(anim, i, copy, frames.get_frame_duration(anim, i))
	var active: StringName = animated_sprite.animation
	animated_sprite.sprite_frames = frames
	animated_sprite.play(active)
	sword_sprite.texture = weapon
	sword_glow.texture = weapon

func xp_component() -> XPComponent:
	return get_node_or_null("XPComponent") as XPComponent

## Состояние игрока для снапшота хоста.
func network_state() -> Dictionary:
	var xp := xp_component()
	var timers := PackedFloat32Array()
	for ability in skill_manager.skill_slots:
		timers.append(ability.current_cooldown if ability else -1.0)
	return {
		"serial": NetworkManager.action_serial,
		"evade": dodge_left,
		"cooldowns": timers,
		"id": network_id,
		"pos": global_position,
		"aim": aim_direction,
		"moving": velocity.length_squared() > 100.0,
		"dashing": is_dashing,
		"hp": int(health.current_health) if health != null else 1,
		"max_hp": int(health.max_health) if health != null else 1,
		"dead": is_dead or (health != null and health.is_dead()),
		"level": int(xp.current_level) if xp != null else 1,
		"xp": float(xp.current_xp) if xp != null else 0.0,
		"items": items.duplicate(true),
		"stats": {
			"damage": float(stats.damage) if stats != null else 0.0,
			"attack_speed": float(stats.attack_speed) if stats != null else 1.0,
			"move_speed": float(stats.move_speed) if stats != null else 1.0,
			"attack_range": float(stats.attack_range) if stats != null else 1.0,
		},
	}

# ============================================
# АТАКА МЕЧОМ
# ============================================
## Меч «в ножнах» — висит позади игрока, остриём от цели.
func sword_scabbard_pose() -> void:
	sword.position = _scabbard_position_for(sword_pivot.rotation)
	sword.rotation = SCABBARD_ROT
	sword.scale = SCABBARD_SCALE


## Позиция меча в локальных координатах пивота для заданного угла прицела.
## Сначала смещение задаётся относительно игрока (назад и вниз), затем
## переводится в систему координат повёрнутого SwordPivot.
func _scabbard_position_for(pivot_angle: float) -> Vector2:
	var forward: Vector2 = Vector2.RIGHT.rotated(pivot_angle)
	var player_offset: Vector2 = -forward * SCABBARD_BACK + Vector2(0, SCABBARD_DROP)
	return player_offset.rotated(-pivot_angle)


## Кратчайший поворот к курсору с экспоненциальным сглаживанием и
## ограничением угловой скорости. Работает одинаково при любом FPS.
func _update_aim_angle(delta: float) -> void:
	var diff: float = angle_difference(_aim_angle, aim_direction.angle())
	var weight: float = 1.0 - exp(-AIM_SMOOTHING * maxf(delta, 0.0))
	var step: float = clampf(diff * weight, -AIM_MAX_SPEED * delta, AIM_MAX_SPEED * delta)
	_aim_angle = wrapf(_aim_angle + step, -PI, PI)


## Один слот ввода хранит направление клика до конца текущего удара.
func start_attack() -> void:
	if not can_attack or is_dead or is_falling or is_dashing or _is_paused():
		return
	if _combo_recovery_left > 0.0 or _attack_buffered or _combo_hits_done >= COMBO_LENGTH:
		return
	if not aim_direction.is_finite():
		return
	_queued_direction = Vector2.RIGHT if aim_direction.is_zero_approx() else aim_direction.normalized()
	_attack_buffered = true
	_consume_attack()

func _consume_attack() -> void:
	if not _attack_buffered or is_attacking or _combo_hit_cooldown_left > 0.0:
		return
	_attack_buffered = false
	if not can_attack or is_dead or is_dashing or is_falling:
		return
	_kill_attack_tweens()
	_attack_hit_targets.clear()
	_combo_hits_done += 1
	_combo_window_left = 0.0
	_combo_hit_cooldown_left = _combo_hit_interval()
	is_attacking = true
	_swing_direction = _queued_direction
	_sync_attack_start()
	preload("res://scripts/audio_event.gd").sfx(self, "sword_swing")
	attack_pivot.rotation = _swing_direction.angle()
	health.grant_invincibility(ATTACK_IFRAME_TIME)
	knockback_velocity += _swing_direction * ATTACK_LUNGE_IMPULSE
	sword_sprite.visible = true
	sword_glow.visible = true
	sword_trail.reset()
	if animated_sprite.sprite_frames.has_animation(&"attack"):
		animated_sprite.stop()
		animated_sprite.play(&"attack")
	var side := -1.0 if _combo_hits_done == 2 else 1.0
	var arc := SWING_ARC * side
	var start := attack_pivot.rotation + arc * 0.5
	# Даже при развороте курсора на 180° длина дуги остаётся постоянной.
	_strike_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	var windup := 0.045 / _attack_speed()
	_strike_tween.tween_method(_apply_windup_angle.bind(sword_pivot.rotation, start), 0.0, 1.0, windup)
	_strike_tween.parallel().tween_property(sword, "position", Vector2(-4, 0), windup)
	_strike_tween.parallel().tween_property(sword, "rotation", -side * 0.18, windup)
	_strike_tween.parallel().tween_property(sword, "scale", Vector2.ONE * 1.12, windup)
	_strike_tween.tween_callback(_open_strike.bind(start, start - arc))
	_strike_tween.tween_method(_set_swing_angle, start, start - arc, 0.135 / _attack_speed()).set_trans(Tween.TRANS_SINE)
	_strike_tween.parallel().tween_property(sword, "position", Vector2(6, 0), 0.07 / _attack_speed())
	_strike_tween.parallel().tween_property(sword, "rotation", side * 0.1, 0.09 / _attack_speed())
	_strike_tween.tween_callback(_end_swing)

func _combo_window() -> float:
	return COMBO_WINDOW

func _combo_recovery() -> float:
	return COMBO_RECOVERY / _attack_speed()

func _combo_hit_interval() -> float:
	return COMBO_HIT_INTERVAL / _attack_speed()

func _update_combo(delta: float) -> void:
	_combo_hit_cooldown_left = maxf(0.0, _combo_hit_cooldown_left - delta)
	if is_attacking:
		return
	if _combo_recovery_left > 0.0:
		_combo_recovery_left = maxf(0.0, _combo_recovery_left - delta)
		if _combo_recovery_left == 0.0:
			_combo_hits_done = 0
		return
	if _attack_buffered:
		_consume_attack()
	elif _combo_window_left > 0.0:
		_combo_window_left = maxf(0.0, _combo_window_left - delta)
		if _combo_window_left == 0.0:
			_combo_hits_done = 0
			_start_idle_return()

## Сброс серии (рывок, падение, смерть): не оставляем «хвост» из ударов.
func _reset_combo() -> void:
	_combo_hits_done = 0
	_combo_window_left = 0.0
	_combo_recovery_left = 0.0
	_combo_hit_cooldown_left = 0.0
	_attack_buffered = false
	_blade_angle = sword_pivot.rotation


func _open_strike(from_angle: float, to_angle: float) -> void:
	sword_glow.modulate = Color(1.0, 0.95, 0.75, 0.94)
	hitbox_shape.disabled = false
	hitbox_area.monitoring = true
	hitbox_area.monitorable = true

	var reach_px: float = stats.attack_range * RoomGrid.CELL_SIZE
	sword_trail.begin(from_angle, to_angle, reach_px)
	var strike_parent := get_parent()
	if strike_parent is Node2D and _combo_hits_done >= COMBO_LENGTH:
		SkillVisuals.slash(strike_parent as Node2D, global_position, _swing_direction,
			reach_px * 1.05, Color(0.55, 0.94, 1.0, 0.9), SWING_ARC, 0.22)


func _set_swing_angle(angle: float) -> void:
	sword_pivot.rotation = angle
	_blade_angle = angle
	sword_trail.update_angle(angle)

func _end_swing() -> void:
	hitbox_area.monitoring = false
	hitbox_shape.disabled = true
	sword_trail.finish()
	sword_glow.modulate = Color(1.0, 0.82, 0.42, 0.35)
	is_attacking = false
	if _nunchaku_damage > 0.0:
		_apply_nunchaku_arc_damage(attack_pivot.rotation, stats.attack_range * RoomGrid.CELL_SIZE * NUNCHAKU_RANGE_MULTIPLIER)
		_nunchaku_damage = 0.0
	if _combo_hits_done == COMBO_LENGTH:
		_combo_recovery_left = _combo_recovery()
		_start_idle_return()
	else:
		_combo_window_left = _combo_window()

## Плавный возврат меча в спокойную позу, когда серия прервалась или
## закончилась. Во время возврата новый клик может начать новую серию.
func _start_idle_return() -> void:
	if is_attacking or _is_returning():
		return
	var duration: float = maxf(ATTACK_IDLE_RETURN / _attack_speed(), 0.06)
	_recover_tween = create_tween()
	_recover_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_recover_tween.tween_method(_apply_recovery.bind(
		sword_pivot.rotation, sword.position, sword.rotation, sword.scale, sword_glow.modulate
	), 0.0, 1.0, duration)
	_recover_tween.tween_callback(_finish_attack)


func _is_returning() -> bool:
	return _recover_tween != null and _recover_tween.is_valid()


func _attack_speed() -> float:
	return clampf(stats.attack_speed / PlayerStats.BASE_ATTACK_SPEED, 0.65, 1.8)

## Дополнительный урон «Нунчаков» проходит один раз в конце той же дуги.
func _apply_nunchaku_arc_damage(base_angle: float, reach_px: float) -> void:
	if _nunchaku_damage <= 0.0:
		return
	var tree := get_tree()
	if tree == null:
		return
	var half_arc: float = NUNCHAKU_SWING_ARC * 0.5
	for enemy in tree.get_nodes_in_group("enemy"):
		if not is_instance_valid(enemy) or not (enemy is Node2D):
			continue
		if enemy.get("is_respawning") == true:
			continue
		var health_component = enemy.get("health")
		if health_component != null and health_component.has_method("is_dead") and health_component.is_dead():
			continue
		var offset: Vector2 = (enemy as Node2D).global_position - global_position
		if offset.length() > reach_px:
			continue
		if absf(angle_difference(offset.angle(), base_angle)) > half_arc:
			continue
		CombatEffects.nunchaku_strike(enemy as Node2D, _nunchaku_damage)
		# Второй удар — тоже атака игрока, поэтому критический удар может усилить и его.
		CombatEffects.try_critical(enemy as Node2D, _nunchaku_damage, item_count("critical_hit"))


func _finish_attack() -> void:
	is_attacking = false
	sword_pivot.rotation = _aim_angle
	_blade_angle = _aim_angle
	sword_scabbard_pose()


func _apply_windup_angle(t: float, from_angle: float, to_angle: float) -> void:
	sword_pivot.rotation = lerp_angle(from_angle, to_angle, t)
	_blade_angle = sword_pivot.rotation


func _apply_recovery(t: float, from_angle: float, from_pos: Vector2,
		from_rot: float, from_scale: Vector2, from_glow: Color) -> void:
	# Целевая поза пересчитывается под текущий угол: меч не «отрывается»
	# от игрока, если во время возврата курсор продолжает двигаться.
	sword_pivot.rotation = lerp_angle(from_angle, _aim_angle, t)
	sword.position = from_pos.lerp(_scabbard_position_for(sword_pivot.rotation), t)
	sword.rotation = lerpf(from_rot, SCABBARD_ROT, t)
	sword.scale = from_scale.lerp(SCABBARD_SCALE, t)
	sword_glow.modulate = from_glow.lerp(Color(1.0, 0.82, 0.42, 0.35), t)


func _kill_attack_tweens() -> void:
	for tween in [_strike_tween, _recover_tween]:
		if tween != null and tween.is_valid():
			tween.kill()
	_strike_tween = null
	_recover_tween = null
	_nunchaku_damage = 0.0


# ============================================
# РЫВОК ВЕТРА: СКВОЗЬ ВРАГОВ И ПРЕПЯТСТВИЯ, НО НЕ СКВОЗЬ СТЕНЫ
# ============================================
func grant_invincibility(duration: float) -> void:
	if health != null:
		health.grant_invincibility(duration)


const FIRE_BUBBLE_SHIELD_TEX: Texture2D = preload("res://sprites/abyss/frames/fire_bubble_shield.png")

## «Огненные путы»: игрок остаётся видимым, укрываясь анимированным огненным
## щитом-пузырём, и становится неуязвимым на время действия эффекта.
func start_fire_shield(duration: float) -> void:
	if is_dead or is_falling:
		return
	grant_invincibility(duration)
	preload("res://scripts/audio_event.gd").sfx(self, "fire_shield")
	modulate.a = 1.0
	if _invisibility_tween != null and _invisibility_tween.is_valid():
		_invisibility_tween.kill()
	var old_shield := get_node_or_null("FireBubbleShield")
	if old_shield != null:
		old_shield.queue_free()
	var shield := Sprite2D.new()
	shield.name = "FireBubbleShield"
	shield.texture = FIRE_BUBBLE_SHIELD_TEX
	shield.hframes = 4
	shield.frame = 0
	shield.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	shield.z_index = 12
	shield.scale = Vector2(0.45, 0.45)
	shield.modulate = Color(1.0, 1.0, 1.0, 0.95)
	add_child(shield)

	var frame_count := maxi(4, int(round(duration / 0.1)))
	var step := maxf(0.04, duration / float(frame_count))
	_invisibility_tween = create_tween()
	_invisibility_tween.tween_property(shield, "scale", Vector2(1.22, 1.22), 0.09) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for i in range(frame_count):
		_invisibility_tween.tween_callback(func():
			if is_instance_valid(shield):
				shield.frame = i % 4
		)
		_invisibility_tween.tween_interval(step)
	_invisibility_tween.tween_property(shield, "modulate:a", 0.0, 0.10)
	_invisibility_tween.tween_callback(func():
		if is_instance_valid(shield):
			shield.queue_free()
	)


func start_invisibility(duration: float) -> void:
	start_fire_shield(duration)


func start_dash(direction: Vector2, distance: float, duration: float,
		trail_color: Color = DEFAULT_DASH_TRAIL_COLOR) -> bool:
	if is_dead or is_falling or is_dashing or not direction.is_finite() or duration <= 0 or distance <= 0:
		return false
	_reset_combo()
	if is_attacking:
		_kill_attack_tweens()
		is_attacking = false
		hitbox_area.set_deferred("monitoring", false)
		hitbox_shape.set_deferred("disabled", true)
		sword_trail.reset()
		sword_pivot.rotation = _aim_angle
		sword_scabbard_pose()
	var dir := direction.normalized() if direction.length_squared() > 0.0001 else Vector2.RIGHT
	is_dashing = true
	preload("res://scripts/audio_event.gd").sfx(self, "dash")
	_dash_direction = dir
	_dash_speed = distance / maxf(duration, 0.01)
	_dash_time_left = maxf(duration, 0.01)
	_dash_mask_before = collision_mask
	_dash_hits.clear()
	_dash_trail_timer = 0.0
	_dash_trail_color = trail_color
	velocity = Vector2.ZERO
	knockback_velocity = Vector2.ZERO
	# Перед рывком выталкиваем тело из препятствия, если оно оказалось там
	# после сетевого снапшота или смены комнаты.
	push_out_of_obstacles(dir)
	# На время рывка игнорируем только врагов: их слоя нет в маске. Стены и
	# камни остаются твёрдыми, а движение выполняет move_and_collide.
	collision_mask = DASH_SOLID_LAYER
	var dash_anim: StringName = &"dash" if (animated_sprite.sprite_frames != null and animated_sprite.sprite_frames.has_animation(&"dash")) else &"walk"
	if animated_sprite.animation != dash_anim:
		animated_sprite.play(dash_anim)
	return true


## Досрочно завершить рывок (ледяное копьё при попадании во врага).
func cancel_dash() -> void:
	if is_dashing:
		_finish_dash()


func _update_dash(delta: float) -> void:
	var motion := _dash_direction * _dash_speed * minf(delta, _dash_time_left)
	# Непрерывное движение: стены, камни и невидимые блоки останавливают
	# рывок, а враги пропускаются, потому что их слоя нет в маске.
	var collision := move_and_collide(motion)
	_dash_time_left -= delta
	_collect_dash_hits()

	_dash_trail_timer -= delta
	if _dash_trail_timer <= 0.0:
		_dash_trail_timer = 0.04
		var parent := get_parent()
		if parent != null and parent is Node2D:
			SkillVisuals.trail(parent as Node2D, global_position, _dash_trail_color)
			SkillVisuals.dash_afterimage(parent as Node2D, animated_sprite, global_position, _dash_trail_color)

	if collision != null:
		_dash_time_left = 0.0
	if _dash_time_left <= 0.0:
		_finish_dash()


## Страховка от «просачивания» сквозь стены и камни. Пока тело стоит свободно,
## запоминаем позицию; если оно оказалось внутри препятствия (рывок, сетевой
## снапшот, смена комнаты), возвращаем его в последнюю безопасную точку.
func _guard_solid_overlap() -> void:
	var space := get_world_2d().direct_space_state
	if space == null or body_shape == null or body_shape.shape == null:
		return
	var params := PhysicsShapeQueryParameters2D.new()
	params.shape = body_shape.shape
	params.collision_mask = DASH_SOLID_LAYER
	# Небольшой отрицательный запас: касание стены не считается пересечением.
	params.margin = -SOLID_OVERLAP_TOLERANCE
	if _is_position_free(space, params, global_position):
		_last_safe_position = global_position
		return
	if not _is_position_free(space, params, _last_safe_position):
		return
	global_position = _last_safe_position
	velocity = Vector2.ZERO
	knockback_velocity = Vector2.ZERO
	if is_dashing:
		_finish_dash()


## Свободен ли путь от from до to для тела игрока. Проверяем частые точки, а не
## cast_motion: если старт уже пересекается с камнем, cast_motion может его
## «не заметить» и разрешить телепорт сквозь тонкую стену.
func _path_is_free(space: PhysicsDirectSpaceState2D,
		params: PhysicsShapeQueryParameters2D, from: Vector2, to: Vector2) -> bool:
	var distance := from.distance_to(to)
	var steps := maxi(1, int(ceil(distance / 8.0)))
	for i in range(1, steps + 1):
		var point := from.lerp(to, float(i) / float(steps))
		if not _is_position_free(space, params, point):
			return false
	return true


func _collect_dash_hits() -> void:
	var tree := get_tree()
	if tree == null:
		return
	for enemy in tree.get_nodes_in_group("enemy"):
		if not is_instance_valid(enemy) or not (enemy is Node2D):
			continue
		if enemy.get("is_respawning") == true:
			continue
		var health_component = enemy.get("health")
		if health_component != null and health_component.has_method("is_dead") and health_component.is_dead():
			continue
		if (enemy as Node2D).global_position.distance_to(global_position) > DASH_HIT_RADIUS:
			continue
		if _dash_hits.has(enemy):
			continue
		_dash_hits[enemy] = true
		dash_hit.emit(enemy as Node2D)


func _finish_dash() -> void:
	is_dashing = false
	_dash_time_left = 0.0
	velocity = Vector2.ZERO
	collision_mask = _dash_mask_before
	_dash_mask_before = 0
	push_out_of_obstacles(_dash_direction)
	dash_finished.emit()


## Если рывок закончился внутри камня/врага — ищем ближайшую свободную точку.
## Твёрдые препятствия и стены не пересекаются: кандидат отбрасывается, если
## путь до него задевает слой камней или стен.
func push_out_of_obstacles(direction: Vector2 = Vector2.ZERO) -> void:
	var space := get_world_2d().direct_space_state
	var shape := body_shape.shape
	if shape == null:
		return
	var params := PhysicsShapeQueryParameters2D.new()
	params.shape = shape
	params.collision_mask = DASH_SOLID_LAYER

	if _is_position_free(space, params, global_position):
		return

	# Глубокое пересечение надёжнее исправлять возвратом в безопасную точку:
	# пошаговое выталкивание могло бы протащить тело сквозь тонкую стену.
	if _is_position_free(space, params, _last_safe_position):
		global_position = _last_safe_position
		velocity = Vector2.ZERO
		knockback_velocity = Vector2.ZERO
		return

	var forward := direction.normalized() if direction.length_squared() > 0.0001 else Vector2.ZERO
	var candidates: Array = []
	if forward != Vector2.ZERO:
		# Сначала пробуем выйти вперёд — из камня или врага.
		for step in [16, 24, 32, 48, 64, 96, 128, 192, 256]:
			candidates.append(forward * float(step))
		# Узкий проход или угол: пробуем те же шаги со смещением вбок.
		var side := Vector2(-forward.y, forward.x)
		for step in [16, 24, 32, 48, 64, 96]:
			candidates.append(forward * float(step) + side * 16.0)
			candidates.append(forward * float(step) - side * 16.0)

	# Крайний случай — обычные смещения по всем сторонам.
	for offset in [
		Vector2(16, 0), Vector2(-16, 0), Vector2(0, 16), Vector2(0, -16),
		Vector2(12, 12), Vector2(-12, 12), Vector2(12, -12), Vector2(-12, -12),
		Vector2(32, 0), Vector2(-32, 0), Vector2(0, 32), Vector2(0, -32),
		Vector2(48, 0), Vector2(-48, 0), Vector2(0, 48), Vector2(0, -48),
		Vector2(64, 0), Vector2(-64, 0), Vector2(0, 64), Vector2(0, -64),
	]:
		if not candidates.has(offset):
			candidates.append(offset)

	for offset in candidates:
		var target: Vector2 = global_position + offset
		# Нельзя выталкивать игрока сквозь камень или стену: путь до точки
		# должен быть свободен от обоих слоёв, даже если сама точка уже за ними.
		if not _path_is_free(space, params, global_position, target):
			continue
		if _is_position_free(space, params, target):
			global_position = target
			return


func _is_position_free(space: PhysicsDirectSpaceState2D,
		params: PhysicsShapeQueryParameters2D, point: Vector2) -> bool:
	params.transform = Transform2D(0.0, point)
	return space.intersect_shape(params, 1).is_empty()


func apply_knockback(force: Vector2) -> void:
	if is_dead or is_dashing:
		return
	knockback_velocity = force

# ============================================
# ПРЕДМЕТЫ
# ============================================
## Выдать предмет (сундук, награда). Дубликаты разрешены: складываемые
## характеристики суммируются, шансы эффектов растут с числом копий.
func add_item(item_id: String) -> void:
	if not Items.DEFINITIONS.has(item_id):
		return
	preload("res://scripts/audio_event.gd").sfx(self, "item_pickup")
	items[item_id] = int(items.get(item_id, 0)) + 1
	Items.apply(self, item_id)
	item_added.emit(item_id, int(items[item_id]))
	_show_item_pickup(item_id)
	GameManager.show_message("Предмет: %s (x%d, редкость %d)" % [
		Items.display_name(item_id), int(items[item_id]), Items.rarity(item_id)])

func item_count(item_id: String) -> int:
	return int(items.get(item_id, 0))

## Всплывающий спрайт предмета над игроком при получении.
func _show_item_pickup(item_id: String) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var holder := Node2D.new()
	holder.global_position = global_position + Vector2(0, -44)
	holder.z_index = 20
	var icon := Sprite2D.new()
	icon.texture = ItemSprites.texture_for(item_id)
	holder.add_child(icon)
	var label := Label.new()
	label.text = Items.display_name(item_id)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.position = Vector2(-90, 20)
	label.size = Vector2(180, 20)
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Items.rarity_color(Items.rarity(item_id)))
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	holder.add_child(label)
	parent.add_child(holder)
	var tween := holder.create_tween()
	tween.set_parallel(true)
	tween.tween_property(holder, "global_position:y", holder.global_position.y - 30.0, 1.2)
	tween.tween_property(holder, "modulate:a", 0.0, 0.8).set_delay(0.4)
	tween.chain().tween_callback(holder.queue_free)

# ============================================
# ЭФФЕКТЫ ПРЕДМЕТОВ
# ============================================
## Атака задела врага: шанс цепной молнии («Электрогитара»), поджога
## («Огонь!») и повторного удара («Нунчаки»).
func _on_attack_hit(area: Area2D) -> void:
	if not is_attacking or is_dead or NetworkManager.is_client():
		return
	if not (area is HurtboxComponent):
		return
	var enemy := area.get_owner()
	if enemy == null or not enemy.is_in_group("enemy"):
		return
	if enemy.get("is_respawning") == true:
		return
	# Один враг может попасть в зону несколько раз за взмах: эффекты
	# (гитара, огонь, нунчаки) должны разыгрываться только один раз.
	if _attack_hit_targets.has(enemy):
		return
	_attack_hit_targets[enemy] = true
	Relics.on_hit(self,enemy,_combo_hits_done == COMBO_LENGTH and _attack_hit_targets.size() == 1)
	var damage: float = stats.damage
	var guitar := item_count("electric_guitar")
	if guitar > 0 and randf() < CombatEffects.guitar_chain_chance(guitar):
		CombatEffects.chain_lightning(self, enemy, 2, damage * 0.5, false)
	var fire := item_count("fire")
	if fire > 0 and randf() < CombatEffects.fire_ignite_chance(fire):
		ElementalReactions.apply_attack(enemy, Items.elements_for("fire"), 0, [], self, damage * 0.25)
	var cryo := item_count("cryo_core")
	if cryo > 0 and randf() < CombatEffects.cryo_chill_chance(cryo):
		ElementalReactions.apply_attack(enemy, Items.elements_for("cryo_core"), 0, [], self)
	var nunchaku := item_count("nunchaku")
	if nunchaku > 0 and CombatEffects.roll_nunchaku(nunchaku):
		_nunchaku_damage = CombatEffects.nunchaku_extra_damage(damage, nunchaku)
	# «Критический удар»: шанс складывается, дополнительный урон равен обычному.
	var was_crit: bool = CombatEffects.try_critical(enemy, damage, item_count("critical_hit"))
	# Вампиризм при попадании: плоское лечение (Вампирский клык / Корона) и % от макс. HP (Кровавый чип).
	CombatEffects.apply_lifesteal_on_hit(
		self,
		item_count("vampire_fang"),
		item_count("vampiric_crown"),
		item_count("blood_chip")
	)
	var hit_parent := get_parent()
	if hit_parent is Node2D:
		SkillVisuals.camera_shake(hit_parent, 5.2 if was_crit else 2.6, 0.12 if was_crit else 0.07)

## «Яблоко Содома»: шанс 20% за копию вернуть половину полученного урона через 0.5 с.
func _on_health_damage_taken(amount: int) -> void:
	Relics.nova(self,"heart_pin",float(amount))
	var count := item_count("sodom_apple")
	if count <= 0 or amount <= 0:
		return
	if randf() >= CombatEffects.sodom_apple_chance(count):
		return
	var heal_amount := int(round(float(amount) * 0.5))
	if heal_amount <= 0:
		return
	get_tree().create_timer(0.5).timeout.connect(_delayed_apple_heal.bind(heal_amount))

func _delayed_apple_heal(amount: int) -> void:
	if is_dead or health == null or health.is_dead():
		return
	health.heal(amount)
	var parent := get_parent()
	if parent is Node2D:
		SkillVisuals.heal_pulse(parent as Node2D, global_position, amount)

## «Интерлюдия»: при входе в комнату шанс 25% за копию, каждая копия даёт
## один случайный эффект.
func _on_room_changed(_pos: Vector2i, _room_type: String) -> void:
	# После загрузки комнаты игрок уже стоит у двери: это новая безопасная точка.
	_last_safe_position = global_position
	# Рывок не должен пережить смену комнаты с выключенной маской.
	if is_dashing:
		_finish_dash()
	var network := get_node_or_null("/root/NetworkManager")
	if network != null and network.has_method("is_client") and network.is_client():
		# Случайные эффекты предметов команды считает хост.
		return
	var count := item_count("interlude")
	if count <= 0:
		return
	if randf() >= CombatEffects.interlude_chance(count):
		return
	CombatEffects.trigger_interlude(self, CombatEffects.interlude_effect_count(count))

# ============================================
# РЈР РћРќ РћРў РћРљР РЈР–Р•РќРРЇ (С€РёРїС‹, СЏРјС‹)
# ============================================
## РЈСЂРѕРЅ РѕС‚ РїСЂРµРїСЏС‚СЃС‚РІРёСЏ. РРіРЅРѕСЂРёСЂСѓРµС‚ РєСЂР°С‚РєРѕРІСЂРµРјРµРЅРЅСѓСЋ РЅРµСѓСЏР·РІРёРјРѕСЃС‚СЊ,
## но не срабатывает во время падения в яму.
func take_environment_damage(amount: int) -> bool:
	var network := get_node_or_null("/root/NetworkManager")
	if network != null and network.has_method("is_client") and network.is_client():
		return false
	if is_dead or is_falling or is_dashing:
		return false
	health.take_damage(amount, true)
	return true

## Падение в яму: урон, анимация уменьшения/растворения
## и возврат в предыдущую комнату к двери, через которую игрок вошёл.
func fall_into_pit(pit_position: Vector2, damage: int) -> void:
	if is_dead or is_falling or is_dashing:
		return
	var network := get_node_or_null("/root/NetworkManager")
	if network != null and network.has_method("is_client") and network.is_client():
		# Падение и возврат в предыдущую комнату выполняет хост.
		return

	is_falling = true

	if damage > 0:
		health.take_damage(damage, true)

	if is_dead:
		is_falling = false
		return

	# Останавливаем управление и физику на время падения.
	velocity = Vector2.ZERO
	knockback_velocity = Vector2.ZERO
	set_physics_process(false)
	set_process(false)
	set_process_input(false)

	# На время падения игрок не получает урон от врагов.
	hurtbox.set_deferred("monitoring", false)
	hurtbox.set_deferred("monitorable", false)
	hitbox_area.set_deferred("monitoring", false)
	hitbox_shape.set_deferred("disabled", true)
	sword_sprite.visible = false
	_reset_combo()
	_kill_attack_tweens()
	sword_trail.reset()
	is_attacking = false

	var base_scale: Vector2 = animated_sprite.scale

	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "global_position", pit_position, 0.25)
	tween.tween_property(animated_sprite, "scale", base_scale * 0.05, 0.7) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(animated_sprite, "modulate:a", 0.0, 0.7)
	await tween.finished

	# Возвращаем комнату и внешний вид.
	animated_sprite.scale = base_scale
	animated_sprite.modulate.a = 1.0

	RoomManager.return_to_previous_room()

	hurtbox.set_deferred("monitoring", true)
	hurtbox.set_deferred("monitorable", true)
	# Меч снова на виду: он висит за игроком и не наносит урон вне взмаха.
	sword_sprite.visible = true
	sword_scabbard_pose()
	set_physics_process(true)
	set_process(true)
	set_process_input(true)
	is_falling = false

func _on_damage_taken(damage: int, hitbox: HitboxComponent, was_fatal: bool) -> void:
	if not was_fatal:
		_flash_on_hit()
		if animated_sprite != null and animated_sprite.sprite_frames != null and animated_sprite.sprite_frames.has_animation(&"hurt"):
			animated_sprite.stop()
			animated_sprite.play(&"hurt")
		var parent := get_parent()
		if parent is Node2D:
			SkillVisuals.hit_spark(parent as Node2D, global_position, Color(1.0, 0.34, 0.42, 1.0), 54.0)
			SkillVisuals.camera_shake(parent, 6.0, 0.18)
			preload("res://scripts/audio_event.gd").sfx(self, "player_hurt")

func _on_player_died() -> void:
	is_dead = true
	preload("res://scripts/audio_event.gd").sfx(self, "player_death")
	# Смерть может прервать рывок до восстановления маски. Возвращаем её,
	# чтобы игрок не остался проходимым для камней и стен.
	if is_dashing:
		is_dashing = false
		_dash_time_left = 0.0
		collision_mask = _dash_mask_before
		_dash_mask_before = 0
		_dash_hits.clear()
		dash_finished.emit()
	_reset_combo()
	_kill_attack_tweens()
	sword_trail.reset()
	set_physics_process(false)
	set_process_input(false)
	set_process(false)
	
	hitbox_area.set_deferred("monitoring", false)
	hitbox_shape.set_deferred("disabled", true)
	hurtbox.set_deferred("monitoring", false)
	hurtbox.set_deferred("monitorable", false)
	
	

func _flash_on_hit() -> void:
	var tween = create_tween()
	tween.tween_property(animated_sprite, "modulate", Color.RED, 0.05)
	tween.tween_property(animated_sprite, "modulate", Color.WHITE, 0.1)
