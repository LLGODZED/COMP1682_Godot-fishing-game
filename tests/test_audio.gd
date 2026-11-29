extends SceneTree

# Music and sound settings (2026-11-23):
# - the music files (by their uid) of the main menu and of the 3 maps (Sounds/Music),
# - the main menu music plays (and loops) in the menu, the map choice and Settings, and stops
#   when a map is chosen; every map plays its own music, also while paused, until the map is
#   finished (it fades out) or the player leaves (Return to Title Screen: the menu music again),
# - Settings > Audio: master volume + the music volume of the menu and every map + the output
#   device; heard at once, kept with Save settings, undone with Cancel, defaults with Return to
#   default settings; saved in [audio] next to [keys]; from Paused only the master volume, the
#   sound effects (SFX, since 2026-11-24; tested in test_sfx.gd) and that map's music.
# Test save + test settings file (deleted at the end), never the real ones.
# Usage: godot --headless --fixed-fps 60 --path <project> --script tests/test_audio.gd
const TEST_SAVE := "user://test_audio_collection.cfg"
const TEST_SETTINGS := "user://test_audio_settings.cfg"
const Maps = preload("res://Maps/maps.gd")
const Keys = preload("res://scripts/keys.gd")
const AudioSettings = preload("res://scripts/audio_settings.gd")
const Tutorial = preload("res://UI/tutorial.gd")
const MUSIC := {
	"menu": ["uid://2okix7dqk3d3", "res://Sounds/Music/ammitmusics-the-fishing-free-game-music-551206.mp3"],
	"map1": ["uid://xccroir3qqvu", "res://Sounds/Music/allmedia2024-calm-lake-226295.mp3"],
	"map2": ["uid://bvefmf3u23xbj", "res://Sounds/Music/musicinmedia-chillwave-drops-loop-223409.mp3"],
	"map3": ["uid://1qb7vgrevbib", "res://Sounds/Music/folk_acoustic_music-fishing-145933.mp3"],
}

var fails := 0


func check(label: String, cond: bool) -> void:
	print(("PASS  " if cond else "FAIL  ") + label)
	if not cond:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await process_frame


func wait_until(cond: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	var up: InputEventKey = ev.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	await process_frame


func _on_node_added(node: Node) -> void:
	if node.name == "FishCollection" and "save_path" in node:
		node.set("save_path", TEST_SAVE)


func near(a: float, b: float) -> bool:
	return absf(a - b) < 0.05


func music_of(scene: Node) -> AudioStreamPlayer:
	return scene.get_node_or_null("Music")


func _initialize() -> void:
	Keys.settings_path = TEST_SETTINGS   # never the real settings
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	Tutorial.enabled = false
	# Map 1 finished in the test save, so Map 2 is open too.
	var save := ConfigFile.new()
	for k in Maps.by_id("map1").fish_types:
		save.set_value("map1", k.resource_path.get_file().get_basename(), 1)
	save.set_value("progress", "completed", ["map1"])
	save.save(TEST_SAVE)
	node_added.connect(_on_node_added)

	# --- 1. The music files
	for id in MUSIC:
		var uid_id := ResourceUID.text_to_id(MUSIC[id][0])
		check("%s music: %s is %s" % [id, MUSIC[id][0], MUSIC[id][1].get_file()], ResourceUID.has_id(uid_id) \
			and ResourceUID.get_id_path(uid_id) == MUSIC[id][1])
	for m in Maps.ALL:
		check("%s plays its own music (its map setting `music`)" % m.display_name, m.music != null \
			and m.music.resource_path == MUSIC[m.map_id][1])
	var empty := ConfigFile.new()
	empty.set_value("audio", "master", 0.5)
	empty.save(TEST_SETTINGS)
	var keys_ok := Keys.load_saved() == Keys.defaults()
	check("a settings file with only [audio] gives the default keys (and no error)", keys_ok)
	check("...and its saved master volume", near(AudioSettings.load_saved()["master"], 0.5))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	AudioSettings.apply(AudioSettings.defaults())

	# --- 2. The main menu
	change_scene_to_file("res://UI/main.tscn")
	await frames(5)
	var menu := current_scene
	var menu_music := music_of(menu)
	check("main menu: its music plays (the menu music, 80 %)", menu_music != null and menu_music.track == "menu" \
		and menu_music.stream.resource_path == MUSIC["menu"][1] and menu_music.is_music_on() \
		and near(db_to_linear(menu_music.volume_db), 0.8))
	check("it loops (plays again and again) and goes on while the game is paused", bool(menu_music.stream.get("loop")) \
		and menu_music.process_mode == Node.PROCESS_MODE_ALWAYS)
	menu_music._on_finished()
	check("when it ends it starts again", menu_music.is_music_on())
	menu.get_node("%btnSettings").pressed.emit()
	await frames(2)
	check("it goes on in Settings", menu_music.is_music_on())
	var settings: Control = menu.get_node("%Settings")
	settings.show_tab("audio")
	await frames(2)
	var shown := ["master", "menu", "map1", "map2", "map3"].filter(func(id): return settings.slider(id).visible)
	check("main menu Settings > Audio: Master volume and the music of the menu and every map", shown.size() == 5 \
		and settings.get_node("%AudioPage").visible and not settings.get_node("%Keys").visible)
	var device: OptionButton = settings.get_node("%Device")
	check("an output device choice with this computer's devices (Default chosen)", device.item_count == AudioSettings.device_list().size() \
		and device.get_item_text(device.selected) == "Default")
	settings.cancel()
	await frames(2)
	menu.get_node("%btnPlay").pressed.emit()
	await frames(2)
	check("it goes on in the map choice", menu_music.is_music_on())

	# --- 3. A map: its own music; the menu music stops
	menu.get_node("%MapButtons").get_child(0).pressed.emit()
	await frames(10)
	var world := current_scene
	var map_music := music_of(world)
	check("choosing Map 1 stops the menu music", not is_instance_valid(menu_music))
	check("Map 1 plays its own music", world.scene_file_path == "res://Maps/Map1.tscn" and map_music != null \
		and map_music.track == "map1" and map_music.stream.resource_path == MUSIC["map1"][1] and map_music.is_music_on())
	var pause_menu: CanvasLayer = world.get_node("PauseMenu")
	await key(KEY_ESCAPE)
	await frames(30)
	check("Paused: the music goes on", paused and pause_menu.is_open() and map_music.is_music_on())

	# --- 4. Settings from Paused: master + this map's music only; heard at once; Cancel / Save
	pause_menu.get_node("Panel/VBox/Settings").pressed.emit()
	await frames(2)
	settings = pause_menu.get_node("SettingsMenu")
	settings.show_tab("audio")
	await frames(2)
	shown = ["master", "menu", "map1", "map2", "map3"].filter(func(id): return settings.slider(id).visible)
	check("Paused > Settings > Audio (Map 1): of the music, only Map 1 music (+ Master volume; the SFX row is in test_sfx)", shown == ["master", "map1"])
	check("the sliders show 80 %", settings.slider("master").value == 80 and settings.slider("map1").value == 80)
	settings.slider("master").value = 50
	settings.slider("map1").value = 25
	await frames(2)
	print("      master bus %.2f dB, map music %.2f dB" % [AudioServer.get_bus_volume_db(0), map_music.volume_db])
	check("master volume 50 %: the Master bus at once (all the sound)", near(db_to_linear(AudioServer.get_bus_volume_db(0)), 0.5))
	check("Map 1 music 25 %: this map's music at once", near(db_to_linear(map_music.volume_db), 0.25))
	check("the value is shown (50 %, 25 %)", (settings.get_node("%Audio/master_value") as Label).text == "50%" \
		and (settings.get_node("%Audio/map1_value") as Label).text == "25%")
	settings.get_node("%Cancel").pressed.emit()
	await frames(2)
	check("Cancel: the sound goes back (80 %), nothing saved", near(db_to_linear(AudioServer.get_bus_volume_db(0)), 0.8) \
		and near(db_to_linear(map_music.volume_db), 0.8) and not FileAccess.file_exists(TEST_SETTINGS))
	pause_menu.get_node("Panel/VBox/Settings").pressed.emit()
	await frames(2)
	settings.show_tab("audio")
	settings.slider("master").value = 60
	settings.slider("map1").value = 40
	settings.get_node("%SaveSettings").pressed.emit()
	await frames(2)
	var cfg := ConfigFile.new()
	cfg.load(TEST_SETTINGS)
	check("Save settings: saved in [audio] (master 0.6, map1 0.4) next to the keys", near(float(cfg.get_value("audio", "master", 0.0)), 0.6) \
		and near(float(cfg.get_value("audio", "map1", 0.0)), 0.4) and cfg.has_section_key("keys", "row_left") \
		and cfg.has_section_key("audio", "device"))
	check("...and used: master 60 %, Map 1 music 40 %", near(db_to_linear(AudioServer.get_bus_volume_db(0)), 0.6) \
		and near(db_to_linear(map_music.volume_db), 0.4) and pause_menu.get_node("Panel/VBox/Message").visible)
	pause_menu.get_node("Panel/VBox/Settings").pressed.emit()
	await frames(2)
	settings.show_tab("audio")
	settings.slider("master").value = 0
	await frames(2)
	check("master volume 0 %: all sound off (Master bus muted)", AudioServer.is_bus_mute(0))
	settings.get_node("%Cancel").pressed.emit()
	await frames(2)
	check("Cancel: sound back on", not AudioServer.is_bus_mute(0))

	# --- 5. Return to Title Screen: the menu music again; Return to default settings
	pause_menu.get_node("Panel/VBox/TitleScreen").pressed.emit()
	await frames(5)
	menu = current_scene
	menu_music = music_of(menu)
	check("Return to Title Screen: the map music stops, the menu music plays", not is_instance_valid(map_music) \
		and menu.scene_file_path == "res://UI/main.tscn" and menu_music.is_music_on() and not paused)
	menu.get_node("%btnSettings").pressed.emit()
	await frames(2)
	settings = menu.get_node("%Settings")
	settings.show_tab("audio")
	check("the main menu Settings shows the saved Map 1 music (40 %)", settings.slider("map1").value == 40 \
		and settings.slider("master").value == 60)
	settings.get_node("%DefaultSettings").pressed.emit()
	await frames(2)
	cfg = ConfigFile.new()
	cfg.load(TEST_SETTINGS)
	check("Return to default settings: every volume 80 % again (saved)", settings.slider("map1").value == 80 \
		and settings.slider("master").value == 80 and near(float(cfg.get_value("audio", "map1", 0.0)), 0.8) \
		and near(db_to_linear(AudioServer.get_bus_volume_db(0)), 0.8))
	check("the Esc question says 'Done changing the settings?'", \
		(settings.get_node("EscDialog/Panel/VBox/Question") as Label).text == "Done changing the settings?")
	settings.show_tab("keys")
	await frames(2)
	check("the Keys tab still shows the keys", settings.get_node("%Keys").visible and not settings.get_node("%AudioPage").visible)
	var keys_size: Vector2 = settings.get_node("Panel").size
	settings.start_waiting(&"row_left", 0)
	settings.show_tab("audio")
	await frames(2)
	check("switching tabs while it waits for a new key: the wait ends ('Not changed.')", not settings.is_waiting() \
		and (settings.get_node("%Status") as Label).text == "Not changed.")
	var audio_size: Vector2 = settings.get_node("Panel").size
	print("      panel on Keys %s, on Audio %s" % [keys_size, audio_size])
	check("the panel keeps its size on both tabs (nothing jumps), inside the 1152x648 window", keys_size == audio_size \
		and settings.get_node("Panel").get_global_rect().position.y >= 0.0 and settings.get_node("Panel").get_global_rect().end.y <= 648.0)
	settings.slider("map1").grab_focus()
	await frames(1)
	check("the slider that Left / Right changes has its name in gold", \
		(settings.get_node("%Audio/map1_label") as Label).has_theme_color_override("font_color") \
		and not (settings.get_node("%Audio/master_label") as Label).has_theme_color_override("font_color"))
	check("the output device list keeps its width (400 px), also with long names", \
		absf(settings.get_node("%Device").size.x - 400.0) < 1.0 and not settings.get_node("%Device").fit_to_longest_item)
	settings.cancel()
	await frames(2)

	# --- 6. Map 2: its music fades out when the map is finished
	menu.open_map("res://Maps/Map2.tscn")
	await frames(10)
	world = current_scene
	map_music = music_of(world)
	check("Map 2 plays its own music", map_music.track == "map2" and map_music.stream.resource_path == MUSIC["map2"][1] \
		and map_music.is_music_on())
	var coll: Node = world.get_node("FishCollection")
	var fake := Node.new()
	fake.add_to_group("fishing_popup")
	root.add_child(fake)
	for k in Maps.by_id("map2").fish_types:
		coll.add_fish(k)
	check("the catch that finishes the map stops the music (it fades out)", coll.is_completed("map2") and not map_music.is_music_on())
	await frames(int(map_music.fade_out_time * 60.0) + 10)
	check("after the fade it is quiet", not map_music.playing and map_music.volume_db <= -59.0)
	fake.queue_free()
	await wait_until(func(): return world.get_node("MapComplete").is_open(), 120)
	world.get_node("MapComplete").return_to_title()
	await frames(5)
	check("then Return to Title Screen: the menu music again", current_scene.scene_file_path == "res://UI/main.tscn" \
		and music_of(current_scene).is_music_on())

	# --- 7. Return to default settings in a map's Paused menu: only the sound shown there
	var custom := AudioSettings.defaults()
	custom["master"] = 0.4
	custom["map1"] = 0.5
	custom["map2"] = 0.2
	custom["menu"] = 0.3
	AudioSettings.save(custom)
	current_scene.open_map("res://Maps/Map1.tscn")
	await frames(10)
	var pm: CanvasLayer = current_scene.get_node("PauseMenu")
	pm.pause()
	pm.open_settings()
	await frames(2)
	pm.get_node("SettingsMenu/%DefaultSettings").pressed.emit()
	await frames(2)
	cfg = ConfigFile.new()
	cfg.load(TEST_SETTINGS)
	check("Return to default settings in Map 1's Paused: master and Map 1 music back to 80 %, the hidden ones kept", \
		near(float(cfg.get_value("audio", "master", 0.0)), 0.8) and near(float(cfg.get_value("audio", "map1", 0.0)), 0.8) \
		and near(float(cfg.get_value("audio", "map2", 0.0)), 0.2) and near(float(cfg.get_value("audio", "menu", 0.0)), 0.3))
	pm.get_node("SettingsMenu").cancel()
	pm.resume()
	await frames(2)

	AudioSettings.apply(AudioSettings.defaults())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	print("RESULT: %d failed" % fails)
	quit(1 if fails > 0 else 0)
