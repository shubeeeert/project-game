extends Node

## Централизованный менеджер звуковых эффектов.
## Использует пул из 16 AudioStreamPlayer с лёгкой вариацией высоты тона и
## защитой от клиппинга при массовых одновременных попаданиях.

signal motion_changed(reduced: bool)
var reduce_motion := false
var _settings_delay: Timer

func set_reduced_motion(reduced: bool) -> void:
	reduce_motion = reduced
	motion_changed.emit(reduced)
	save_settings()

const POOL_SIZE: int = 16
const BASE_PATH: String = "res://audio/effects/"
const SETTINGS_PATH: String = "user://audio_settings.cfg"
const SETTINGS_SECTION: String = "audio"

const VOLUME_CHANNELS: Array = [
	{"id": "master", "label": "Общая громкость"},
	{"id": "music", "label": "Музыка"},
	{"id": "sfx", "label": "Звуковые эффекты"},
	{"id": "enemies", "label": "Враги"},
	{"id": "player", "label": "Игрок"},
	{"id": "ui", "label": "Интерфейс (UI)"},
	{"id": "ambient", "label": "Окружение (двери)"},
]

const SFX_CATEGORIES: Dictionary = {
	"sword_swing": "player",
	"player_hurt": "player",
	"player_death": "player",
	"dash": "player",
	"fire_shield": "player",
	"enemy_hit": "enemies",
	"enemy_death": "enemies",
	"boss_death": "enemies",
	"enemy_shoot": "enemies",
	"door_open": "ambient",
	"door_close": "ambient",
	"door_unlock": "ambient",
	"chest_open": "ambient",
	"level_up": "ui",
	"ui_click": "ui",
	"ui_hover": "ui",
	"ui_error": "ui",
}

const SFX_MAP: Dictionary = {
	"sword_swing": {
		"files": ["sword_swing.wav"],
		"db": -4.0, "pitch_min": 0.94, "pitch_max": 1.08, "gap": 0.05,
	},
	"enemy_hit": {
		"files": ["enemy_hit.wav"],
		"db": -6.0, "pitch_min": 0.92, "pitch_max": 1.12, "gap": 0.04,
	},
	"crit_hit": {
		"files": ["crit_hit.wav"],
		"db": -3.0, "pitch_min": 1.02, "pitch_max": 1.16, "gap": 0.06,
	},
	"player_hurt": {
		"files": ["player_hurt.wav"],
		"db": -2.0, "pitch_min": 0.72, "pitch_max": 0.78, "gap": 0.12,
	},
	"player_death": {
		"files": ["player_death.wav"],
		"db": -1.0, "pitch_min": 0.85, "pitch_max": 0.95, "gap": 0.25,
	},
	"dash": {
		"files": ["dash.wav"],
		"db": -3.0, "pitch_min": 1.05, "pitch_max": 1.20, "gap": 0.08,
	},
	"skill_fire": {
		"files": ["skill_fire.wav"],
		"db": -4.0, "pitch_min": 1.05, "pitch_max": 1.18, "gap": 0.08,
	},
	"skill_ice": {
		"files": ["skill_ice.wav"],
		"db": -5.0, "pitch_min": 1.15, "pitch_max": 1.28, "gap": 0.08,
	},
	"skill_wind": {
		"files": ["skill_wind.wav"],
		"db": -2.0, "pitch_min": 1.20, "pitch_max": 1.35, "gap": 0.08,
	},
	"skill_earth": {
		"files": ["skill_earth.wav"],
		"db": -3.0, "pitch_min": 0.72, "pitch_max": 0.84, "gap": 0.08,
	},
	"fire_shield": {
		"files": ["fire_shield.wav"],
		"db": -4.0, "pitch_min": 0.96, "pitch_max": 1.08, "gap": 0.10,
	},
	"explosion": {
		"files": ["explosion.wav"],
		"db": -3.0, "pitch_min": 0.82, "pitch_max": 0.98, "gap": 0.08,
	},
	"enemy_death": {
		"files": ["enemy_death.wav"],
		"db": -4.0, "pitch_min": 0.90, "pitch_max": 1.10, "gap": 0.05,
	},
	"boss_death": {
		"files": ["boss_death.wav"],
		"db": 0.0, "pitch_min": 0.75, "pitch_max": 0.85, "gap": 0.20,
	},
	"enemy_shoot": {
		"files": ["enemy_shoot.wav"],
		"db": -10.0, "pitch_min": 0.95, "pitch_max": 1.15, "gap": 0.06,
	},
	"door_open": {
		"files": ["door_open.wav"],
		"db": -4.0, "pitch_min": 0.96, "pitch_max": 1.06, "gap": 0.15,
	},
	"door_close": {
		"files": ["door_close.wav"],
		"db": -4.0, "pitch_min": 0.94, "pitch_max": 1.04, "gap": 0.15,
	},
	"glitch": {
		"files": ["glitch.wav"],
		"db": -8.0, "pitch_min": 0.95, "pitch_max": 1.15, "gap": 0.12,
	},
	"door_unlock": {
		"files": ["door_unlock.wav"],
		"db": -2.0, "pitch_min": 0.98, "pitch_max": 1.08, "gap": 0.10,
	},
	"coin": {
		"files": ["coin.wav"],
		"db": -5.0, "pitch_min": 0.95, "pitch_max": 1.12, "gap": 0.05,
	},
	"item_pickup": {
		"files": ["item_pickup.wav"],
		"db": -3.0, "pitch_min": 0.96, "pitch_max": 1.08, "gap": 0.08,
	},
	"chest_open": {
		"files": ["chest_open.wav"],
		"db": -2.0, "pitch_min": 0.94, "pitch_max": 1.04, "gap": 0.10,
	},
	"heal": {
		"files": ["heal.wav"],
		"db": -6.0, "pitch_min": 0.95, "pitch_max": 1.12, "gap": 0.08,
	},
	"level_up": {
		"files": ["level_up.wav"],
		"db": -1.0, "pitch_min": 0.98, "pitch_max": 1.04, "gap": 0.15,
	},
	"ui_click": {
		"files": ["ui_click.wav"],
		"db": -5.0, "pitch_min": 0.98, "pitch_max": 1.04, "gap": 0.04,
	},
	"ui_hover": {
		"files": ["ui_hover.wav"],
		"db": -12.0, "pitch_min": 1.00, "pitch_max": 1.06, "gap": 0.05,
	},
	"ui_error": {
		"files": ["ui_error.wav"],
		"db": -5.0, "pitch_min": 0.92, "pitch_max": 1.00, "gap": 0.10,
	},
}

var current_track := ""
var _decks: Array[AudioStreamPlayer] = []
var _active_deck := 1
var _mix := 1.0
var _flip: Tween
var _players: Array[AudioStreamPlayer] = []
var _streams: Dictionary = {}
var _last_played_ms: Dictionary = {}
var _cursor: int = 0
var _volumes: Dictionary = {
	"master": 1.0,
	"music": 0.65,
	"sfx": 1.0,
	"enemies": 1.0,
	"player": 1.0,
	"ui": 1.0,
	"ambient": 1.0,
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 2:
		var deck := AudioStreamPlayer.new()
		add_child(deck)
		_decks.append(deck)
	_settings_delay = Timer.new()
	_settings_delay.one_shot = true
	_settings_delay.ignore_time_scale = true
	_settings_delay.process_mode = PROCESS_MODE_ALWAYS
	_settings_delay.timeout.connect(save_settings)
	add_child(_settings_delay)
	load_settings()
	RoomManager.room_changed.connect(_on_room_changed)
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.bus = &"Master"
		add_child(p)
		_players.append(p)
	for key in SFX_MAP:
		var loaded: Array[AudioStream] = []
		var files: Array = SFX_MAP[key].get("files", [])
		for rel in files:
			var rel_str := String(rel)
			var full_path: String = rel_str if rel_str.begins_with("res://") else (BASE_PATH + rel_str)
			if ResourceLoader.exists(full_path):
				var stream: Resource = load(full_path)
				if stream is AudioStream:
					loaded.append(stream as AudioStream)
		_streams[key] = loaded
	if get_tree() != null:
		get_tree().node_added.connect(_on_tree_node_added)
		_wire_existing_buttons(get_tree().root)


func _wire_existing_buttons(node: Node) -> void:
	_on_tree_node_added(node)
	for child in node.get_children():
		_wire_existing_buttons(child)


func _on_tree_node_added(node: Node) -> void:
	if node is BaseButton:
		var btn := node as BaseButton
		if not btn.mouse_entered.is_connected(_hover):
			btn.mouse_entered.connect(_hover)
		if not btn.pressed.is_connected(_on_ui_button_pressed):
			btn.pressed.connect(_on_ui_button_pressed)


func _on_ui_button_pressed() -> void:
	play("ui_click")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		save_settings()


func _exit_tree() -> void:
	save_settings()


func get_volume(channel: String) -> float:
	return clampf(float(_volumes.get(channel, 1.0)), 0.0, 1.0)


func preview_volume(id: String, value: float) -> void:
	set_volume(id,value,false)
	_settings_delay.start(.28)

func set_volume(channel: String, value: float, save_now: bool = true) -> void:
	var v := clampf(value, 0.0, 1.0)
	_volumes[channel] = v
	if channel == "master":
		_apply_master_bus()
	if channel == "music":
		_mix_music(_mix)
	if save_now:
		save_settings()


func _apply_master_bus() -> void:
	var v := get_volume("master")
	AudioServer.set_bus_mute(0, v <= 0.001)
	if v > 0.001:
		AudioServer.set_bus_volume_db(0, linear_to_db(v))


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		reduce_motion = bool(cfg.get_value("display","reduce_motion",false))
		for ch in VOLUME_CHANNELS:
			var id := String(ch["id"])
			_volumes[id] = clampf(float(cfg.get_value(SETTINGS_SECTION, id, get_volume(id))), 0.0, 1.0)
	_apply_master_bus()


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for ch in VOLUME_CHANNELS:
		var id := String(ch["id"])
		cfg.set_value(SETTINGS_SECTION, id, get_volume(id))
	cfg.set_value("display","reduce_motion",reduce_motion)
	cfg.save(SETTINGS_PATH)


func _effective_linear(sfx_id: String) -> float:
	var cat := String(SFX_CATEGORIES.get(sfx_id, "sfx"))
	if cat == "ui":
		return get_volume("ui")
	if cat == "sfx":
		return get_volume("sfx")
	return get_volume("sfx") * get_volume(cat)


func play(sfx_id: String, volume_offset_db: float = 0.0) -> void:
	if _players.is_empty() or not SFX_MAP.has(sfx_id):
		return
	var eff := _effective_linear(sfx_id)
	if eff <= 0.001 or get_volume("master") <= 0.001:
		return
	var list: Array = _streams.get(sfx_id, [])
	if list.is_empty():
		return
	var spec: Dictionary = SFX_MAP[sfx_id]
	var now_ms := Time.get_ticks_msec()
	var gap_ms := int(float(spec.get("gap", 0.04)) * 1000.0)
	if now_ms - int(_last_played_ms.get(sfx_id, -99999)) < gap_ms:
		return
	_last_played_ms[sfx_id] = now_ms

	var p := _acquire_player()
	p.stream = list[randi() % list.size()]
	p.volume_db = float(spec.get("db", -4.0)) + volume_offset_db + linear_to_db(eff)
	p.pitch_scale = randf_range(float(spec.get("pitch_min", 0.96)), float(spec.get("pitch_max", 1.04)))
	p.play()


func _acquire_player() -> AudioStreamPlayer:
	for p in _players:
		if not p.playing:
			return p
	var p := _players[_cursor % _players.size()]
	_cursor = (_cursor + 1) % _players.size()
	return p


func _hover() -> void:
	play("ui_hover")

func _on_room_changed(_pos: Vector2i, _kind: String) -> void:
	var room = RoomManager.current_room
	play_stage(room.room_data.get("domain_type", "") == "BOSS" and not room.doors_opened)

func play_stage(boss: bool) -> void:
	var floor_id := GameManager.current_floor
	if boss:
		music("boss%d" % mini(floor_id, 3))
	else:
		music("floor%d" % floor_id if floor_id <= 3 else "endless")

func music(track: String) -> void:
	if track == current_track:
		return
	var stream := load("res://audio/music/%s.ogg" % track) as AudioStreamOggVorbis
	if not stream:
		return
	if _flip:
		_flip.kill()
	current_track = track
	stream.loop = true
	_active_deck = 1 - _active_deck
	var deck := _decks[_active_deck]
	deck.stream = stream
	_mix_music(0.0)
	deck.play()
	_flip = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_flip.tween_method(_mix_music, 0.0, 1.0, 0.68)
	_flip.tween_callback(_decks[1 - _active_deck].stop)

func _mix_music(value: float) -> void:
	_mix = value
	for i in _decks.size():
		var gain := value if i == _active_deck else 1.0 - value
		_decks[i].volume_linear = 0.52 * get_volume("music") * gain
