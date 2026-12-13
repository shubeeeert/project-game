class_name SwordTrail
extends Node2D

## Ретро 32-битный неоново-плазменный след дуги меча с пиксельными искрами.

const MAX_SEGMENTS: int = 24
const SEGMENT_STEP: float = 0.09
const BASE_WIDTH: float = 14.0

var _from_angle: float = 0.0
var _current_angle: float = 0.0
var _radius: float = 48.0
var _active: bool = false
var _fade_tween: Tween

func _ready() -> void:
	visible = false
	modulate = Color.WHITE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func begin(from_angle: float, to_angle: float, radius: float) -> void:
	_kill_fade()
	_from_angle = from_angle
	_current_angle = from_angle
	_radius = maxf(radius, 8.0)
	_active = true
	modulate = Color.WHITE
	visible = true
	queue_redraw()

func update_angle(angle: float) -> void:
	if not _active:
		return
	_current_angle = angle
	queue_redraw()

func finish() -> void:
	if not _active:
		return
	_active = false
	_kill_fade()
	_fade_tween = create_tween()
	_fade_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_fade_tween.tween_property(self, "modulate:a", 0.0, 0.16)
	_fade_tween.tween_callback(_hide)

func reset() -> void:
	_kill_fade()
	_active = false
	modulate = Color.WHITE
	visible = false
	queue_redraw()

func _hide() -> void:
	visible = false
	modulate = Color.WHITE

func _kill_fade() -> void:
	if _fade_tween and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null

func _draw() -> void:
	if not _active:
		return
	var span: float = _current_angle - _from_angle
	if absf(span) < 0.01:
		return
	var steps: int = clampi(int(ceil(absf(span) / SEGMENT_STEP)), 4, MAX_SEGMENTS)
	for i in range(steps):
		var t0: float = float(i) / float(steps)
		var t1: float = float(i + 1) / float(steps)
		var angle0: float = lerpf(_from_angle, _current_angle, t0)
		var angle1: float = lerpf(_from_angle, _current_angle, t1)
		var point0: Vector2 = Vector2(cos(angle0), sin(angle0)) * _radius
		var point1: Vector2 = Vector2(cos(angle1), sin(angle1)) * _radius
		var intensity: float = t1 * t1
		var width: float = BASE_WIDTH * (0.35 + 0.65 * t1)
		# Внешняя кибер-голубая аура (32-битная резкая полоса)
		draw_line(point0, point1, Color(0.24, 0.88, 1.0, 0.24 * intensity), width * 1.9, false)
		# Основная плазменно-золотая дуга
		draw_line(point0, point1, Color(1.0, 0.84, 0.34, 0.55 * intensity), width * 0.9, false)
		# Ослепительно-белая кромка лезвия
		draw_line(point0, point1, Color(0.95, 0.99, 1.0, 0.92 * intensity), maxf(2.0, width * 0.28), false)
		# Пиксельные искры вдоль дуги
		if i % 3 == 0 and t1 > 0.35:
			var spark_pos := point1 + Vector2(cos(angle1), sin(angle1)) * 6.0
			draw_rect(Rect2(spark_pos - Vector2(2, 2), Vector2(4, 4)), Color(0.55, 0.96, 1.0, 0.75 * intensity))
	# Пиксельный ромб-блик на кончике меча
	var tip: Vector2 = Vector2(cos(_current_angle), sin(_current_angle)) * _radius
	draw_rect(Rect2(tip - Vector2(5, 5), Vector2(10, 10)), Color(0.32, 0.94, 1.0, 0.42))
	draw_rect(Rect2(tip - Vector2(3, 3), Vector2(6, 6)), Color(1.0, 0.99, 0.92, 0.95))
