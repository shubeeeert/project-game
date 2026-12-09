extends Control
class_name HudBar

## Крупная HUD-полоска здоровья/опыта.
##
## Рисуется кодом: скруглённый тёмный фон, рамка, градиентная заливка,
## блик и маленькая иконка. Значение плавно догоняет новое, поэтому урон
## и опыт читаются как анимация, а не как рывок прямоугольника.

@export var fill_left: Color = Color(0.20, 0.92, 0.55)
@export var fill_right: Color = Color(0.10, 0.72, 0.95)
@export var background_color: Color = Color(0.02, 0.05, 0.08, 0.92)
@export var border_color: Color = Color(0.16, 0.72, 0.86, 0.85)
@export var icon_kind: String = "hp"
@export var show_values: bool = true
@export var corner_radius: int = 9
@export var font_size: int = 18

var _ratio: float = 1.0
var _display_ratio: float = 1.0
var _value_text: String = ""
var _title_text: String = ""
var _label: Label = null
var _pulse_time: float = 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = Label.new()
	_label.name = "Value"
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label.offset_left = 40.0
	_label.offset_right = -12.0
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", font_size)
	_label.add_theme_color_override("font_color", Color(0.96, 0.99, 1.0))
	_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_label.add_theme_constant_override("shadow_offset_x", 1)
	_label.add_theme_constant_override("shadow_offset_y", 1)
	add_child(_label)
	set_process(true)
	queue_redraw()

func set_values(current: float, maximum: float, title: String = "") -> void:
	_ratio = 0.0 if maximum <= 0.0 else clampf(current / maximum, 0.0, 1.0)
	_title_text = title
	if show_values:
		_value_text = "%d / %d" % [int(round(maxf(0.0, current))), int(round(maxf(0.0, maximum)))]
	else:
		_value_text = title
	if _label != null:
		_label.text = _value_text
	queue_redraw()

func set_title(title: String) -> void:
	_title_text = title
	if not show_values:
		_value_text = title
		if _label != null:
			_label.text = title
	queue_redraw()

func ratio() -> float:
	return _ratio

func _process(delta: float) -> void:
	var previous := _display_ratio
	_display_ratio = move_toward(_display_ratio, _ratio, maxf(0.02, absf(_ratio - _display_ratio) * 8.0) * delta)
	if _ratio <= 0.3:
		_pulse_time += delta
	if not is_equal_approx(previous, _display_ratio) or _ratio <= 0.3:
		queue_redraw()

func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var radius := float(corner_radius)

	# Мягкая тень под полоской.
	var shadow := _rounded_style(Color(0, 0, 0, 0.42), radius)
	draw_style_box(shadow, Rect2(rect.position + Vector2(0, 3), rect.size))

	var back := _rounded_style(background_color, radius)
	back.border_color = border_color
	back.set_border_width_all(2)
	draw_style_box(back, rect)

	var inner := rect.grow(-4.0)
	if _display_ratio > 0.001:
		var fill_rect := Rect2(inner.position, Vector2(inner.size.x * _display_ratio, inner.size.y))
		var fill_style := _rounded_style(fill_left, maxi(2, corner_radius - 3))
		fill_style.bg_color = Color(0, 0, 0, 0)
		fill_style.border_color = Color(0, 0, 0, 0)
		draw_style_box(fill_style, fill_rect)
		_draw_gradient_fill(fill_rect)

		# Верхний блик: полоска чуть светлее, как стекло.
		draw_rect(Rect2(fill_rect.position + Vector2(0, 2),
			Vector2(fill_rect.size.x - 2.0, maxf(2.0, fill_rect.size.y * 0.28))),
			Color(1, 1, 1, 0.16))

		# Пульсация на низком здоровье.
		if _ratio <= 0.3 and icon_kind == "hp":
			var pulse := 0.35 + 0.35 * sin(_pulse_time * 8.0)
			var glow := _rounded_style(Color(1.0, 0.2, 0.18, 0.10 + pulse * 0.12), maxi(2, corner_radius - 3))
			draw_style_box(glow, fill_rect.grow(2.0))

	_draw_icon(inner)
	# Внутренняя тонкая линия сверху добавляет объём.
	draw_line(inner.position + Vector2(radius, 1),
		Vector2(inner.end.x - radius, inner.position.y + 1),
		Color(1, 1, 1, 0.10), 1.0)

func _draw_gradient_fill(rect: Rect2) -> void:
	var steps := 28
	var step_width := rect.size.x / float(steps)
	for i in range(steps):
		var t := float(i) / float(steps - 1)
		var color := fill_left.lerp(fill_right, t)
		draw_rect(Rect2(rect.position + Vector2(step_width * float(i), 0),
			Vector2(step_width + 1.0, rect.size.y)), color)

func _draw_icon(area: Rect2) -> void:
	var center := Vector2(area.position.x + 17.0, area.position.y + area.size.y * 0.5)
	var ring := Color(1, 1, 1, 0.14)
	draw_circle(center, 11.0, ring)
	if icon_kind == "hp":
		var red := Color(1.0, 0.36, 0.38, 0.95)
		draw_rect(Rect2(center + Vector2(-2.0, -6.0), Vector2(4.0, 12.0)), red)
		draw_rect(Rect2(center + Vector2(-6.0, -2.0), Vector2(12.0, 4.0)), red)
	else:
		var gold := Color(1.0, 0.86, 0.30, 0.98)
		var points := PackedVector2Array([
			center + Vector2(0, -7), center + Vector2(3, -2),
			center + Vector2(8, 0), center + Vector2(3, 2),
			center + Vector2(0, 7), center + Vector2(-3, 2),
			center + Vector2(-8, 0), center + Vector2(-3, -2),
		])
		draw_colored_polygon(points, gold)
		draw_circle(center, 2.0, Color(1, 1, 1, 0.85))

func _rounded_style(color: Color, radius: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(int(radius))
	style.anti_aliasing = true
	return style
