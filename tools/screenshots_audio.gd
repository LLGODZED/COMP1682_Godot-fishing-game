extends SceneTree

# Screenshots of Settings (run WITH a window, not --headless): a0 the main menu's Keys tab, a1 its Audio
# tab (master + sound effects (SFX) + the music of the menu and every map + output device), a2 the
# Audio tab from Paused in Map 2 (master + SFX + Map 2 music only). The sound is muted the whole
# time (nothing is heard). Test save + its own settings file, both deleted at the end.
# Usage: Godot --path <project> --script res://tools/screenshots_audio.gd -- <existing folder>
const Keys = preload("res://scripts/keys.gd")
const MusicPlayer = preload("res://scripts/music_player.gd")
const AudioSettings = preload("res://scripts/audio_settings.gd")
const Maps = preload("res://Maps/maps.gd")
const SAVE := "user://shot_audio_collection.cfg"
const SETTINGS := "user://shot_audio_settings.cfg"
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


func _initialize() -> void:
	Keys.settings_path = SETTINGS
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("give an existing folder after --")
		quit(1)
		return
	out_dir = args[0]
	AudioSettings.ensure()
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), true)   # nothing is heard
	var cfg := ConfigFile.new()   # Map 1 finished, so Map 2 is open
	for k in Maps.by_id("map1").fish_types:
		cfg.set_value("map1", k.resource_path.get_file().get_basename(), 1)
	cfg.set_value("progress", "completed", ["map1"])
	cfg.save(SAVE)
	node_added.connect(_on_node_added)

	change_scene_to_file("res://UI/main.tscn")
	await frames(10)
	var menu := current_scene
	menu.show_settings()
	await shot("a0_menu_keys.png")
	menu.get_node("%Settings").show_tab("audio")
	menu.get_node("%Settings").slider("map1").grab_focus()   # the focused slider: gold name, framed bar
	await shot("a1_menu_audio.png")
	menu.get_node("%Settings").hide()   # not cancel(): that applies the sound again (unmuted)

	change_scene_to_file("res://Maps/Map2.tscn")
	await frames(20)
	var pause_menu := current_scene.get_node("PauseMenu")
	pause_menu.pause()
	pause_menu.open_settings()
	pause_menu.get_node("SettingsMenu").show_tab("audio")
	await shot("a2_paused_audio_map2.png")
	pause_menu.get_node("SettingsMenu").hide()
	pause_menu.resume()
	await frames(2)

	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	MusicPlayer.quit_game(self)   # music stopped first: no "leaked at exit" warning
