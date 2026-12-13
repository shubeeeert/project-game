extends "res://obstacle.gd"

## Эксклюзивное препятствие Этажа 2 («Материнская плата»):
## Проходимая силовая шина питания, чередующая фазы:
## безопасная -> предупреждение -> подача тока (урон игроку на плитке).

@export var dormant_duration: float = 1.9
@export var warn_duration: float = 0.65
@export var active_duration: float = 1.35

var _state: int = 0 # 0 = dormant, 1 = warning, 2 = live electrified
var _timer: float = 0.0
var _spark_anim: float = 0.0


func _ready() -> void:
	obstacle_type = "bus_conduit"
	solid = false
	health = 0
	if damage <= 0:
		damage = 16
	trigger_cooldown = 0.85
	super._ready()
	# Сдвиг по столбцу/строке создаёт эффект бегущей волны тока вдоль дорожек платы.
	var phase: int = abs(int(round(global_position.x / 64.0)) + int(round(global_position.y / 64.0))) % 4
	_state = 0
	_timer = dormant_duration * (0.45 + float(phase) * 0.22)
	if sprite != null:
		sprite.frame = 0


func _physics_process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown -= delta
	_timer -= delta

	match _state:
		0:
			if sprite != null:
				sprite.frame = 0
				sprite.modulate = Color(0.88, 0.94, 0.90, 1.0)
			if _timer <= 0.0:
				_state = 1
				_timer = warn_duration
		1:
			if sprite != null:
				sprite.frame = 1
				var blink: float = 1.0 + 0.22 * sin(_timer * 24.0)
				sprite.modulate = Color(1.15 * blink, 0.96 * blink, 0.65, 1.0)
			if _timer <= 0.0:
				_state = 2
				_timer = active_duration
				if get_parent() is Node2D:
					SkillVisuals.burst(get_parent() as Node2D, global_position,
						Color(0.35, 0.96, 1.0, 0.85), 22.0, 0.22)
		2:
			_spark_anim += delta
			if sprite != null:
				sprite.frame = 2 if int(_spark_anim * 10.0) % 2 == 0 else 3
				sprite.modulate = Color(1.12, 1.25, 1.35, 1.0)
			if damage_area != null and _cooldown <= 0.0:
				for body in damage_area.get_overlapping_bodies():
					if body.is_in_group("player"):
						_trigger_live(body)
						break
			if _timer <= 0.0:
				_state = 0
				_timer = dormant_duration


func _trigger_live(body: Node2D) -> void:
	if damage > 0 and body.has_method("take_environment_damage"):
		if body.take_environment_damage(damage):
			_cooldown = trigger_cooldown
			if get_parent() is Node2D:
				SkillVisuals.burst(get_parent() as Node2D, body.global_position,
					Color(0.35, 0.96, 1.0, 1.0), 26.0, 0.24)
