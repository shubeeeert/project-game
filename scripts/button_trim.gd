extends Control

var _button: Button
var _clock := 0.0
var _hot := false

func _ready() -> void:
	_button = get_parent()
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for event in [_button.mouse_entered, _button.mouse_exited, _button.focus_entered, _button.focus_exited, _button.visibility_changed]:
		event.connect(_refresh)
	var audio := get_node_or_null("/root/SoundManager")
	if audio:
		audio.motion_changed.connect(func(_value): _refresh())
	_refresh()

func _refresh() -> void:
	if not is_inside_tree() or not is_instance_valid(_button):
		return
	_hot = _button.is_visible_in_tree() and not _button.disabled and (_button.is_hovered() or _button.has_focus())
	var audio := get_node_or_null("/root/SoundManager")
	set_process(_hot and (not audio or not audio.reduce_motion))
	queue_redraw()

func _process(delta: float) -> void:
	_clock += delta
	queue_redraw()

func _draw() -> void:
	if _button.disabled:
		return
	var edge := Color("a691c7") if not _hot else Color("fff1a6")
	for side in [0,1]:
		var origin := Vector2(0,0) if side == 0 else size
		var sign_x := 1 if side == 0 else -1
		draw_rect(Rect2(origin, Vector2(15,3)*sign_x).abs(),edge)
		draw_rect(Rect2(origin, Vector2(3,10)*sign_x).abs(),edge)
		if _hot:
			var x := origin.x - sign_x * roundf(15 + sin(_clock*4.8)*4) - 3
			if size.y > 260:
				x = origin.x + sign_x*12-3
			var y := floorf(size.y*.5)
			for k in 5:
				draw_rect(Rect2(x - sign_x * abs(k-2)*3, y-10+4*k,6,4),edge)

