extends SceneTree
## Convert the source atlases to the existing Godot frame layouts.
## godot --headless --script res://tools/pack_atlas.gd
const BASE = "res://sprites/abyss/"
const OUT = BASE + "frames/"
const CAST = ["portrait", "boss1", "boss2", "boss3", "igorik", "fastenemy", "eliteenemy", "shooting_enemy",
	"jumping_enemy", "bomber_enemy", "charger_enemy", "healer_enemy", "summoner_enemy", "chaotic_enemy", "spinner_enemy", "antivirus_enemy"]
const CHIP = ["resistor_enemy", "capacitor_enemy", "diode_enemy", "transistor_enemy", "cursor_enemy", "folder_enemy", "popup_enemy", "trojan_enemy",
	"loop_drive", "hive", "heart_pin", "mirror", "phoenix", "permafrost", "cyclone", "fault"]
const PROPS = ["rock_cyber", "rock_f2", "rock_f3", "spike_cyber", "chest", "open", "coin", "key", "portal", "heart", "terminal", "vendor", "overclock_enemy", "tube", "shrooms", "bat"]

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for sheet in ["cast", "chip", "props", "heroes"]:
		var atlas := Image.load_from_file(BASE + sheet + ".png")
		atlas.convert(Image.FORMAT_RGBA8)
		if sheet == "heroes":
			for skin in 2:
				var hero := Image.create(384, 320, false, Image.FORMAT_RGBA8)
				var rows := [[1,1,3,3], [0,1,2,2,3,0], [4,5,6,7], [5,6,6], [4,7]]
				for y in rows.size():
					for x in rows[y].size():
						var frame := tile(atlas, rows[y][x] + skin * 8, sheet)
						pack(hero, frame, 64, Vector2i(x,y), Vector2i(0, -2 if y==0 and x==2 else 0))
				hero.save_png(OUT + "hero%d.png" % (skin+1))
			continue
		var names: Array = {"cast":CAST, "chip":CHIP, "props":PROPS}[sheet]
		for i in names.size():
			var id := String(names[i])
			var frame := tile(atlas, i, sheet)
			var solid: bool = i < 4 and sheet == "props"
			var mob := id.begins_with("boss") or id.ends_with("enemy") or id == "igorik"
			var size := 128 if id.begins_with("boss") or solid else (32 if sheet == "chip" and i in range(8,12) else 64)
			var count := 6 if mob else (4 if solid else 1)
			var strip := Image.create(size*count, size, false, Image.FORMAT_RGBA8)
			for k in count:
				var lift := int([0,-2,-3,-2,0,1][k]) if mob else 0
				pack(strip,frame,size,Vector2i(k,0),Vector2i(0,lift))
			strip.save_png(OUT+id+".png")
	quit()

func tile(atlas: Image, index: int, sheet: String) -> Image:
	var x := index % 4
	var y := index / 4
	var xs := [0,313,624,940,1254]
	var ys := [0,312,622,932,1254]
	if sheet == "cast":
		ys = [0,312,605,922,1254]
		if y==3:
			xs = [0,325,624,940,1254]
	return atlas.get_region(Rect2i(xs[x],ys[y],xs[x+1]-xs[x],ys[y+1]-ys[y]))

func pack(dst: Image, src: Image, size: int, cell: Vector2i, offset: Vector2i) -> void:
	if src.get_width() != size:
		src.fix_alpha_edges()
		src.resize(size,size,Image.INTERPOLATE_LANCZOS)
	dst.blit_rect(src,Rect2i(Vector2i.ZERO,Vector2i(size,size)),cell*size+offset)

