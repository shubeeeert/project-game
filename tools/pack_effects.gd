extends SceneTree

## Second atlas pass. Rebuilds the runtime strips and shared UI textures in Godot.
const BASE := "res://sprites/abyss/"
const OUT := BASE + "frames/"
const LOOT := ["gamepad","sharpener","battery","iron_plate","interlude","fire","pill","hoof","vampire_fang","long_cable","overclock_paste","sodom_apple","electric_guitar","nunchaku","blood_chip","cryo_core"]
const GIFTS := ["surge_coil","lucky_horseshoe","critical_hit","quantum_heart","vampiric_crown","royal_chest","royal_open","scroll","fireball","fire_bind","ice_slash","ice_lance","wind_dash","tornado","earth_pulse","earth_wall"]
const OBJECTS := ["pit_cyber","pit_f2","pit_f3","spike_f2","spike_f3","capacitor_f2","bus_conduit_f2","firewall_f3","glitch_tile_f3"]
const EFFECTS := ["fireball_proj","fire_bind_rune","ice_lance_spear","earth_wall_pillar","tornado_vortex","wind_dash_gust","enemy_bullet_orb","boss_homing_orb","boss_laser_beam","boss_debris_chip","frost_star","slash_arc","summon_portal","healer_aura","death_poof","hit_spark"]
const SIZE := [64,64,64,64,64,64,48,48,64,48,64,64,64,64,64,64]
const COUNT := [4,4,4,4,6,4,4,4,4,4,5,5,6,4,6,4]
const TEAMS := [Color("56ffe1"),Color("beff6a"),Color("fd7bff")]
var sources := {}

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for id in ["relics","gifts","dungeon","spellcraft"]:
		var atlas := Image.load_from_file(BASE + id + ".png")
		atlas.convert(Image.FORMAT_RGBA8)
		sources[id] = atlas
	for i in 16:
		save(LOOT[i], icon(tile("relics",i),64))
		save(GIFTS[i], icon(tile("gifts",i),64))
		var height: int = 32 if i==8 else SIZE[i]
		strip(EFFECTS[i],tile("spellcraft",i),SIZE[i],height,COUNT[i])
	for i in OBJECTS.size():
		strip(OBJECTS[i],tile("dungeon",i+4),128,128,4)
	for i in 3:
		doors(i)
	strip("earth_pulse_quake",tile("gifts",14),64,64,5)
	strip("fire_explosion",tile("spellcraft",14),64,64,6)
	strip("fire_bubble_shield",tile("spellcraft",1),64,64,4)
	strip("pickup_glint",tile("spellcraft",15),32,32,4)
	save("lock",icon(tile("dungeon",3),48))
	save("elixir",icon(tile("dungeon",14),64))
	save("skull",icon(tile("dungeon",15),48))
	weapons()
	surface_maps()
	quit()

func save(id: String, data: Image) -> void:
	data.fix_alpha_edges()
	if data.save_png(OUT + id + ".png") != OK:
		push_error(id)

func tile(sheet: String, i: int) -> Image:
	var atlas: Image = sources[sheet]
	var x := i%4
	var y := i/4
	var xs := [0,314,627,941,atlas.get_width()]
	var ys := [0,314,627,941,atlas.get_height()]
	if sheet == "spellcraft":
		xs = [0,314,625,941,atlas.get_width()]
		ys = [0,311,622,930,atlas.get_height()]
		if y==2:
			xs[1] = 320
	if sheet == "gifts":
		xs = [0,322,621,932,atlas.get_width()]
		ys = [0,311,617,936,atlas.get_height()]
	var frame := atlas.get_region(Rect2i(xs[x],ys[y],xs[x+1]-xs[x],ys[y+1]-ys[y]))
	# Trim isolated alpha noise, retaining translucent highlights.
	for py in frame.get_height():
		for px in frame.get_width():
			if frame.get_pixel(px,py).a < 0.19:
				frame.set_pixel(px,py,Color.TRANSPARENT)
	return frame.get_region(frame.get_used_rect())

func blank(w: int,h: int) -> Image:
	return Image.create(w,h,false,Image.FORMAT_RGBA8)

func icon(src: Image, size: int) -> Image:
	var result := blank(size,size)
	paste(result,src,Rect2i(1,1,size-2,size-2))
	return result

func paste(dst: Image, src: Image, rect: Rect2i, keep := true) -> void:
	var local := src.duplicate() as Image
	var size := rect.size
	if keep:
		var ratio := minf(float(size.x)/src.get_width(),float(size.y)/src.get_height())
		size = Vector2i((Vector2(src.get_size()) * ratio).round())
	local.fix_alpha_edges()
	local.resize(size.x,size.y,Image.INTERPOLATE_LANCZOS)
	dst.blend_rect(local,Rect2i(Vector2i.ZERO,size),rect.position+(rect.size-size)/2)

func strip(id: String, src: Image, w: int,h: int,n: int) -> void:
	var dst := blank(w*n,h)
	var burst := id in ["hit_spark","fire_explosion","earth_pulse_quake","death_poof","frost_star","pickup_glint","slash_arc","wind_dash_gust"]
	var obstacle := id in OBJECTS
	for i in n:
		var u := float(i)/n
		var wave := sin(TAU*u)
		var unit := blank(w,h)
		var ratio := 0.93+0.065*wave
		if burst:
			ratio = 0.35+0.65*sin(PI*0.52*float(i)/(n-1))
		elif obstacle or id == "earth_wall_pillar":
			ratio = 1.0
		var width := roundi(w*ratio)
		var height := roundi(h*ratio)
		paste(unit,src,Rect2i((w-width)/2,(h-height)/2,width,height),id != "boss_laser_beam")
		for y in h:
			for x in w:
				var pix := unit.get_pixel(x,y)
				if pix.a<=0.01:
					continue
				var nx := float(x)/w
				var ny := float(y)/h
				var dist := Vector2(nx-0.5,ny-0.5).length()
				var flash := smoothstep(0.10,0.01,absf(nx+ny*0.4-u*1.7))
				var lum := pix.get_luminance()
				if obstacle or id == "earth_wall_pillar":
					pix = pix.lightened(flash * lum * 0.42)
				elif burst:
					pix = pix.lightened(maxf(0,0.55-u)*0.7)
					pix.a *= minf(1.0,(1.0-u)*2.0)
					if id == "slash_arc" and ny>u*1.45+0.28:
						continue
					if id == "death_poof" or id=="hit_spark" or id=="pickup_glint" or id=="slash_arc":
						pix = Color(1.0,0.8+lum*0.2,0.66+lum*0.34,pix.a*(lum*0.65+0.35))
				elif id=="fire_bubble_shield":
					pix.a *= smoothstep(0.22,0.4,dist)*0.9
				else:
					pix = pix.lightened(flash*0.45)
				var warp := 0
				if id in ["tornado_vortex","boss_homing_orb","firewall_f3","glitch_tile_f3"]:
					warp = roundi(1.5*sin(ny*14+TAU*u))
				if x+warp>=0 and x+warp<w:
					dst.set_pixel(i*w+x+warp,y,pix)
	save(id,dst)

func doors(index: int) -> void:
	var source := tile("dungeon",index)
	var strip_image := blank(192,48)
	for frame in 3:
		var ox := frame*64
		var unit := blank(64,48)
		paste(unit,source,Rect2i(1,0,62,47),false)
		if frame==0:
			# Passable opening, light spilling from both jambs.
			unit.fill_rect(Rect2i(12,14,40,34),Color("0a0719"))
			for x in [12,49]:
				unit.fill_rect(Rect2i(x,15,3,33),TEAMS[index])
			unit.fill_rect(Rect2i(13,13,38,3),TEAMS[index])
			for i in 12:
				unit.fill_rect(Rect2i(20+i,30-i/2,2,3),TEAMS[index])
				unit.fill_rect(Rect2i(42-i,30-i/2,2,3),TEAMS[index])
		elif frame==2:
			paste(unit,tile("dungeon",3),Rect2i(16,12,32,34))
		else:
			unit.fill_rect(Rect2i(15,26,34,8),Color("30122d"))
			unit.fill_rect(Rect2i(17,28,30,4),Color("ff385b"))
		strip_image.blit_rect(unit,Rect2i(0,0,64,48),Vector2i(ox,0))
	save("cyber_door_f%d" % (index+1),strip_image)
	var wall := blank(512,16)
	wall.fill(Color("1d1735"))
	for x in 8:
		wall.fill_rect(Rect2i(x*64+1,2,62,9),Color("373050"))
		wall.fill_rect(Rect2i(x*64+12,6,40,3),TEAMS[index])
	save(["cyber_wall","cyber_wall_f2","cyber_wall_f3"][index],wall)

func weapons() -> void:
	var sword := blank(18,44)
	var blade := tile("dungeon",13)
	blade.rotate_90(CLOCKWISE)
	paste(sword,blade,Rect2i(0,0,18,44),false)
	save("Sword",sword)
	var axe := blank(24,44)
	var colors := [Color("0c0922"),Color("4e2441"),Color("ad4661"),Color("ff7151"),Color("ffdb91"),Color.WHITE]
	axe.fill_rect(Rect2i(9,0,6,44),colors[0])
	axe.fill_rect(Rect2i(10,1,4,42),colors[1])
	axe.fill_rect(Rect2i(11,2,2,39),colors[3])
	for y in range(3,28,4):
		axe.fill_rect(Rect2i(9,y,6,2),colors[2])
		axe.set_pixel(10,y,colors[4])
	for x in 12:
		var cut := mini(6,x)
		for y in range(21+cut,43-cut):
			var edge := mini(x,mini(y-21-cut,42-cut-y))
			var c := mini(4,edge)
			if y<30:
				c = mini(2,c)
			if x<=2 and edge>0:
				c = 5-x/2
			for dx in [x,23-x]:
				axe.set_pixel(dx,y,colors[c])
	for y in range(-4,5):
		for x in range(-4,5):
			var d := absi(x)+absi(y)
			if d<5:
				axe.set_pixel(12+x,31+y,colors[5-d])
	save("Axe",axe)

func surface_maps() -> void:
	for id in ["shadow","entity_glow","burst_ring"]:
		var size := Vector2i(128,64) if id=="shadow" else Vector2i(128,128)
		var count := 5 if id=="burst_ring" else 1
		if count==5:
			size=Vector2i(64,64)
		var img := blank(size.x*count,size.y)
		for k in count:
			for y in size.y:
				for x in size.x:
					var v := Vector2((x+0.5)/size.x,(y+0.5)/size.y)*2-Vector2.ONE
					var a := pow(maxf(0.0,1.0-v.length_squared()),4.0)
					if id=="shadow":
						a = 1.0-smoothstep(0.45,0.94,v.length())
					if count==5:
						var r := 0.31+0.157*k
						var d := absf(v.length()-r)
						a = (1.0-smoothstep(0.01,0.07,d))*(1.0-k*0.16)
						if cos(v.angle()*12.0+float(k))>0.72:
							a *= 0.35
					img.set_pixel(k*size.x+x,y,Color(1,1,1,a))
		save(id,img)

