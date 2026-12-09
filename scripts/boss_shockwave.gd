extends Node2D

## Расходящееся кольцо от прыжка третьего босса.
## Чисто визуальный эффект: урона не наносит, живёт доли секунды.

var _duration: float = 0.35
var _radius: float = 110.0
var _color: Color = Color(1.0, 0.5, 0.2, 0.9)
var _time: float = 0.0

func setup(radius: float, duration: float, color: Color) -> void:
	_radius = maxf(8.0, radius)
	_duration = maxf(0.05, duration)
	_color = color

func _ready() -> void:
	z_index = 4
	add_to_group("boss_shockwave")
	add_to_group("network_projectile")

func network_visual() -> Dictionary:
	return {"kind": "ring", "radius": _radius, "color": _color}

func _process(delta: float) -> void:
	_time += delta
	if _time >= _duration:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	var t := clampf(_time / _duration, 0.0, 1.0)
	var radius := _radius * t
	var alpha := 1.0 - t
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 64,
		Color(_color.r, _color.g, _color.b, alpha * 0.9), 5.0)
	draw_arc(Vector2.ZERO, radius * 0.7, 0.0, TAU, 64,
		Color(_color.r, _color.g, _color.b, alpha * 0.45), 2.0)
