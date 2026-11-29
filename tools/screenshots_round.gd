extends SceneTree

# Screenshots of the 2026-11-23 changes (run WITH a window, not --headless): the Map 1 tutorial
# (notices 1, 2, 3, 4), Map 1 with its 10 kinds (first fish pictures, rare ones with the gold
# outline), Paused with Continue / Settings / Return to Title Screen, the Settings screen opened
# from Paused, "Settings saved.", Map 2 and Map 3 with their fish, the Collection screen pages.
# Since 2026-11-24 also the obstacles (old boots, shoes, tires - in r5, r10, r11), r12 the
# tutorial's obstacle notice and r13 the hook stuck on an obstacle with its notice.
# Uses test files (never the real save or settings).
# Usage: Godot --path <project> --script res://tools/screenshots_round.gd -- <existing folder>
const Maps = preload("res://Maps/maps.gd")
const Keys = preload("res://scripts/keys.gd")
const MusicPlayer = preload("res://scripts/music_player.gd")
const Tutorial = preload("res://UI/tutorial.gd")
const SAVE := "user://shot_round_collection.cfg"
# Its own settings file: "Save settings" in shot 8 writes it (test_settings_none.cfg must never exist).
const SETTINGS := "user://shot_round_settings.cfg"
var out_dir := ""


func frames(n: int) -> void:
	for i in n:
		await process_frame


func shot(file: String) -> void:
	await frames(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(file))
	print("saved ", file)


func _on_node_added(node: Node) -> void:
	if node.name == "FishCollection" and "save_path" in node:
		node.set("save_path", SAVE)


# Put one fish of every kind of the map in the water, spread out (for the pictures).
func show_all_kinds(world: Node, m: Resource) -> void:
	var spawner := world.get_node("FishSpawner")
	var water := world.get_node("Water")
	spawner.hold()
	var kinds: Array = m.fish_types
	for i in kinds.size():
		var k: Resource = kinds[i]
		var x := 170.0 + (i % 5) * 200.0
		var depth := 0.15 + 0.7 * floorf(i / 5.0) / maxf(1.0, floorf((kinds.size() - 1) / 5.0))
		var y: float = water.depth_to_y(x, clampf(depth, float(k.min_depth), float(k.max_depth)))
		var f = spawner.spawn(k, Vector2(x, y), 1 if i % 2 == 0 else -1)
		f.lifetime = 0.0


func _initialize() -> void:
	Keys.settings_path = SETTINGS
	preload("res://scripts/audio_settings.gd").ensure()
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), true)   # the music is not heard
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("give an existing folder after --")
		quit(1)
		return
	out_dir = args[0]
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	node_added.connect(_on_node_added)

	# 1. The Map 1 tutorial: notices 1 to 4.
	Tutorial.enabled = true
	change_scene_to_file("res://Maps/Map1.tscn")
	await frames(20)
	var world := current_scene
	var tut := world.get_node("Tutorial")
	await shot("r1_tutorial_1.png")
	for i in 3:
		tut.next_step()
		await frames(15)
		await shot("r%d_tutorial_%d.png" % [i + 2, i + 2])
	tut.next_step()   # notice 5: the obstacles
	await frames(15)
	await shot("r12_tutorial_junk.png")
	tut.finish()

	# 1b. The hook stuck on an obstacle (no fish meanwhile): the notice at the top.
	var spawner := world.get_node("FishSpawner")
	spawner.hold()
	for f in spawner.get_fish():
		f.queue_free()
	var body := world.get_node("Player2/CharacterBody2D")
	var hook := body.get_node("Visual/PlayerHook")
	await frames(5)
	body.start_fishing()
	await frames(60)
	var obstacle: Node2D = world.get_node("ObstacleSpawner").get_obstacles()[0]
	var bait: Rect2 = hook.bait_rect()
	obstacle.global_position = Vector2(bait.get_center().x, bait.end.y + 30.0)
	Input.action_press(&"line_down")
	for i in 120:
		if hook.is_snagged():
			break
		await process_frame
	Input.action_release(&"line_down")
	await frames(20)
	await shot("r13_snag.png")
	for i in 400:
		if body.state == 1:   # Idle again
			break
		await process_frame

	# 2. Map 1 with its 10 kinds (the first fish pictures; rare ones with the gold outline).
	show_all_kinds(world, Maps.by_id("map1"))
	await frames(40)
	await shot("r5_map1_fish.png")

	# 3. Paused: Continue, Settings, Return to Title Screen; Settings from Paused; saved.
	var pause_menu := world.get_node("PauseMenu")
	pause_menu.pause()
	await shot("r6_paused.png")
	pause_menu.open_settings()
	await shot("r7_paused_settings.png")
	pause_menu.get_node("SettingsMenu").save_settings()
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), true)   # Save settings turned the sound on again
	await shot("r8_paused_saved.png")
	pause_menu.resume()

	# 4. The Collection screen: Map 1's 10 cards.
	var menu := world.get_node("FishCollectionMenu")
	menu.open()
	await shot("r9_collection_map1.png")
	menu.close()

	# 5. Map 2 and Map 3 with their fish (Map 2 and Map 3 are locked in this test save: practice).
	Tutorial.enabled = false
	for n in [2, 3]:
		var m: Resource = Maps.by_id("map%d" % n)
		change_scene_to_file(m.scene_path)
		await frames(20)
		show_all_kinds(current_scene, m)
		await frames(40)
		await shot("r%d_map%d_fish.png" % [8 + n, n])

	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	MusicPlayer.quit_game(self)   # music stopped first: no "leaked at exit" warning
