extends Node2D

## Лёгкая визуальная копия снаряда/эффекта врага для клиента.
##
## Столкновения и урон считает только хост: этот узел нужен исключительно
## для того, чтобы второй игрок видел пули, сферы, лазеры и обломки.

var _kind: String = "bullet"
var _radius: float = 6.0
var _color: Color = Color(0.8, 0.4, 1.0)

func _ready() -> void:
	z_index = 7

func setup(kind: String, radius: float, color: Color) -> void:
	_kind = kind
	_radius = maxf(1.0, radius)
	_color = color
	queue_redraw()

func _draw() -> void:
	match _kind:
		"ring":
			draw_arc(Vector2.ZERO, _radius, 0.0, TAU, 48,
				Color(_color.r, _color.g, _color.b, 0.55), 4.0)
		"laser":
			draw_line(Vector2(-_radius, 0), Vector2(_radius + 24.0, 0),
				Color(_color.r, _color.g, _color.b, 0.85), 5.0)
			draw_circle(Vector2.ZERO, _radius, _color)
		"debris":
			draw_rect(Rect2(Vector2(-_radius, -_radius), Vector2(_radius * 2.0, _radius * 2.0)),
				_color)
		_:
			draw_circle(Vector2.ZERO, _radius + 2.0,
				Color(_color.r, _color.g, _color.b, 0.28))
			draw_circle(Vector2.ZERO, _radius, _color)
			draw_circle(Vector2(-_radius * 0.3, -_radius * 0.3), _radius * 0.42,
				Color(1, 1, 1, 0.85))
