extends "res://obstacle.gd"

## Эксклюзивное препятствие Этажа 3 («Рабочий стол»):
## Повреждённый BSOD/Glitch-сектор на полу. Наносит глитч-урон и слегка
## сбивает движение игрока при наступании.

var _flicker_timer: float = 0.0


func _ready() -> void:
	obstacle_type = "glitch_tile"
	solid = false
	health = 0
	if damage <= 0:
		damage = 10
	trigger_cooldown = 1.0
	super._ready()


func _physics_process(delta: float) -> void:
	_flicker_timer += delta
	if sprite != null:
		# Быстрое хаотичное мерцание битого сектора
		var jitter_x: float = sin(_flicker_timer * 37.0) * 1.0
		sprite.position.x = round(jitter_x)
	super._physics_process(delta)


func _trigger(body: Node2D) -> void:
	if damage > 0 and body.has_method("take_environment_damage"):
		if body.take_environment_damage(damage):
			_cooldown = trigger_cooldown
			if get_parent() is Node2D:
				SkillVisuals.burst(get_parent() as Node2D, body.global_position,
					Color(0.95, 0.24, 1.0, 1.0), 26.0, 0.24)
				SkillVisuals.burst(get_parent() as Node2D, global_position,
					Color(0.28, 0.96, 1.0, 0.95), 24.0, 0.22)
			# Лёгкий цифровой сбой позиции/импульса при попадании на битый сектор
			if body is CharacterBody2D:
				var cb: CharacterBody2D = body as CharacterBody2D
				var push: Vector2 = (cb.global_position - global_position).normalized()
				if push == Vector2.ZERO:
					push = Vector2.RIGHT
				cb.velocity += push * 140.0
