extends SceneTree

# Screenshots of the Credits screen (run WITH a window, not --headless): c1 the main menu with the
# Credits button, c2 the Credits tab, c3 the Credits tab scrolled to the bottom, c4 the Licences
# tab (the Godot licence), c5 the Licences tab further down (parts of Godot made by others).
# The sound is muted the whole time (nothing is heard). The main menu's FishCollection gets a test
# save path (that does not exist) before it enters the tree: the real save is never read or written.
# Usage: Godot --path <project> --script res://tools/screenshots_credits.gd -- <existing folder>
const Keys = preload("res://scripts/keys.gd")
const MusicPlayer = preload("res://scripts/music_player.gd")
const AudioSettings = preload("res://scripts/audio_settings.gd")
const SAVE := "user://shot_credits_collection.cfg"
var out_dir := ""


func frames(n: int) -> void:
	for i in n:
		await process_frame


func shot(file: String) -> void:
	await frames(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(file))
	print("saved ", file)


func _initialize() -> void:
	Keys.settings_path = "user://test_settings_none.cfg"   # default keys; never created
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("give an existing folder after --")
		quit(1)
		return
	out_dir = args[0]
	AudioSettings.ensure()
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), true)   # nothing is heard

	var menu: Node = load("res://UI/main.tscn").instantiate()
	menu.get_node("FishCollection").set("save_path", SAVE)   # before it loads anything
	root.add_child(menu)
	current_scene = menu
	await frames(10)
	menu.get_node("%btnCredits").grab_focus()
	await shot("c1_menu.png")
	menu.show_credits()
	var credits: Control = menu.get_node("%Credits")
	await shot("c2_credits.png")
	credits.scroll_by(INF)
	await shot("c3_credits_bottom.png")
	credits.show_tab("licences")
	await shot("c4_licences.png")
	credits.scroll_by(credits.current_text().size.y * 2.2)
	await shot("c5_licences_parts.png")
	credits.close()
	await frames(2)

	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	MusicPlayer.quit_game(self)   # music stopped first: no "leaked at exit" warning
