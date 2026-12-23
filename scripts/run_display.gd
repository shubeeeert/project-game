extends Control

const BOSS_NAMES = ["БЛЁБ","РАСТВОР","МИКРОСХЕМА"]
const FLOORS = ["ПОДВАЛ", "МАТЕРИНСКАЯ ПЛАТА", "РАБОЧИЙ СТОЛ","БЕСКОНЕЧНОСТЬ"]
const MINT := Color("58f7da")
var player: Node2D
var boss: Node2D
var friend: Node2D
var font: Font
var refresh := 0.0
var _boss_trail := 1.0
var _last_room := 0
var _arrival := 0.0
var _evade_flash := 0.0
var _reloading := false
var _quiet := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = get_theme_default_font()
	var mixer := get_node_or_null("/root/SoundManager")
	if mixer:
		_quiet = mixer.reduce_motion
		mixer.motion_changed.connect(func(value): _quiet = value)

func _process(delta: float) -> void:
	if is_instance_valid(RoomManager.current_room):
		var id := RoomManager.current_room.get_instance_id()
		if _last_room != id:
			_last_room = id
			_arrival = 0.0
			boss = null
			_boss_trail = 1.0
			refresh = 0
	_arrival += delta
	_evade_flash = maxf(0,_evade_flash-delta)
	if is_instance_valid(player) and player.has_method("try_dodge"):
		if _reloading and player.dodge_left <= 0.0 and not _quiet:
			_evade_flash = .32
		_reloading = player.dodge_left > 0.0
	if is_instance_valid(boss) and boss.health:
		var ratio := float(boss.health.current_health) / maxi(1,boss.health.max_health)
		_boss_trail = maxf(ratio,_boss_trail - delta*.29)
	refresh -= delta
	if refresh <= 0.0:
		refresh = 0.15
		for unit in get_tree().get_nodes_in_group("player"):
			if unit.get("network_remote") == true:
				friend = unit
			else:
				player = unit
		if not is_instance_valid(boss) and is_instance_valid(RoomManager.current_room) and RoomManager.current_room.room_data.get("domain_type","") == "BOSS":
			for unit in get_tree().get_nodes_in_group("enemy"):
				if String(unit.scene_file_path).get_file().begins_with("Boss"):
					boss = unit
					break
	queue_redraw()

func centered(x: float, y: float, text: String, color: Color, px: int = 17) -> void:
	var start := Vector2(x - 440, y)
	draw_string_outline(font,start,text,HORIZONTAL_ALIGNMENT_CENTER,880,px,5,Color("0a0616"))
	draw_string(font,start,text,HORIZONTAL_ALIGNMENT_CENTER,880,px,color)

func meter(rect: Rect2, ratio: float, color: Color) -> void:
	draw_rect(rect.grow(3),Color("0a0719"))
	draw_rect(rect,Color("483759"))
	rect.size.x *= clampf(ratio,0,1)
	draw_rect(rect,color)
	draw_rect(Rect2(rect.position,Vector2(rect.size.x,2)),Color(1,1,1,0.42))

func _draw() -> void:
	if not is_instance_valid(player) or not player.has_method("try_dodge"):
		return
	var mid := size.x * 0.5
	var room = RoomManager.current_room
	if not is_instance_valid(room):
		return
	var index := clampi(GameManager.current_floor - 1,0,3)
	var start: bool = room.room_data.get("domain_type","") == "START"
	var ready: float = 1.0 - player.dodge_left / player.DODGE_DELAY
	var lower := size.y - 36
	centered(mid,lower,"ПРОБЕЛ   /   УКЛОНЕНИЕ",MINT if ready >= 1.0 else Color("af96d1"),15)
	for i in 12:
		meter(Rect2(mid-142+i*24,lower+11,20,6), ready * 12 - i,MINT.lerp(Color.WHITE,_evade_flash*3))
	if _evade_flash > 0:
		var x := 148 + (1.0-_evade_flash/.32)*46
		for side in [-1,1]:
			draw_rect(Rect2(mid+side*x,lower-2,5,20),Color(MINT,_evade_flash*3))
	if start:
		var lift := 0.0 if _quiet else 46.0 * exp(-_arrival*6)
		var heading := size.y*.29+lift
		var span: float = String(FLOORS[index]).length()*15.5 + 32
		for side in [-1,1]:
			var p := Vector2(mid+side*span,heading-11)
			draw_line(p,p+Vector2(side*74,0),Color("8062ac"),3)
			draw_rect(Rect2(p-Vector2.ONE*5,Vector2.ONE*10),MINT)
		centered(mid,heading,FLOORS[index],Color("f7e9fc"),31)
		centered(mid, heading+34, "Код карты   %d" % GameManager.run_seed,MINT,15)
		centered(mid, size.y*.73, "WASD   Ходьба       ЛКМ   Атака       TAB   Карта",Color("d4c9ff"),16)
	if is_instance_valid(boss) and boss.health and boss.health.current_health > 0:
		var ratio := float(boss.health.current_health)/maxi(1,boss.health.max_health)
		var bar_y := 55.0
		var name_x := mid - 348
		centered(name_x,bar_y+13,BOSS_NAMES[mini(2,index)],Color("ffb9c9"),18)
		meter(Rect2(mid-242,bar_y,484,14),_boss_trail,Color("ffbc6e"))
		var rage := ratio <= .5
		var dye := Color("fb397d") if not rage else Color("ff4242")
		draw_rect(Rect2(mid-242,bar_y,484*ratio,14),dye)
		draw_rect(Rect2(mid-242,bar_y,484*ratio,3),Color("ff9aba"))
		for i in range(1,10):
			draw_rect(Rect2(mid-243+i*48.4,bar_y,2,14),Color("34102b99"))
		draw_rect(Rect2(mid-2,bar_y-2,4,18),Color("ffeda0"))
		if ratio <= .5:
			centered(mid+344,bar_y+13,"ФАЗА II",Color("ffd976"),16)
	if is_instance_valid(friend) and friend.health:
		meter(Rect2(24,lower-109,192,9),float(friend.health.current_health)/maxi(1,friend.health.max_health),Color("ff7c91"))
		draw_string(font, Vector2(24,lower-120), "НАПАРНИК",HORIZONTAL_ALIGNMENT_LEFT,192,14,Color("ffadbf"))

