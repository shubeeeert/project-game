extends RefCounted

const COLOR_CYAN := Color("59ffe0")
const COLOR_CYAN_DIM := Color("685893")
const COLOR_TEXT := Color("e1f7ff")
const COLOR_PANEL := Color("120c26f4")

static func decorate(b: Button) -> void:
	b.add_theme_color_override("font_color", COLOR_TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", COLOR_CYAN)
	b.add_theme_stylebox_override("normal", frame(Color("201739ed"), COLOR_CYAN_DIM))
	b.add_theme_stylebox_override("hover", frame(Color("4b3274"), COLOR_CYAN))
	b.add_theme_stylebox_override("pressed", frame(Color("382069"), COLOR_CYAN))
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = Color("fff4d8")
	focus.set_border_width_all(3)
	focus.set_expand_margin_all(4)
	b.add_theme_stylebox_override("focus",focus)
	b.add_child(preload("res://scripts/button_trim.gd").new())

static func frame(bg: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(2)
	style.border_width_bottom = 4
	style.set_corner_radius_all(0)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.58)
	style.shadow_size = 3
	style.shadow_offset = Vector2(3, 3)
	style.set_content_margin_all(12)
	return style

static func panel_style(panel: PanelContainer) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_PANEL
	style.border_color = Color("75639d")
	style.set_border_width_all(2)
	style.border_width_bottom = 4
	style.set_corner_radius_all(0)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
	style.shadow_size = 5
	style.shadow_offset = Vector2(4, 4)
	style.set_content_margin(SIDE_LEFT, 34)
	style.set_content_margin(SIDE_RIGHT, 34)
	style.set_content_margin(SIDE_TOP, 30)
	style.set_content_margin(SIDE_BOTTOM, 30)
	panel.add_theme_stylebox_override("panel", style)


static func badge(box: Control, texture: Texture2D, extent := 106) -> void:
	var image := TextureRect.new()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	image.texture = texture
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size = Vector2(extent,extent)
	image.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(image)

static func enter(control: Control, delay := 0.0, start_scale := .94) -> void:
	var previous: Tween = control.get_meta(&"entrance", null) if control.has_meta(&"entrance") else null
	if previous and previous.is_valid():
		previous.kill()
	var mixer := control.get_node_or_null("/root/SoundManager")
	if mixer and mixer.reduce_motion:
		control.scale = Vector2.ONE
		control.modulate.a = 1.0
		return
	control.pivot_offset_ratio = Vector2(.5,.5)
	control.scale = Vector2.ONE * start_scale
	control.modulate.a = 0.0
	var tw := control.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	control.set_meta(&"entrance", tw)
	tw.set_parallel()
	tw.tween_property(control,"modulate:a",1.0,.15).set_delay(delay)
	tw.tween_property(control,"scale",Vector2.ONE,.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(delay)

static func button(caption: String, action: Callable, extent: Vector2, px: int) -> Button:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size = extent
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size",px)
	decorate(b)
	b.pressed.connect(action)
	return b

static func hero_icon(second: bool) -> AtlasTexture:
	var portrait := AtlasTexture.new()
	portrait.atlas = preload("res://sprites/abyss/frames/hero2.png") if second else preload("res://sprites/abyss/frames/hero1.png")
	portrait.region = Rect2(0,0,64,64)
	return portrait
