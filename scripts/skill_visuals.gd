class_name SkillVisuals
extends RefCounted

## Временные 32-битные пиксельные VFX навыков, ударов, взрывов, порталов и смертей.
## Все эффекты живут в комнате и сами удаляются после завершения анимации.

const TEX_HIT_SPARK: Texture2D = preload("res://sprites/abyss/frames/hit_spark.png")
const TEX_BURST_RING: Texture2D = preload("res://sprites/abyss/frames/burst_ring.png")
const TEX_SLASH_ARC: Texture2D = preload("res://sprites/abyss/frames/slash_arc.png")
const TEX_DEATH_POOF: Texture2D = preload("res://sprites/abyss/frames/death_poof.png")
const TEX_PICKUP_GLINT: Texture2D = preload("res://sprites/abyss/frames/pickup_glint.png")
const TEX_FIRE_EXPLOSION: Texture2D = preload("res://sprites/abyss/frames/fire_explosion.png")
const TEX_FIRE_BIND_RUNE: Texture2D = preload("res://sprites/abyss/frames/fire_bind_rune.png")
const TEX_EARTH_QUAKE: Texture2D = preload("res://sprites/abyss/frames/earth_pulse_quake.png")
const TEX_WIND_GUST: Texture2D = preload("res://sprites/abyss/frames/wind_dash_gust.png")
const TEX_HEALER_AURA: Texture2D = preload("res://sprites/abyss/frames/healer_aura.png")
const TEX_SUMMON_PORTAL: Texture2D = preload("res://sprites/abyss/frames/summon_portal.png")


static var _sheets: Dictionary = {}
static var _additive: CanvasItemMaterial
static var _cosmetic := RandomNumberGenerator.new()

static func _light() -> CanvasItemMaterial:
	if _additive == null:
		_additive = CanvasItemMaterial.new()
		_additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _additive

static func _animation(tex: Texture2D, frames: int) -> SpriteFrames:
	if _sheets.has(tex):
		return _sheets[tex]
	var strip := SpriteFrames.new()
	strip.set_animation_loop(&"default",false)
	strip.set_animation_speed(&"default",frames)
	var extent := Vector2(tex.get_width()/frames,tex.get_height())
	for i in frames:
		var region := AtlasTexture.new()
		region.atlas = tex
		region.region = Rect2(Vector2(i*extent.x,0),extent)
		strip.add_frame(&"default",region)
	_sheets[tex] = strip
	return strip

static func camera_shake(node: Node, strength: float, duration: float) -> void:
	if node == null or node.get_tree() == null:
		return
	var cam := node.get_tree().get_first_node_in_group("game_camera")
	if cam != null and cam.has_method("shake"):
		cam.shake(strength, duration)


static func _spawn_sheet_fx(parent: Node2D, center: Vector2, tex: Texture2D,
		frames: int, color: Color, target_diameter: float, duration: float,
		angle: float = 0.0, additive: bool = true, z: int = 22) -> void:
	if parent == null or parent.get_tree() == null or tex == null or frames <= 0:
		return
	var sp := AnimatedSprite2D.new()
	sp.name = "PixelVFX"
	sp.sprite_frames = _animation(tex,frames)
	sp.speed_scale = 1.0/maxf(duration,.025*frames)
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sp.modulate = color
	sp.rotation = angle
	sp.z_index = z
	if additive:
		sp.material = _light()
	var frame_w := maxf(1.0, tex.get_size().x / float(frames))
	var s := maxf(0.45, target_diameter / frame_w)
	sp.scale = Vector2(s, s)
	parent.add_child(sp)
	sp.global_position = center

	sp.animation_finished.connect(sp.queue_free,CONNECT_ONE_SHOT)
	sp.play()


static func _spawn_pixel_bits(parent: Node2D, center: Vector2, color: Color,
		count: int, spread: float, duration: float = 0.32, additive: bool = true) -> void:
	if parent == null or parent.get_tree() == null or count <= 0:
		return
	var burst_node := preload("res://scripts/pixel_burst.gd").new()
	burst_node.z_index = 21
	if additive:
		burst_node.material = _light()
	burst_node.launch(count,spread,color,duration,_cosmetic)
	parent.add_child(burst_node)
	burst_node.global_position = center


static func ring(parent: Node2D, center: Vector2, color: Color,
		radius: float, duration: float = 0.4, width: float = 4.0) -> void:
	if parent == null or parent.get_tree() == null or radius <= 0.0:
		return
	_spawn_sheet_fx(parent, center, TEX_BURST_RING, 5, color, radius * 2.15, duration, _cosmetic.randf() * TAU, true)
	var line := Line2D.new()
	line.name = "SkillRing"
	line.width = width
	line.default_color = Color(color.r, color.g, color.b, color.a * 0.65)
	line.z_index = 20
	line.material = _light()
	var sides: int = clampi(int(radius * 0.4), 10, 24)
	for i in range(sides + 1):
		var angle := TAU * float(i) / float(sides)
		line.add_point(Vector2(cos(angle), sin(angle)) * radius)
	parent.add_child(line)
	line.global_position = center
	line.scale = Vector2(0.22, 0.22)
	var tween := line.create_tween()
	tween.set_parallel(true)
	tween.tween_property(line, "scale", Vector2.ONE, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(line, "modulate:a", 0.0, duration)
	tween.chain().tween_callback(line.queue_free)


static func burst(parent: Node2D, center: Vector2, color: Color,
		radius: float, duration: float = 0.25) -> void:
	_spawn_sheet_fx(parent, center, TEX_HIT_SPARK, 4, color, maxf(36.0, radius * 2.2), duration, _cosmetic.randf() * TAU, true)
	_spawn_pixel_bits(parent, center, color, 6, maxf(18.0, radius * 1.15), duration + 0.08)


static func slash(parent: Node2D, center: Vector2, direction: Vector2,
		reach: float, color: Color, _arc: float = PI * 0.75,
		duration: float = 0.35) -> void:
	if parent == null or parent.get_tree() == null or reach <= 0.0:
		return
	var dir := direction if direction != Vector2.ZERO else Vector2.RIGHT
	var base_angle := dir.angle()
	_spawn_sheet_fx(parent, center + dir.normalized() * (reach * 0.25),
		TEX_SLASH_ARC, 5, color, reach * 2.15, maxf(0.22, duration * 0.8), base_angle, true)
	_spawn_pixel_bits(parent, center + dir.normalized() * (reach * 0.65), color, 8, reach * 0.48, 0.28)


static func trail(parent: Node2D, center: Vector2, color: Color) -> void:
	_spawn_sheet_fx(parent, center, TEX_BURST_RING, 5, Color(color.r, color.g, color.b, 0.8), 34.0, 0.22, _cosmetic.randf() * TAU, true)
	_spawn_pixel_bits(parent, center, color, 2, 16.0, 0.22)


static func shockwave(parent: Node2D, center: Vector2, color: Color,
		radius: float) -> void:
	ring(parent, center, color, radius, 0.48, 7.0)
	_spawn_sheet_fx(parent, center, TEX_BURST_RING, 5, color.lightened(0.35), radius * 1.45, 0.34, 0.0, true)
	_spawn_pixel_bits(parent, center, color, 12, radius * 0.9, 0.42)


static func fire_explosion(parent: Node2D, center: Vector2, radius: float, aura: bool = false) -> void:
	if parent == null or parent.get_tree() == null:
		return
	_spawn_sheet_fx(parent, center, TEX_FIRE_EXPLOSION, 6, Color(1,1,1,0.64) if aura else Color.WHITE, maxf(84.0, radius * 2.15), 0.40, _cosmetic.randf() * TAU, false, -1 if aura else 23)
	_spawn_sheet_fx(parent, center, TEX_BURST_RING, 5, Color(1.0, 0.62, 0.18, 0.9), radius * 2.1, 0.34, 0.0, true, 22)
	_spawn_pixel_bits(parent, center, Color(1.0, 0.56, 0.16, 1.0), 14, radius * 1.05, 0.42)
	camera_shake(parent, 1.8 if aura else clampf(radius * 0.075, 4.0, 11.0), 0.18)


static func fire_bind_sigil(parent: Node2D, center: Vector2, radius: float, duration: float = 0.65) -> void:
	if parent == null or parent.get_tree() == null:
		return
	_spawn_sheet_fx(parent, center, TEX_FIRE_BIND_RUNE, 4, Color.WHITE, maxf(56.0, radius * 2.0), duration, 0.0, true, 12)
	_spawn_pixel_bits(parent, center, Color(1.0, 0.48, 0.14, 1.0), 10, radius * 0.85, 0.38)


static func earth_quake(parent: Node2D, center: Vector2, radius: float) -> void:
	if parent == null or parent.get_tree() == null:
		return
	_spawn_sheet_fx(parent, center, TEX_EARTH_QUAKE, 5, Color.WHITE, maxf(96.0, radius * 2.1), 0.44, _cosmetic.randf() * TAU, false, 14)
	_spawn_sheet_fx(parent, center, TEX_BURST_RING, 5, Color(0.95, 0.72, 0.35, 0.85), radius * 2.05, 0.38, 0.0, true, 15)
	_spawn_pixel_bits(parent, center, Color(0.86, 0.60, 0.30, 1.0), 16, radius * 0.95, 0.44, false)
	camera_shake(parent, clampf(radius * 0.08, 6.0, 12.0), 0.26)


static func wind_gust(parent: Node2D, center: Vector2, direction: Vector2, scale_px: float = 78.0) -> void:
	if parent == null or parent.get_tree() == null:
		return
	var dir := direction if direction != Vector2.ZERO else Vector2.RIGHT
	_spawn_sheet_fx(parent, center, TEX_WIND_GUST, 4, Color.WHITE, scale_px, 0.24, dir.angle(), true, 22)
	_spawn_pixel_bits(parent, center, Color(0.45, 1.0, 0.75, 1.0), 6, scale_px * 0.55, 0.24)


static func heal_pulse(parent: Node2D, center: Vector2, amount: int = 0) -> void:
	if parent == null or parent.get_tree() == null:
		return
	_spawn_sheet_fx(parent, center, TEX_HEALER_AURA, 4, Color.WHITE, 78.0, 0.42, 0.0, true, 22)
	if amount > 0:
		damage_popup(parent, center, amount, false, Color(0.38, 1.0, 0.62, 1.0), "+%d")


static func summon_vortex(parent: Node2D, center: Vector2) -> void:
	if parent == null or parent.get_tree() == null:
		return
	_spawn_sheet_fx(parent, center, TEX_SUMMON_PORTAL, 6, Color.WHITE, 82.0, 0.52, 0.0, false, 12)
	_spawn_pixel_bits(parent, center, Color(0.84, 0.42, 1.0, 1.0), 8, 40.0, 0.36)


static func dash_afterimage(parent: Node2D, source_anim: AnimatedSprite2D,
		world_pos: Vector2, tint: Color) -> void:
	if parent == null or parent.get_tree() == null or source_anim == null or source_anim.sprite_frames == null:
		return
	var tex := source_anim.sprite_frames.get_frame_texture(source_anim.animation, source_anim.frame)
	if tex == null:
		return
	var ghost := Sprite2D.new()
	ghost.texture = tex
	ghost.flip_h = source_anim.flip_h
	ghost.scale = source_anim.scale
	ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ghost.modulate = Color(tint.r, tint.g, tint.b, 0.55)
	ghost.z_index = 4
	ghost.material = _light()
	parent.add_child(ghost)
	ghost.global_position = world_pos
	var tw := ghost.create_tween()
	tw.tween_property(ghost, "modulate:a", 0.0, 0.22)
	tw.tween_callback(ghost.queue_free)


static func hit_spark(parent: Node2D, center: Vector2,
		color: Color = Color(1.0, 0.92, 0.48, 1.0), scale_px: float = 48.0) -> void:
	_spawn_sheet_fx(parent, center, TEX_HIT_SPARK, 4, color, scale_px, 0.20, _cosmetic.randf() * TAU, true)
	_spawn_pixel_bits(parent, center, color, 5, scale_px * 0.55, 0.24)


static func death_poof(parent: Node2D, center: Vector2,
		color: Color = Color(1.0, 0.45, 0.55, 1.0), scale_px: float = 76.0) -> void:
	_spawn_sheet_fx(parent, center, TEX_DEATH_POOF, 6, color, scale_px, 0.34, _cosmetic.randf() * TAU, false)
	_spawn_pixel_bits(parent, center, color.lightened(0.25), 10, scale_px * 0.72, 0.38)


static func pickup_glint(parent: Node2D, center: Vector2,
		color: Color = Color(1.0, 0.92, 0.42, 1.0)) -> void:
	_spawn_sheet_fx(parent, center, TEX_PICKUP_GLINT, 4, color, 38.0, 0.28, 0.0, true)


static func damage_popup(parent: Node2D, center: Vector2, amount: int,
		is_crit: bool = false, color: Color = Color(1.0, 0.96, 0.88, 1.0),
		fmt: String = "%d") -> void:
	if parent == null or parent.get_tree() == null or amount <= 0:
		return
	var lbl := Label.new()
	lbl.name = "DamagePopup"
	lbl.text = ("%d!" % amount) if is_crit else (fmt % amount)
	lbl.z_index = 30
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 18 if is_crit else 13)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.24, 1.0) if is_crit else color)
	lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.08, 1.0))
	lbl.add_theme_constant_override("outline_size", 4)
	parent.add_child(lbl)
	lbl.global_position = center + Vector2(_cosmetic.randf_range(-14.0, 14.0), -26.0)
	var tw := lbl.create_tween().set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y - (34.0 if is_crit else 24.0), 0.45) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.45).set_delay(0.12)
	tw.chain().tween_callback(lbl.queue_free)
