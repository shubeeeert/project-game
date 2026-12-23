extends SceneTree

# Visual regression captures. Run with a rendering driver and --resolution 1280x720.
func _initialize() -> void:
	run.call_deferred()

func capture(label: String) -> void:
	await create_timer(.48).timeout
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.tools/checks/" + label + ".png")

func run() -> void:
	change_scene_to_file("res://scenes/main_menu.tscn")
	await scene_changed
	await capture("menu")
	await capture("menu_next")
	var menu = current_scene.get_node("Control")
	menu._show_panel(menu._network_menu)
	await capture("coop")
	menu._show_panel(menu._settings_panel)
	await capture("options")
	menu._show_panel(menu._about_panel)
	await capture("help")
	menu._seed_input.text = "777"
	menu._on_play_pressed()
	await scene_changed
	await create_timer(0.55).timeout
	await capture("start")
	var rm = root.get_node("RoomManager")
	var map = root.get_node("MapGenerator")
	var player = current_scene.get_node("Player")
	player.health.invincible = true
	var pause = current_scene.get_node("UI/PauseMenu")
	pause.open()
	await capture("pause")
	pause._show_panel(pause._settings_panel)
	await capture("sound")
	pause.close()
	var pick = current_scene.get_node("UI").level_up_menu
	pick.show_offer(player.get_node("SkillManager"),player)
	pick._choices = [SkillLibrary.create(&"cyclone"),SkillLibrary.create(&"phoenix"),SkillLibrary.create(&"permafrost")]
	pick._refresh()
	await create_timer(.25).timeout
	await capture("skills")
	pick.close()
	for item in ["loop_drive","hive","heart_pin","mirror"]:
		if item in Items.ITEM_IDS:
			player.add_item(item)
	for i in 4:
		var list := SkillLibrary.ids()
		player.get_node("SkillManager").set_skill(i,SkillLibrary.create(list[list.size()-4+i]))
	for f in [1,2,3]:
		if f > 1:
			rm.load_floor(f)
		for pos in map.rooms:
			var data = map.rooms[pos]
			if data.get("domain_type") == "NORMAL" and data.get("enemies",[]).size() > 2 and int(data.get("grid_width",15)) <= 15:
				rm.load_room(pos,"left")
				await create_timer(.36).timeout
				await capture("arena%d" % f)
				break
		rm.load_room(map.boss_room_position,"left")
		await create_timer(.4).timeout
		await capture("boss%d" % f)
		if f == 3:
			var boss = get_first_node_in_group("enemy")
			boss.health.take_damage(ceili(boss.health.max_health * 0.53), true)
			player.get_node("SkillManager").use_skill(0)
			await create_timer(.17).timeout
			await capture("phase")
		print("MUSIC ",root.get_node("SoundManager").current_track)
	current_scene.get_node("UI/DeathScreen")._show_results()
	await capture("death")
	current_scene.get_node("UI/DeathScreen").hide()
	var victory = load("res://scripts/end_choice_screen.gd").new()
	current_scene.add_child(victory)
	await capture("win")
	victory.show_end_page()
	await capture("results")
	quit()

