extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func click(pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = root.get_visible_rect().size * 0.5 + Vector2(150,0)
	event.pressed = pressed
	root.push_input(event, true)

func run() -> void:
	root.size = Vector2i(1280, 720)
	var rm = root.get_node("RoomManager")
	rm.next_seed = 777
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var player = current_scene.get_node("Player")
	var camera = get_first_node_in_group("game_camera")
	await physics_frame
	player._window_focused = true
	paused = true
	click(true)
	click(false)
	var blocked: bool = not player.is_attacking
	paused = false
	Input.action_press("attack")
	click(true)
	var swings := 0
	var active := false
	for i in 80:
		await physics_frame
		if player.hitbox_area.monitoring and not active:
			swings += 1
		active = player.hitbox_area.monitoring
	Input.action_release("attack")
	click(false)
	print("Held click swings=", swings)
	click(true)
	click(false)
	var second: bool = player.is_attacking
	await create_timer(0.5).timeout
	rm.current_room.room_width = 3000.0
	rm.current_room.room_height = 2000.0
	player.global_position = rm.room_container.global_position
	camera._snap_to_current_room()
	var error := 0.0
	var drift := 0.0
	for i in 60:
		player.global_position = rm.room_container.global_position + Vector2(2.5, 1.75) * i
		camera._process(0.016)
		var screen: Vector2 = root.canvas_transform * player.global_position
		drift = maxf(drift, ((screen - root.get_visible_rect().size * 0.5) * root.get_final_transform().get_scale()).length())
		var pos: Vector2 = camera.global_position * camera.zoom * root.get_final_transform().get_scale()
		error = maxf(error, pos.distance_to(pos.round()))
	print("Pause blocked=", blocked, " center drift=", drift, " Second click=", second, " camera pixel error=", error)
	quit(0 if blocked and drift < 0.71 and swings == 1 and second and error < 0.001 else 1)

