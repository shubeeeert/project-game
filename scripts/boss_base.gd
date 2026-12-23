extends "res://scripts/enemy.gd"

## Границы общей арены. Все боссы занимают квадрат 2×2 клетки.
const CELL := RoomGrid.CELL_SIZE
const FOOTPRINT_CELLS := 2
const FOOTPRINT_SIZE := CELL * FOOTPRINT_CELLS

func _room() -> Node2D:
	return get_parent() as Node2D

func _clamp_to_room(global_pos: Vector2) -> Vector2:
	var room := _room()
	if not room:
		return global_pos
	return room.to_global(_clamp_boss_center_local(room.to_local(global_pos)))

func _clamp_boss_center_local(local_pos: Vector2) -> Vector2:
	const HALF := Vector2(RoomGrid.ROOM_WIDTH,RoomGrid.ROOM_HEIGHT) * .5
	const LIMIT := HALF - Vector2.ONE*(RoomGrid.WALL_THICKNESS + FOOTPRINT_SIZE*.5)
	return local_pos.clamp(-LIMIT,LIMIT)

# Прицел в координатах комнаты. Отдельный индикатор остаётся на земле даже в полёте.
var _remote_cue: Variant = null

func _read_cue(cue: Variant) -> void:
	_remote_cue = cue
	queue_redraw()

func _draw() -> void:
	var cue: Variant = _remote_cue if network_mirror else network_cue()
	if not cue is Vector3 or is_respawning:
		return
	var target := to_local(Vector2(cue.x,cue.y))
	var radius: float = cue.z
	var tint := Color("ff596e")
	if radius < 0:
		draw_dashed_line(Vector2.ZERO,target,Color(tint,.9),4,14)
		return
	draw_circle(target,radius,Color(tint,.13))
	draw_arc(target,radius,0,TAU,48,Color("ff8769"),3)
	for i in 4:
		var dir := Vector2.from_angle(i * PI/2)
		draw_line(target+dir*(radius-12),target+dir*(radius+6),Color("ffdfaa"),5)
