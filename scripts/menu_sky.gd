extends Control

# Два плана частиц в координатах экрана. Отдельный шейдер подсвечивает линии на обложке.
var _time := 0.0
var _drift := Vector2.ZERO
var _dust: Array[Vector4] = []
var _shader := ShaderMaterial.new()

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_shader.shader = preload("res://shaders/awakening.gdshader")
	get_parent().material = _shader
	var rng := RandomNumberGenerator.new()
	rng.seed = 61174
	for i in 106:
		_dust.append(Vector4(rng.randf(), rng.randf(), rng.randf_range(.15, 1.0), rng.randf()*TAU))
	var audio := get_node_or_null("/root/SoundManager")
	if audio:
		audio.motion_changed.connect(_motion)
		_motion(audio.reduce_motion)

func _motion(reduced: bool) -> void:
	_shader.set_shader_parameter("speed", 0.0 if reduced else 1.0)
	set_process(not reduced)

func _process(delta: float) -> void:
	_time += delta
	var target := (get_local_mouse_position() / size.max(Vector2.ONE) - Vector2(.5,.5)).limit_length(.7)
	_drift = _drift.lerp(target * 44.0, 1.0-exp(-delta*3.5))
	queue_redraw()

func _draw() -> void:
	for i in _dust.size():
		var d := _dust[i]
		var lift := fposmod(d.y - _time * .066 * d.z, 1.0)
		var pos := Vector2(d.x * size.x + sin(_time*d.z + d.w)*24, lift * size.y) + _drift*d.z
		var strength := sin(lift*PI) * (.58+.34*sin(_time*2.7 + d.w)) * smoothstep(.24,.56,d.x)
		var color := Color("71ffeb") if i%3 else Color("ff7ec6")
		var w := roundf(2.0+4.0*d.z)
		draw_rect(Rect2(pos.floor()-Vector2.ONE*w,Vector2.ONE*3*w),Color(color,strength*.17))
		draw_rect(Rect2(pos.floor(),Vector2.ONE*w),Color(color,strength))
		if i%6 == 1:
			draw_rect(Rect2(pos.floor()+Vector2(1,w),Vector2(w-2,14*d.z)), Color(color,strength*.47))
		elif strength > .74:
			draw_rect(Rect2(pos.floor()-Vector2(7,0), Vector2(w+14,w)),Color(color,strength*.52))
			draw_rect(Rect2(pos.floor()-Vector2(0,8), Vector2(w,w+16)),Color(color,strength*.52))

