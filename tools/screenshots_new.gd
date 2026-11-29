extends SceneTree

# Screenshots of the screens added on 2026-11-19 (run WITH a window, not --headless):
# rare fish outline + "Rare fish spawn", Paused, map finished, main menu with locked maps,
# Settings, its Esc question, the game-finished notice. Uses test files (never the real save or
# settings). Usage: Godot --path <project> --script res://tools/screenshots_new.gd -- <existing folder>
const Maps = preload("res://Maps/maps.gd")
const FishTypes = preload("res://Fish/fish_types.gd")
const Keys = preload("res://scripts/keys.gd")
const MusicPlayer = preload("res://scripts/music_player.gd")
const Tutorial = preload("res://UI/tutorial.gd")
const ObstacleSpawner = preload("res://Obstacles/obstacle_spawner.gd")
const SAVE := "user://shot_new_collection.cfg"
var out_dir := ""


func frames(n: int) -> void:
	for i in n:
		await process_frame


func shot(file: String) -> void:
	await frames(3)
	root.get_texture().get_image().save_png(out_dir.path_join(file))
	print("saved ", file)


func _on_node_added(node: Node) -> void:
	if node.name == "FishCollection" and "save_path" in node:
		node.set("save_path", SAVE)


func _initialize() -> void:
	Keys.settings_path = "user://test_settings_none.cfg"
	preload("res://scripts/audio_settings.gd").ensure()
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), true)   # the music is not heard
	Tutorial.enabled = false   # the tutorial has its own shots (tools/screenshots_round.gd)
	ObstacleSpawner.enabled = false   # these shots are of other screens (obstacles: screenshots_round.gd)
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("give an existing folder after --")
		quit(1)
		return
	out_dir = args[0]
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	node_added.connect(_on_node_added)

	# 1. Map 1 with a rare fish close to the boat and the rare notice.
	change_scene_to_file("res://Maps/Map1.tscn")
	await frames(30)
	var world := current_scene
	var spawner := world.get_node("FishSpawner")
	var tuna: Resource = FishTypes.by_id("napoleon_fish")   # a rare fish of Map 1
	var f = spawner.spawn(tuna, Vector2(820, 470), -1, -1)
	f.lifetime = 0.0
	world.get_node("FishHUD").show_rare_fish(tuna, false)
	await frames(40)
	await shot("n1_rare_fish.png")

	# 2. Paused.
	world.get_node("PauseMenu").pause()
	await shot("n2_paused.png")
	world.get_node("PauseMenu").resume()

	# 3. Map 1 finished.
	var coll := world.get_node("FishCollection")
	for kind in Maps.by_id("map1").fish_types:
		coll.add_fish(kind)
	await frames(90)
	await shot("n3_map_finished.png")

	# 4. Main menu: Map 1 finished, Map 2 open, Map 3 locked.
	world.get_node("MapComplete").return_to_title()
	await frames(10)
	var menu := current_scene
	menu.get_node("%btnPlay").pressed.emit()
	await shot("n4_maps.png")
	menu.show_start()

	# 5. Settings, then its Esc question.
	menu.get_node("%btnSettings").pressed.emit()
	await shot("n5_settings.png")
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	Input.parse_input_event(esc)
	await shot("n6_settings_esc.png")
	menu.get_node("%Settings").cancel()
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), true)   # Cancel turned the sound on again

	# 6. The game-finished notice.
	menu.show_finished_notice()
	await shot("n7_game_finished.png")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	MusicPlayer.quit_game(self)   # music stopped first: no "leaked at exit" warning
