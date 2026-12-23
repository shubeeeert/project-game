extends Node2D

@export var health_component: HealthComponent
@export var bar_width: float = 44.0
@export var bar_height: float = 5.0
@export var offset_y: float = -34.0

@onready var background: ColorRect = $Background
@onready var fill: ColorRect = $Fill

var _highlight: ColorRect = null

func _ready() -> void:
	position.y = offset_y

	# Пиксельная внешняя рамка для 32-битной читаемости
	var border := ColorRect.new()
	border.name = "RetroBorder"
	border.size = Vector2(bar_width + 4.0, bar_height + 4.0)
	border.position = Vector2(-bar_width / 2.0 - 2.0, -2.0)
	border.color = Color(0.02, 0.04, 0.08, 0.96)
	border.z_index = -1
	add_child(border)
	move_child(border, 0)

	background.size = Vector2(bar_width, bar_height)
	background.position = Vector2(-bar_width / 2.0, 0.0)
	background.color = Color(0.08, 0.12, 0.18, 0.94)

	fill.size = Vector2(bar_width, bar_height)
	fill.position = Vector2(-bar_width / 2.0, 0.0)
	fill.color = Color(0.24, 0.92, 0.46)

	_highlight = ColorRect.new()
	_highlight.name = "RetroHighlight"
	_highlight.size = Vector2(bar_width, 2.0)
	_highlight.position = Vector2(-bar_width / 2.0, 0.0)
	_highlight.color = Color(1.0, 1.0, 1.0, 0.35)
	add_child(_highlight)

	if health_component:
		health_component.health_changed.connect(_update_bar)
		_update_bar(health_component.current_health)

func _update_bar(current_health: int) -> void:
	if not health_component:
		return

	visible = current_health < health_component.max_health and current_health > 0
	var percent := clampf(float(current_health) / float(maxi(1, health_component.max_health)), 0.0, 1.0)
	fill.size.x = floor(bar_width * percent)
	if _highlight != null:
		_highlight.size.x = fill.size.x

	if percent > 0.6:
		fill.color = Color(0.22, 0.92, 0.48)
	elif percent > 0.3:
		fill.color = Color(0.98, 0.78, 0.18)
	else:
		fill.color = Color(0.98, 0.24, 0.30)
