extends SceneTree

# Main menu: Play shows the map choice (one button per map in res://Maps/maps.gd), each (open) map
# button opens its scene, Back / Esc return to Play, Settings, Credits and Quit, Quit closes the
# game. (The Credits screen itself: test_credits.gd.)
# (Which maps are open: test_progress.gd. Here the test save has Map 1 and Map 2 finished, so all
# three maps are open.)
# A map's FishCollection gets a test save path, so the real collection is never written.
# Usage: godot --headless --fixed-fps 60 --path <project> --script tests/test_menu.gd
const Maps = preload("res://Maps/maps.gd")
const TEST_SAVE := "user://test_menu_collection.cfg"
const Keys = preload("res://scripts/keys.gd")
var fails := 0

func check(label: String, cond: bool) -> void:
	print(("PASS  " if cond else "FAIL  ") + label)
	if not cond:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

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

# Every FishCollection that enters the tree saves to the test file, never the real one.
func _on_node_added(node: Node) -> void:
	if node.name == "FishCollection" and "save_path" in node:
		node.set("save_path", TEST_SAVE)

func open_menu() -> Node:
	change_scene_to_file("res://UI/main.tscn")
	await frames(5)
	return current_scene

func map_buttons(menu: Node) -> Array:
	return menu.get_node("%MapButtons").get_children()

# The main menu background (since 2026-11-24): UI/MenuBackground.tscn = the 9 "under the sea"
# layers of 1 Fisherman/background 1/Mainmenubackground, 4x (1280x720, its bottom on the screen's
# bottom), each scrolling slowly to the left by itself (Parallax2D autoscroll, no camera).
func check_background(menu: Node) -> void:
	var bg: Node = menu.get_node_or_null("Background")
	check("the background is the under-the-sea scene (UI/MenuBackground.tscn), drawn behind the menu", bg != null \
		and bg.scene_file_path == "res://UI/MenuBackground.tscn" and menu.get_child(0) == bg \
		and not menu.has_node("UI/Screen/Background"))
	if bg == null:
		return
	var layers: Array = bg.get_children()
	var names: Array = layers.map(func(l): return String(l.name))
	var folder := "res://1 Fisherman/background 1/Mainmenubackground/under_the_sea/320x180/default/layers/"
	var ok: bool = layers.size() == 9 and bg.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST \
		and names[0] == "00_sky" and names[8] == "08_ground"
	for l in layers:
		var sprite: Sprite2D = l.get_node_or_null("Sprite2D")
		ok = ok and l is Parallax2D and sprite != null and sprite.texture != null \
			and sprite.texture.resource_path == folder + String(l.name) + ".png" \
			and sprite.texture.get_size() == Vector2(320, 180) and sprite.scale == Vector2(4, 4) \
			and not sprite.centered and sprite.position == Vector2(0, -72) and l.repeat_size == Vector2(1280, 0)
	check("9 layers back to front (sky .. ground), each 4x = 1280x720 with sharp pixels, from the Mainmenubackground folder", ok)
	if not ok:
		return
	# The whole 1152x648 screen is covered: the sky layer is solid on every row that is on the
	# screen (rows 18..179 at 4x, from y -72), and 1280 px wide repeats are wider than the screen.
	var sky: Image = layers[0].get_node("Sprite2D").texture.get_image()
	var holes := 0
	for y in range(18, 180):
		for x in 320:
			if sky.get_pixel(x, y).a < 0.99:
				holes += 1
	check("it fills the whole screen (solid sky, top -72 + 720 = 648 = the screen's bottom, repeats wider than 1152)", \
		holes == 0 and -72 + 180 * 4 == 648 and 1280 > 1152)
	# It moves: in 1 s every layer goes left by its own speed (sky still, ground the fastest).
	var before: Array = layers.map(func(l): return l.get_node("Sprite2D").global_position.x)
	await frames(60)
	var moved := []
	var moves_ok := true
	for i in layers.size():
		var d: float = fposmod(layers[i].get_node("Sprite2D").global_position.x - before[i] + 640.0, 1280.0) - 640.0
		moved.append(snappedf(d, 0.1))
		moves_ok = moves_ok and absf(d - layers[i].autoscroll.x) < 1.5 and layers[i].autoscroll.y == 0.0 \
			and (i == 0 or layers[i].autoscroll.x <= layers[i - 1].autoscroll.x)
	print("      background layers moved in 1 s (px): ", moved)
	check("it moves slowly to the left, the near layers faster (sky 0, ground 24 px/s)", moves_ok \
		and layers[0].autoscroll.x == 0.0 and layers[8].autoscroll.x == -24.0)


func _initialize() -> void:
	Keys.settings_path = "user://test_settings_none.cfg"   # default keys; never the real settings
	var progress := ConfigFile.new()
	progress.set_value("progress", "completed", ["map1", "map2"])
	# A finished map has all its kinds in its collection (a map whose kinds changed is not finished).
	for m in Maps.ALL.slice(0, 2):
		for kind in m.fish_types:
			progress.set_value(m.map_id, kind.resource_path.get_file().get_basename(), 1)
	progress.save(TEST_SAVE)
	node_added.connect(_on_node_added)
	paused = true   # the menu must un-pause (e.g. after Quit on "Time's Up")
	var menu := await open_menu()
	check("main menu is open", menu != null and menu.scene_file_path == "res://UI/main.tscn")
	check("main menu is not paused", not paused)
	var start: Control = menu.get_node("%Start")
	var choice: Control = menu.get_node("%MapChoice")
	var play: Button = menu.get_node("%btnPlay")
	var quit_button: Button = menu.get_node("%btnQuit")
	check("Play, Settings, Credits and Quit are shown, map choice hidden", start.is_visible_in_tree() and play.is_visible_in_tree() \
		and menu.get_node("%btnSettings").is_visible_in_tree() and menu.get_node("%btnCredits").is_visible_in_tree() \
		and quit_button.is_visible_in_tree() and not choice.visible and not menu.get_node("%Credits").visible)
	check("Play has the keyboard focus", root.gui_get_focus_owner() == play)
	var screen := root.get_visible_rect()
	check("menu panel is on the screen", screen.encloses(start.get_global_rect()))
	await check_background(menu)

	# Play -> map choice.
	play.pressed.emit()
	await frames(2)
	var buttons := map_buttons(menu)
	check("Play shows the map choice", choice.is_visible_in_tree() and not start.visible)
	check("one button per map (%d)" % Maps.ALL.size(), buttons.size() == Maps.ALL.size() and Maps.ALL.size() == 3)
	var names := []
	for b in buttons:
		names.append(b.text)
	print("      map buttons: ", names)
	check("button texts are the map names (Map 1 and Map 2 finished)", names == ["Map 1 - Night  (finished)", "Map 2 - Day  (finished)", "Map 3 - Noon"])
	check("the newest open map (Map 3) has the focus", buttons.size() == 3 and root.gui_get_focus_owner() == buttons[2])
	check("map choice is on the screen", screen.encloses(choice.get_global_rect()))

	# Back and Esc return to the main menu buttons.
	menu.get_node("%btnBack").pressed.emit()
	await frames(2)
	check("Back returns to the main menu buttons", start.is_visible_in_tree() and not choice.visible and root.gui_get_focus_owner() == play)
	play.pressed.emit()
	await frames(2)
	await key(KEY_ESCAPE)
	check("Esc returns to the main menu buttons", start.is_visible_in_tree() and not choice.visible)

	# Each map button opens its map.
	for i in Maps.ALL.size():
		var m: Resource = Maps.ALL[i]
		if i > 0:
			menu = await open_menu()
		menu.get_node("%btnPlay").pressed.emit()
		await frames(2)
		var button: Button = map_buttons(menu)[i]
		button.pressed.emit()
		await frames(10)
		check("%s opens %s" % [m.display_name, m.scene_path], current_scene != null and current_scene.scene_file_path == m.scene_path)
		if m.map_id == "map1":
			check("player boat is in Map 1", current_scene != null and current_scene.has_node("Player2/CharacterBody2D"))

	# Quit: connected, and pressing it closes the game.
	menu = await open_menu()
	quit_button = menu.get_node("%btnQuit")
	check("Quit is connected", quit_button.pressed.is_connected(Callable(menu, "_on_btn_quit_pressed")))
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	print("RESULT: %d failed" % fails)
	if fails > 0:
		quit(1)
		return
	print("      pressing Quit (the game should close now)")
	quit_button.pressed.emit()
	await frames(10)
	check("Quit closes the game", false)   # only reached when Quit did not close it
	print("RESULT: %d failed" % fails)
	quit(1)
