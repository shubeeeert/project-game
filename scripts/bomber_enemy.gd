extends "res://scripts/enemy.gd"

## Слайм-бомбер: подходит к игроку, поджигает фитиль с предупреждающим
## кольцом зоны поражения и взрывается пиксельным огненным взрывом.

const CELL: float = 64.0
const TRIGGER_RANGE: float = 1.7 * CELL
const FUSE_TIME: float = 0.9
const EXPLOSION_RADIUS: float = 1.9 * CELL
const EXPLOSION_DAMAGE: int = 24
const EXPLOSION_COLOR: Color = Color(1.0, 0.45, 0.15)

const SkillVisuals = preload("res://scripts/skill_visuals.gd")

var _fuse_left: float = -1.0
var _exploded: bool = false
var _base_scale: Vector2 = Vector2.ONE
var _pulse: float = 0.0

func _ready() -> void:
	super._ready()
	_base_scale = sprite.scale

func is_fuse_lit() -> bool:
	return _fuse_left >= 0.0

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

	if _fuse_left >= 0.0:
		if not is_stunned() and not is_frozen():
			_fuse_left -= action_delta(delta)
			_pulse += delta
		var t := 1.0 - clampf(_fuse_left / FUSE_TIME, 0.0, 1.0)
		sprite.scale = _base_scale * (1.0 + 0.30 * t)
		var blink := 0.5 + 0.5 * sin(_pulse * 28.0)
		sprite.modulate = status_tint().lerp(Color(1.85, 0.35, 0.2), blink * 0.8 + 0.2)
		queue_redraw()
		if _fuse_left <= 0.0:
			_explode()
			return
	elif can_act() and can_move and player != null and not is_stunned():
		var dist := global_position.distance_to(player.global_position)
		if dist <= TRIGGER_RANGE:
			_light_fuse()
		else:
			velocity = _chase_velocity(player, delta)

	velocity += knockback_velocity
	if knockback_velocity.length() > 0.0:
		knockback_velocity = knockback_velocity.lerp(Vector2.ZERO, 10.0 * delta)
	move_and_slide()
	if sprite != null and absf(velocity.x) > 8.0:
		sprite.flip_h = (velocity.x < 0.0)

func network_cue() -> Variant:
	return Vector2(_fuse_left,_pulse) if _fuse_left >= 0.0 and not _exploded else null

func _read_cue(cue: Variant) -> void:
	_fuse_left = cue.x if cue != null else -1.0
	if cue != null:
		_pulse = cue.y
	queue_redraw()

func _draw() -> void:
	if _fuse_left < 0.0 or _exploded:
		return
	var t := 1.0 - clampf(_fuse_left / FUSE_TIME, 0.0, 1.0)
	var blink := 0.5 + 0.5 * sin(_pulse * 26.0)
	draw_circle(Vector2.ZERO, EXPLOSION_RADIUS * t, Color(1.0, 0.32, 0.16, 0.12 + 0.10 * blink))
	draw_arc(Vector2.ZERO, EXPLOSION_RADIUS, 0.0, TAU, 32, Color(1.0, 0.42, 0.18, 0.55 + 0.35 * blink), 2.5, false)

func _light_fuse() -> void:
	if _fuse_left >= 0.0:
		return
	_fuse_left = FUSE_TIME
	_pulse = 0.0
	if contact_hitbox != null:
		contact_hitbox.damage = 0
	queue_redraw()

func _explode() -> void:
	preload("res://scripts/audio_event.gd").sfx(self, "explosion")
	if _exploded:
		return
	_exploded = true
	is_respawning = true
	var room := get_parent() as Node2D
	if room != null:
		SkillVisuals.fire_explosion(room, global_position, EXPLOSION_RADIUS)
	# В кооперативе взрыв задевает всех живых игроков в радиусе поражения.
	var tree := get_tree()
	if tree != null:
		var dmg := scaled_damage(EXPLOSION_DAMAGE)
		for node in tree.get_nodes_in_group("player"):
			if not is_instance_valid(node) or not (node is Node2D):
				continue
			if node.get("is_dead") == true:
				continue
			if global_position.distance_to((node as Node2D).global_position) <= EXPLOSION_RADIUS:
				if node.has_method("take_environment_damage"):
					node.take_environment_damage(dmg)
	if persistent_death and room != null:
		RoomManager.on_enemy_died()
	queue_free()

func _respawn() -> void:
	super._respawn()
	_fuse_left = -1.0
	_exploded = false
	_pulse = 0.0
	sprite.scale = _base_scale
	if contact_hitbox != null:
		contact_hitbox.damage = contact_damage
	queue_redraw()
