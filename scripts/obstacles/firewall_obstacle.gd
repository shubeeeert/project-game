extends "res://obstacle.gd"

## Эксклюзивное препятствие Этажа 3 («Рабочий стол»):
## Твёрдый блок системного Брандмауэра (Firewall), периодически сканирующий
## область вокруг себя огненным импульсом.

@export var scan_interval: float = 2.9
@export var warn_duration: float = 0.55
@export var scan_radius: float = 80.0

var _timer: float = 0.0
var _warning: bool = false


func _ready() -> void:
	obstacle_type = "firewall"
	solid = true
	health = 0
	if damage <= 0:
		damage = 12
	super._ready()
	var seed_val: int = abs(int(round(global_position.x)) * 5 + int(round(global_position.y)) * 11) % 17
	_timer = scan_interval * 0.45 + float(seed_val) * 0.1


func _physics_process(delta: float) -> void:
	_timer -= delta
	if not _warning:
		if sprite != null:
			sprite.modulate = Color.WHITE
		if _timer <= 0.0:
			_warning = true
			_timer = warn_duration
			if get_parent() is Node2D:
				SkillVisuals.ring(get_parent() as Node2D, global_position,
					Color(1.0, 0.56, 0.18, 0.65), scan_radius * 0.65, warn_duration * 0.9, 2.5)
	else:
		if sprite != null:
			var glow: float = 1.15 + 0.25 * sin(_timer * 26.0)
			sprite.modulate = Color(glow, 0.85, 0.72, 1.0)
		if _timer <= 0.0:
			_warning = false
			_timer = scan_interval
			_emit_firewall_pulse()


func _emit_firewall_pulse() -> void:
	if get_parent() is Node2D:
		SkillVisuals.ring(get_parent() as Node2D, global_position,
			Color(1.0, 0.28, 0.16, 0.95), scan_radius, 0.42, 5.5)
		SkillVisuals.burst(get_parent() as Node2D, global_position,
			Color(1.0, 0.52, 0.16, 0.95), 32.0, 0.25)
	var tree := get_tree()
	if tree == null:
		return
	for node in tree.get_nodes_in_group("player"):
		if not (node is Node2D):
			continue
		var p: Node2D = node as Node2D
		if p.global_position.distance_to(global_position) <= scan_radius:
			if p.has_method("take_environment_damage"):
				p.take_environment_damage(damage)
