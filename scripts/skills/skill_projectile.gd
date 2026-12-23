extends Area2D
class_name SkillProjectile

## Снаряд «Огненный шар»: анимированный 32-битный спрайт с хвостом искр.
## Летит до врага/стены и взрывается с пиксельным взрывом по площади.

const TEX_FIREBALL: Texture2D = preload("res://sprites/abyss/frames/fireball_proj.png")

var user: Node2D = null
var direction: Vector2 = Vector2.RIGHT
var damage: int = 0
var elements: Array = []
var blast_radius: float = 64.0
var speed: float = 410.0
var max_distance: float = 544.0

var _traveled: float = 0.0
var _exploded: bool = false
var _hit_enemies: Dictionary = {}
var _direct_hit_enemy: Node2D = null
var _color: Color = Color.WHITE
var _sprite: Sprite2D = null
var _anim_time: float = 0.0
var _trail_timer: float = 0.0


func setup(projectile_user: Node2D, dir: Vector2, amount: int,
		projectile_elements: Array, radius: float) -> void:
	user = projectile_user
	direction = dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
	damage = amount
	elements = projectile_elements.duplicate()
	blast_radius = radius
	_color = Elements.blend(elements)

	# Маска: hurtbox врагов (2), камни (16), стены и границы комнаты (128).
	collision_layer = 0
	collision_mask = ProjectileWallRule.with_walls(2 | 16)
	monitoring = true
	monitorable = false
	z_index = 15

	var shape := CircleShape2D.new()
	shape.radius = 13.0
	var collision := CollisionShape2D.new()
	collision.name = "CollisionShape2D"
	collision.shape = shape
	add_child(collision)

	_sprite = Sprite2D.new()
	_sprite.name = "FireballSprite"
	_sprite.texture = TEX_FIREBALL
	_sprite.hframes = 4
	_sprite.vframes = 1
	_sprite.frame = 0
	_sprite.rotation = direction.angle()
	_sprite.scale = Vector2(1.05, 1.05)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_sprite)

	# Неоновое свечение под снарядом
	var glow := Sprite2D.new()
	glow.texture = EntityVisuals.GLOW_TEXTURE
	glow.scale = Vector2(0.55, 0.55)
	glow.modulate = Color(_color.r, _color.g, _color.b, 0.45)
	glow.z_index = -1
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = mat
	add_child(glow)

	if not area_entered.is_connected(_on_area_entered):
		area_entered.connect(_on_area_entered)
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	if _exploded:
		return
	var step := speed * delta
	global_position += direction * step
	_traveled += step

	_anim_time += delta
	if _sprite != null:
		_sprite.frame = int(_anim_time * 14.0) % 4

	_trail_timer -= delta
	if _trail_timer <= 0.0:
		_trail_timer = 0.045
		var parent := get_parent()
		if parent is Node2D:
			SkillVisuals._spawn_pixel_bits(parent as Node2D, global_position - direction * 12.0, _color, 2, 12.0, 0.18)

	if _traveled >= max_distance:
		_explode()


func _on_area_entered(area: Area2D) -> void:
	if _exploded or not (area is HurtboxComponent):
		return
	var owner_node := area.get_owner()
	if owner_node != null and owner_node.is_in_group("enemy"):
		_direct_hit_enemy = owner_node as Node2D
		_explode()


func _on_body_entered(body: Node2D) -> void:
	if _exploded:
		return
	if ProjectileWallRule.is_room_wall(body):
		_explode()
		return
	_explode()


func _explode() -> void:
	if _exploded:
		return
	_exploded = true
	var parent := get_parent()
	var center := global_position
	if parent != null and parent.get_tree() != null:
		if Elements.has(elements, Elements.FIRE):
			SkillVisuals.fire_explosion(parent as Node2D, center, blast_radius)
		else:
			SkillVisuals.ring(parent as Node2D, center, _color, blast_radius, 0.42, 6.0)
			SkillVisuals.camera_shake(parent, 5.0, 0.18)

		# Прямое попадание всегда засчитывается (важно для крупных боссов)
		if is_instance_valid(_direct_hit_enemy):
			_hit_enemies[_direct_hit_enemy] = true

		var tree := parent.get_tree()
		for enemy in tree.get_nodes_in_group("enemy"):
			if not is_instance_valid(enemy) or not (enemy is Node2D):
				continue
			if enemy.get("is_respawning") == true:
				continue
			var health = enemy.get("health")
			if health != null and health.has_method("is_dead") and health.is_dead():
				continue
			if (enemy as Node2D).global_position.distance_to(center) <= blast_radius + 14.0:
				_hit_enemies[enemy] = true
		var targets: Array = _hit_enemies.keys()
		for enemy in targets:
			if is_instance_valid(enemy):
				ElementalReactions.apply_attack(enemy as Node2D, elements, damage, targets, user)
	queue_free()
