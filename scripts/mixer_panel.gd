extends RefCounted

# Одинаковое управление громкостью в меню и в паузе.
static func populate(box: VBoxContainer, mixer: Node) -> void:
	if not mixer:
		return
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation",16)
	grid.add_theme_constant_override("v_separation",15)
	box.add_child(grid)
	for channel in mixer.VOLUME_CHANNELS:
		var id := String(channel.id)
		var caption := Label.new()
		caption.text = String(channel.label).get_slice(" (",0)
		caption.add_theme_font_size_override("font_size",15)
		grid.add_child(caption)
		var slider := HSlider.new()
		slider.name = id.capitalize()
		slider.max_value = 1.0
		slider.step = .01
		slider.value = mixer.get_volume(id)
		slider.custom_minimum_size = Vector2(190,32)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.tick_count = 11
		grid.add_child(slider)
		var value := Label.new()
		value.add_theme_font_size_override("font_size",16)
		value.add_theme_color_override("font_color",Color("69ffe0"))
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.custom_minimum_size.x = 68
		value.text = "%d%%" % roundi(slider.value * 100)
		grid.add_child(value)
		slider.value_changed.connect(func(v: float):
			value.text = "%d%%" % roundi(v * 100)
			mixer.preview_volume(id, v))
	var fs := _check(box,"Полный экран",DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)
	fs.visibility_changed.connect(func():
		if fs.is_visible_in_tree():
			fs.set_pressed_no_signal(DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN))
	fs.toggled.connect(func(enabled: bool):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if enabled else DisplayServer.WINDOW_MODE_WINDOWED))
	var motion := _check(box,"Меньше анимации",mixer.reduce_motion)
	motion.toggled.connect(mixer.set_reduced_motion)

static func _check(box: VBoxContainer, caption: String, on: bool) -> CheckBox:
	var flag := CheckBox.new()
	flag.text = caption
	flag.button_pressed = on
	flag.add_theme_font_size_override("font_size",17)
	flag.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(flag)
	return flag

