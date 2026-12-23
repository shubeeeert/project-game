extends Node

## Самопроверка данных и сцен внутри готового PCK. Запуск с -- --audit-game.
const Hasher := preload("res://scripts/generation/serialization/graph_hasher.gd")
var failures := 0

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("Audit failed: " + label)

func _ready() -> void:
	var sound = get_node("/root/SoundManager")
	var rooms = get_node("/root/RoomManager")
	var graph = get_node("/root/MapGenerator")
	_check(sound.current_track == "menu", "menu music")
	_check(sound._streams.size() >= 27, "sound library")
	for id in sound._streams:
		_check(not sound._streams[id].is_empty() and sound._streams[id][0].get_length() > 0.0, id)
	print("AUDIT sfx=", sound._streams.size())
	for track in ["menu", "floor1", "floor2", "floor3", "boss1", "boss2", "boss3", "endless"]:
		var stream = load("res://audio/music/%s.ogg" % track)
		_check(stream is AudioStreamOggVorbis and stream.get_length() > 40.0, track)
	for id in SkillLibrary.ids():
		var skill := SkillLibrary.create(id)
		_check(skill != null and skill.icon != null, "icon " + String(id))
	for id in Items.ITEM_IDS:
		_check(ItemSprites._load_item_image(id) != null, "item " + id)
	rooms.next_seed = 777
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	await get_tree().scene_changed
	get_tree().current_scene.get_node("Player").health.invincible = true
	for f in [1, 2, 3, 4]:
		if f > 1:
			get_node("/root/GameManager").set_run_time(0.0)
			rooms.load_floor(f)
		var data: Dictionary = graph.floor_plan
		var metadata: Dictionary = data.get("metadata", {})
		var stats: Dictionary = graph.get_generation_summary()
		print("AUDIT floor=", f, " macro=", metadata.get("algorithm"), " shape=", metadata.get("shape_algorithm"),
			" interiors=", stats.ai_interiors, " enemy_scores=", stats.enemy_scores, " track=", sound.current_track,
			" hash=", Hasher.hash_hex(data))
		_check(stats.ai_structure and stats.ai_shape, "graph")
		_check(stats.ai_interiors > 0 and stats.enemy_scores > 0, "AI rooms")
		_check(graph.generation_status.begins_with("PASS"), "validator")
		_check(sound.current_track == ("floor%d" % f if f <= 3 else "endless"), "music")
		if f <= 3:
			rooms.load_room(graph.boss_room_position, "left")
			await get_tree().process_frame
			_check(sound.current_track == "boss%d" % f and rooms.current_room.active_enemies > 0, "boss %d" % f)
	print("AUDIT COMPLETE failures=", failures)
	get_tree().quit(0 if failures == 0 else 1)
