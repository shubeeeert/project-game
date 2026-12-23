class_name SkillIcon
extends Control

## Векторная иконка слота: замок для заблокированного навыка и звезда
## для полученного. Звезда окрашивается в цвет стихии.

@export var icon_type: StringName = &"lock"
@export var element: StringName = &""
@export var lock_color: Color = Color(0.62, 0.68, 0.78, 0.95)
@export var star_color: Color = Color(1.0, 0.86, 0.35, 1.0)

func configure_lock() -> void:
	icon_type = &"lock"
	element = &""
	queue_redraw()

func configure_skill(skill_element: StringName) -> void:
	icon_type = &"star"
	element = skill_element
	queue_redraw()

func _draw() -> void:
	var center: Vector2 = size * 0.5
	if icon_type == &"lock":
		_draw_lock(center)
	elif icon_type == &"star":
		_draw_star(center)
	else:
		_draw_star(center)

func _draw_lock(center: Vector2) -> void:
	var extent := Vector2.ONE * minf(size.x,size.y)*.74
	draw_texture_rect(preload("res://sprites/abyss/frames/lock.png"),Rect2(center-extent*.5,extent),false,lock_color)

func _draw_star(center: Vector2) -> void:
	var radius: float = minf(size.x, size.y) * 0.40
	var inner: float = radius * 0.44
	var tint := star_color
	if element != &"":
		tint = Elements.color(element)
	var points: PackedVector2Array = PackedVector2Array()
	for i in range(10):
		var angle := -PI * 0.5 + PI * float(i) / 5.0
		var r := radius if i % 2 == 0 else inner
		points.append(center + Vector2(cos(angle), sin(angle)) * r)
	draw_colored_polygon(points, tint)
	draw_polyline(points, Color(1.0, 1.0, 1.0, 0.8), 2.0, true)
