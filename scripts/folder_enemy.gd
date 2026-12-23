extends "res://scripts/enemy.gd"

## Этаж 3 («Рабочий стол») — Враг «Папка» (Архив-танк):
## Прочный бронированный враг с большим запасом HP.
## При уничтожении «распаковывается»: разбрасывает веер из 6 бумажных осколков
## и выпускает 2 быстрых подпроцесса в комнату.

const BulletScript = preload("res://scripts/enemy_bullet.gd")

const SHARD_COUNT: int = 6
const SHARD_SPEED: float = 235.0
const SHARD_DAMAGE: int = 9
const SHARD_COLOR: Color = Color(1.0, 0.88, 0.34, 1.0)
const UNZIP_SPAWN_COUNT: int = 2

var _unzipped: bool = false


func _ready() -> void:
	move_speed = 64.0
	contact_damage = 15
	gold_reward = 7
	super._ready()


func _die() -> void:
	if not _unzipped and not is_respawning:
		_unzipped = true
		_unzip_payload()
	super._die()


func _unzip_payload() -> void:
	preload("res://scripts/audio_event.gd").sfx(self, "explosion")
	var room := get_parent()
	if room == null:
		return
	var dmg: int = scaled_damage(SHARD_DAMAGE)
	for i in range(SHARD_COUNT):
		var ang: float = TAU * float(i) / float(SHARD_COUNT)
		var dir: Vector2 = Vector2(cos(ang), sin(ang))
		var bullet := BulletScript.new()
		bullet.setup(dir, SHARD_SPEED, dmg, SHARD_COLOR, 6.0)
		room.add_child(bullet)
		bullet.global_position = global_position + dir * 18.0
	if room is Node2D:
		SkillVisuals.shockwave(room as Node2D, global_position, SHARD_COLOR, 58.0)

	# Распаковываем 2 лёгких миньона, если комната поддерживает summon_enemy.
	if not is_in_group("summoned_minion") and room.has_method("summon_enemy") and room.has_method("world_to_grid") and room.has_method("is_valid_grid_pos"):
		var self_cell: Vector2i = room.world_to_grid((room as Node2D).to_local(global_position))
		var offsets: Array[Vector2i] = [
			Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
			Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1),
		]
		offsets.shuffle()
		var spawned: int = 0
		for off in offsets:
			if spawned >= UNZIP_SPAWN_COUNT:
				break
			var cell: Vector2i = self_cell + off
			if room.is_valid_grid_pos(cell):
				var minion = room.summon_enemy("fast", cell)
				if minion != null:
					minion.add_to_group("summoned_minion")
					spawned += 1


func _respawn() -> void:
	super._respawn()
	_unzipped = false
