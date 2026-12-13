extends Control
class_name HudBar

## Ретро 32-битная сегментированная кибер-полоска здоровья/опыта.
## Имеет двойную пиксельную рамку, догоняющий шлейф полученного урона,
## пиксельные иконки и пульсацию тревоги при низком HP.

@export var fill_left: Color = Color(0.18, 0.94, 0.54)
@export var fill_right: Color = Color(0.16, 0.78, 0.98)
@export var background_color: Color = Color(0.02, 0.05, 0.09, 0.96)
@export var border_color: Color = Color(0.24, 0.88, 0.98, 0.95)
@export var icon_kind: String = "hp"
@export var show_values: bool = true
@export var corner_radius: int = 0
@export var font_size: int = 18

var _ratio: float = 1.0
var _display_ratio: float = 1.0
var _ghost_ratio: float = 1.0
var _value_text: String = ""
var _title_text: String = ""
var _label: Label = null
var _pulse_time: float = 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_label = Label.new()
	_label.name = "Value"
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label.offset_left = 44.0
	_label.offset_right = -12.0
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", font_size)
	_label.add_theme_color_override("font_color", Color(0.96, 0.99, 1.0))
	_label.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.08, 1.0))
	_label.add_theme_constant_override("outline_size", 4)
	add_child(_label)
	set_process(true)
	queue_redraw()

func set_values(current: float, maximum: float, title: String = "") -> void:
	_ratio = 0.0 if maximum <= 0.0 else clampf(current / maximum, 0.0, 1.0)
	if _ratio > _ghost_ratio:
		_ghost_ratio = _ratio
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
	var prev_disp := _display_ratio
	var prev_ghost := _ghost_ratio
	_display_ratio = move_toward(_display_ratio, _ratio, maxf(0.05, absf(_ratio - _display_ratio) * 12.0) * delta)
	_ghost_ratio = move_toward(_ghost_ratio, _ratio, maxf(0.03, absf(_ratio - _ghost_ratio) * 2.8) * delta)
	if _ratio <= 0.3:
		_pulse_time += delta
	if not is_equal_approx(prev_disp, _display_ratio) or not is_equal_approx(prev_ghost, _ghost_ratio) or _ratio <= 0.3:
		queue_redraw()

func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var active_border := border_color
	if _ratio <= 0.3 and icon_kind == "hp":
		var alert := 0.5 + 0.5 * sin(_pulse_time * 10.0)
		active_border = border_color.lerp(Color(1.0, 0.28, 0.32, 1.0), alert)

	# Жёсткая 32-битная тень
	draw_rect(Rect2(rect.position + Vector2(3, 3), rect.size), Color(0.0, 0.0, 0.0, 0.62))
	# Внешняя тёмная обводка + цветная неоновая рамка
	draw_rect(rect, Color(0.01, 0.03, 0.06, 1.0))
	draw_rect(rect.grow(-1.0), active_border, false, 2.0)
	draw_rect(rect.grow(-3.0), background_color)

	# Разделитель отсека иконки
	var icon_box := Rect2(4.0, 4.0, 32.0, size.y - 8.0)
	draw_rect(icon_box, Color(0.04, 0.11, 0.17, 1.0))
	draw_rect(Rect2(icon_box.end.x, 4.0, 2.0, size.y - 8.0), Color(active_border.r, active_border.g, active_border.b, 0.55))

	var bar_inner := Rect2(icon_box.end.x + 4.0, 5.0, maxf(0.0, size.x - icon_box.end.x - 9.0), size.y - 10.0)
	draw_rect(bar_inner, Color(0.015, 0.035, 0.06, 1.0))

	# Шлейф потерянного HP (золотисто-белый, как в 32-битных аркадах)
	if _ghost_ratio > _display_ratio + 0.002:
		var ghost_rect := Rect2(bar_inner.position, Vector2(bar_inner.size.x * _ghost_ratio, bar_inner.size.y))
		draw_rect(ghost_rect, Color(1.0, 0.88, 0.42, 0.78))

	# Основная заливка с 32-битным ступенчатым градиентом и верхним пиксельным бликом
	if _display_ratio > 0.001:
		var fill_w := bar_inner.size.x * _display_ratio
		var fill_rect := Rect2(bar_inner.position, Vector2(fill_w, bar_inner.size.y))
		var steps := 14
		var sw := fill_rect.size.x / float(steps)
		for i in range(steps):
			var t := float(i) / float(steps - 1)
			var c := fill_left.lerp(fill_right, t)
			draw_rect(Rect2(fill_rect.position + Vector2(sw * float(i), 0.0), Vector2(sw + 1.0, fill_rect.size.y)), c)
		# Верхний яркий пиксельный блик + нижняя тень
		draw_rect(Rect2(fill_rect.position, Vector2(fill_rect.size.x, 4.0)), Color(1.0, 1.0, 1.0, 0.28))
		draw_rect(Rect2(fill_rect.position + Vector2(0.0, fill_rect.size.y - 4.0), Vector2(fill_rect.size.x, 4.0)), Color(0.0, 0.0, 0.0, 0.30))

	# Сегментные засечки каждые 22px
	var seg_x := bar_inner.position.x + 22.0
	while seg_x < bar_inner.end.x - 4.0:
		draw_rect(Rect2(seg_x, bar_inner.position.y, 2.0, bar_inner.size.y), Color(0.02, 0.05, 0.09, 0.45))
		seg_x += 22.0

	# Пиксельные уголки-скобки
	var corner_c := Color(0.75, 0.98, 1.0, 0.95)
	draw_rect(Rect2(0, 0, 6, 2), corner_c)
	draw_rect(Rect2(0, 0, 2, 6), corner_c)
	draw_rect(Rect2(size.x - 6, size.y - 2, 6, 2), corner_c)
	draw_rect(Rect2(size.x - 2, size.y - 6, 2, 6), corner_c)

	_draw_pixel_icon(icon_box)

func _draw_pixel_icon(box: Rect2) -> void:
	var c := box.get_center().floor()
	if icon_kind == "hp":
		# Пиксельный медицинский/сердечный знак с бликом
		draw_rect(Rect2(c + Vector2(-4, -10), Vector2(8, 20)), Color(0.10, 0.02, 0.04, 1.0))
		draw_rect(Rect2(c + Vector2(-10, -4), Vector2(20, 8)), Color(0.10, 0.02, 0.04, 1.0))
		draw_rect(Rect2(c + Vector2(-3, -8), Vector2(6, 16)), Color(1.0, 0.30, 0.36, 1.0))
		draw_rect(Rect2(c + Vector2(-8, -3), Vector2(16, 6)), Color(1.0, 0.30, 0.36, 1.0))
		draw_rect(Rect2(c + Vector2(-2, -7), Vector2(3, 4)), Color(1.0, 0.78, 0.80, 1.0))
	else:
		# Пиксельный золотой кристалл XP
		var pts := PackedVector2Array([
			c + Vector2(0, -9), c + Vector2(4, -3),
			c + Vector2(9, 0), c + Vector2(4, 3),
			c + Vector2(0, 9), c + Vector2(-4, 3),
			c + Vector2(-9, 0), c + Vector2(-4, -3),
		])
		draw_colored_polygon(pts, Color(1.0, 0.84, 0.24, 1.0))
		draw_rect(Rect2(c + Vector2(-2, -2), Vector2(4, 4)), Color(1.0, 0.99, 0.86, 1.0))
