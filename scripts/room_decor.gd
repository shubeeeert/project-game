extends Node2D
# Decorative geometry has no collision layer. Only the AI room grid defines walkable space.
const THEME = [Color("56ebeb"),Color("92fa95"),Color("ee84f9")]
const DETAILS = [preload("res://sprites/abyss/frames/shrooms.png"),preload("res://sprites/abyss/frames/terminal.png"),preload("res://sprites/abyss/frames/tube.png")]
var theme := 0
var role := ""
var extent := Vector2.ZERO
var tint: Color
var shaped := false

func setup(room, index: int) -> void:
	theme = index - 1
	extent = Vector2(room.room_width, room.room_height)
	shaped = room.shape_mode
	role = room.room_data.get("domain_type", "")
	tint = Color("ff5082") if role=="BOSS" else THEME[theme]
	z_index = -15
	room.add_child(self)
	var dust := CPUParticles2D.new()
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	dust.emission_rect_extents = extent * 0.47
	dust.direction = Vector2.UP
	dust.initial_velocity_min = 6.0
	dust.initial_velocity_max = 18.0
	dust.gravity = Vector2.ZERO
	dust.amount = 38
	dust.lifetime = 4.0
	dust.preprocess = 3.0
	dust.scale_amount_min = 1.0
	dust.scale_amount_max = 3.0
	dust.color = Color(tint,0.42)
	add_child(dust)

func _draw() -> void:
	if not shaped:
		for corner in [Vector2(-1,-1),Vector2(-1,1),Vector2(1,-1),Vector2(1,1)]:
			var p: Vector2 = corner * (extent * 0.5 - Vector2(30,27))
			draw_texture_rect(DETAILS[theme],Rect2(p-Vector2(24,24),Vector2(48,48)),false,Color(0.7,0.72,0.83,.73))
			draw_texture_rect(preload("res://sprites/abyss/frames/entity_glow.png"),Rect2(p-Vector2(68,68),Vector2(136,136)),false, Color(tint,.16))
	if get_parent().room_data.get("rest", false):
		var jade := Color("71ffb4")
		draw_arc(Vector2.ZERO,62,0,TAU,32,Color(jade,0.65),3)
		draw_rect(Rect2(-28,-7,56,14),jade)
		draw_rect(Rect2(-7,-28,14,56),jade)
		return
	if role not in ["START", "BOSS","TREASURE"]:
		return
	var radius := 108.0 if role=="START" else 156.0
	for i in 12:
		var a := i*TAU/12
		draw_arc(Vector2.ZERO,radius,a+.036,a+.46,10,Color(tint,.25),2.0)
		draw_arc(Vector2.ZERO,radius-9,a+.08,a+.41,8,Color(tint,.14),4)
		var p := Vector2.from_angle(a)*radius
		draw_rect(Rect2(p-Vector2(3,3),Vector2(6,6)),Color(tint,.46))
	for i in 4:
		var angle := PI*.5*i
		var point := Vector2.from_angle(angle)*radius*.76
		draw_line(point,point.rotated(PI*.5),Color(tint,.2),3.0)
		draw_arc(point,7,0,TAU,8,Color(tint,.45),2)

