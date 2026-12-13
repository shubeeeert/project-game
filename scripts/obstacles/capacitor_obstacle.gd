extends "res://obstacle.gd"

## Эксклюзивное препятствие Этажа 2 («Материнская плата»):
## Твёрдый силовой конденсатор, который периодически заряжается и разряжает
## электрическую ударную волну вокруг себя.

@export var cycle_interval: float = 3.2
@export var charge_duration: float = 0.7
@export var discharge_radius: float = 86.0

var _timer: float = 0.0
var _charging: bool = false
var _discharge_flash: float = 0.0


func _ready() -> void:
	obstacle_type = "capacitor"
	solid = true
	health = 0
	if damage <= 0:
		damage = 14
	super._ready()
	# Разводим фазы конденсаторов в комнате по координатам, чтобы разряды
	# создавали живой ритм цепи, а не срабатывали синхронно.
	var phase_seed: int = abs(int(round(global_position.x)) * 3 + int(round(global_position.y)) * 7) % 19
	_timer = cycle_interval * 0.4 + float(phase_seed) * 0.11
	if sprite != null:
		sprite.frame = 0


func _physics_process(delta: float) -> void:
	if _discharge_flash > 0.0:
		_discharge_flash = maxf(0.0, _discharge_flash - delta)
		if sprite != null:
			sprite.frame = 3
			sprite.modulate = Color(1.25, 1.45, 1.55, 1.0)
		if _discharge_flash <= 0.0 and sprite != null:
			sprite.frame = 0
			sprite.modulate = Color.WHITE
		return

	_timer -= delta
	if not _charging:
		if sprite != null:
			sprite.frame = 0
			sprite.modulate = Color.WHITE
		if _timer <= 0.0:
			_charging = true
			_timer = charge_duration
			if get_parent() is Node2D:
				SkillVisuals.ring(get_parent() as Node2D, global_position,
					Color(1.0, 0.85, 0.25, 0.7), discharge_radius * 0.72, charge_duration * 0.85, 3.0)
	else:
		var ratio: float = 1.0 - clampf(_timer / maxf(0.05, charge_duration), 0.0, 1.0)
		if sprite != null:
			sprite.frame = 1 if ratio < 0.5 else 2
			var pulse: float = 1.0 + 0.25 * sin(ratio * TAU * 4.0)
			sprite.modulate = Color(pulse, pulse * 0.96, 0.8 + 0.4 * ratio, 1.0)
		if _timer <= 0.0:
			_charging = false
			_timer = cycle_interval
			_discharge_flash = 0.28
			_discharge()


func _discharge() -> void:
	if get_parent() is Node2D:
		SkillVisuals.shockwave(get_parent() as Node2D, global_position,
			Color(0.32, 0.96, 1.0, 1.0), discharge_radius)
	var tree := get_tree()
	if tree == null:
		return
	for node in tree.get_nodes_in_group("player"):
		if not (node is Node2D):
			continue
		var p: Node2D = node as Node2D
		if p.global_position.distance_to(global_position) <= discharge_radius:
			if p.has_method("take_environment_damage"):
				p.take_environment_damage(damage)
