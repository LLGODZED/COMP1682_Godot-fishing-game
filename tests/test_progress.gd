extends SceneTree

# Map order and progress (main menu + Map1/2/3 + Fish/fish_collection.gd + UI/MapComplete.tscn):
# - a new game: only Map 1 can be played, Map 2 and Map 3 are locked,
# - catching all the kinds of a map (Map 1: 10, Map 2 and Map 3: 15) finishes it: the timer
#   stops, "Congratulations, you have completed
#   the fishing collection" (after the catch notice), with Return to Title Screen / Go to Map N,
# - the next map is open in the menu after that (also after a new game start: it is saved),
# - an unfinished map starts with an empty collection every round; a finished map keeps it,
# - after the last map: Continue, then the main menu by itself with "Congratulations, you have
#   finished the game!" / "I hope you had a great time.", shown only once.
# Every FishCollection saves to a test file (never the real collection); default keys.
# Usage: godot --headless --fixed-fps 60 --path <project> --script tests/test_progress.gd
const TEST_SAVE := "user://test_progress_collection.cfg"
const Maps = preload("res://Maps/maps.gd")
const Keys = preload("res://scripts/keys.gd")
const Tutorial = preload("res://UI/tutorial.gd")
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


# Every FishCollection that enters the tree (menu and maps) saves to the test file.
func _on_node_added(node: Node) -> void:
	if node.name == "FishCollection" and "save_path" in node:
		node.set("save_path", TEST_SAVE)


func open_menu() -> Node:
	change_scene_to_file("res://UI/main.tscn")
	await frames(5)
	return current_scene


func map_buttons(menu: Node) -> Array:
	return menu.get_node("%MapButtons").get_children()


func saved_completed() -> Array:
	var cfg := ConfigFile.new()
	if cfg.load(TEST_SAVE) != OK:
		return []
	return Array(cfg.get_value("progress", "completed", []))


# Open map number i (0, 1, 2) from the main menu with its button.
func play_map(i: int) -> Node:
	var menu := await open_menu()
	menu.get_node("%btnPlay").pressed.emit()
	await frames(2)
	map_buttons(menu)[i].pressed.emit()
	await frames(10)
	return current_scene


# Catch all the kinds of the map that are not caught yet (straight into the collection, like a
# catch does), the last one while a catch notice (pop-up) is open. Returns the fake pop-up.
func catch_all(coll: Node, m: Resource) -> Node:
	var missing: Array = m.fish_types.filter(func(k): return coll.get_count(k) == 0)
	for i in missing.size() - 1:
		coll.add_fish(missing[i])
	var fake_popup := Node.new()
	fake_popup.add_to_group("fishing_popup")
	root.add_child(fake_popup)
	coll.add_fish(missing.back())
	return fake_popup


func _initialize() -> void:
	Keys.settings_path = "user://test_settings_none.cfg"   # default keys; never the real settings
	Tutorial.enabled = false   # the Map 1 tutorial is tested in test_round.gd
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	node_added.connect(_on_node_added)

	# --- 1. New game: only Map 1 can be played.
	var menu := await open_menu()
	menu.get_node("%btnPlay").pressed.emit()
	await frames(2)
	var buttons := map_buttons(menu)
	var texts := buttons.map(func(b): return b.text)
	print("      map buttons: ", texts)
	check("new game: Map 1 is open, Map 2 and Map 3 are locked", not buttons[0].disabled and buttons[1].disabled and buttons[2].disabled)
	check("the locked maps say so", texts == ["Map 1 - Night", "Map 2 - Day  (locked)", "Map 3 - Noon  (locked)"])
	check("Map 1 has the keyboard focus", root.gui_get_focus_owner() == buttons[0])
	menu.open_map("res://Maps/Map2.tscn")
	await frames(5)
	check("a locked map cannot be opened", current_scene == menu)
	# Run on its own (F6), a locked map is only practice: catching all its kinds does not finish it.
	change_scene_to_file("res://Maps/Map2.tscn")
	await frames(10)
	var practice: Node = current_scene.get_node("FishCollection")
	var fake := catch_all(practice, Maps.by_id("map2"))
	fake.queue_free()
	await frames(30)
	check("a locked map run on its own (F6) is practice: all 15 kinds do not finish it", practice.get_kinds_caught() == 15 \
		and not practice.is_completed("map2") and not practice.is_unlocked("map3") \
		and not current_scene.get_node("MapComplete").visible and saved_completed().is_empty())

	# --- 2. Map 1: catch all 10 kinds -> it is finished.
	var world := await play_map(0)
	check("Map 1 opens", world != null and world.scene_file_path == "res://Maps/Map1.tscn")
	var m1: Resource = Maps.by_id("map1")
	var coll: Node = world.get_node("FishCollection")
	var timer: Node = world.get_node("MapTimer")
	var done: CanvasLayer = world.get_node("MapComplete")
	var hud: Node = world.get_node("FishHUD")
	check("a new round starts with an empty collection", coll.get_total() == 0 and hud.kinds_label.text == "Kinds 0/10")
	for i in 9:
		coll.add_fish(m1.fish_types[i])
	await frames(3)
	check("9 of 10 kinds: not finished yet", not coll.is_completed("map1") and not done.is_waiting() and not done.visible \
		and hud.kinds_label.text == "Kinds 9/10")
	var fake_popup := Node.new()
	fake_popup.add_to_group("fishing_popup")
	root.add_child(fake_popup)
	coll.add_fish(m1.fish_types[9])
	check("the 10th kind finishes Map 1 (and it is saved)", coll.is_completed("map1") and saved_completed() == ["map1"])
	var t0: float = timer.time_left()
	await frames(60)
	check("the map timer stops at once", timer.time_left() == t0 and not paused)
	check("the notice waits while the catch notice is open", done.is_waiting() and not done.visible)
	fake_popup.queue_free()
	await frames(3)
	var title: Label = done.get_node("Panel/VBox/Title")
	var text: Label = done.get_node("Panel/VBox/Text")
	var menu_button: Button = done.get_node("Panel/VBox/Buttons/ReturnToTitle")
	var next_button: Button = done.get_node("Panel/VBox/Buttons/NextMap")
	print("      notice: %s %s / %s | %s" % [title.text, text.text, done.get_node("Panel/VBox/MapName").text, menu_button.text])
	check("then: Congratulations, you have completed the fishing collection!", done.visible and done.is_open() \
		and title.text == "Congratulations," and text.text == "you have completed the fishing collection!")
	check("the game is paused under it (drawn over everything, layer 30)", paused and done.layer >= 30)
	check("buttons: Return to Title Screen and Go to Map 2", menu_button.text == "Return to Title Screen" \
		and next_button.visible and next_button.text == "Go to Map 2")
	check("the buttons wait a moment first", menu_button.disabled and next_button.disabled)
	await wait_until(func(): return not next_button.disabled, 120)
	check("then they work and Go to Map 2 has the keyboard focus", not menu_button.disabled and root.gui_get_focus_owner() == next_button)
	await key(KEY_C)
	await key(KEY_ESCAPE)
	check("C and Esc do nothing while it is shown", not world.get_node("FishCollectionMenu").visible \
		and not world.get_node("PauseMenu").is_open() and done.visible and paused)
	await frames(240)
	check("the time cannot run out after the map is finished", not timer.is_over() and timer.time_left() == t0)

	# --- 3. Return to Title Screen: Map 2 is open now.
	menu_button.pressed.emit()
	await frames(5)
	menu = current_scene
	check("Return to Title Screen opens the main menu (not paused)", menu.scene_file_path == "res://UI/main.tscn" and not paused)
	menu.get_node("%btnPlay").pressed.emit()
	await frames(2)
	buttons = map_buttons(menu)
	texts = buttons.map(func(b): return b.text)
	print("      map buttons: ", texts)
	check("Map 1 is finished and Map 2 is open, Map 3 still locked", texts == ["Map 1 - Night  (finished)", "Map 2 - Day", "Map 3 - Noon  (locked)"] \
		and not buttons[1].disabled and buttons[2].disabled)
	check("Map 2 (the next map) has the keyboard focus", root.gui_get_focus_owner() == buttons[1])
	var fresh: Node = load("res://Fish/fish_collection.gd").new()
	fresh.save_path = TEST_SAVE
	root.add_child(fresh)
	check("saved: the next time the game starts, Map 1 is still finished and Map 2 open", fresh.is_completed("map1") \
		and fresh.is_unlocked("map2") and not fresh.is_unlocked("map3"))
	fresh.queue_free()

	# --- 4. Map 1 again (finished): its collection is kept, no notice again.
	world = await play_map(0)
	coll = world.get_node("FishCollection")
	check("a finished map keeps its full collection", coll.get_kinds_caught() == 10 and world.get_node("FishHUD").kinds_label.text == "Kinds 10/10")
	coll.add_fish(m1.fish_types[0])
	await frames(10)
	check("more catches there do not show the notice again", not world.get_node("MapComplete").visible \
		and not world.get_node("MapComplete").is_waiting() and coll.get_count(m1.fish_types[0]) == 2)

	# --- 5. Map 2: an unfinished map starts empty every round.
	var m2: Resource = Maps.by_id("map2")
	world = await play_map(1)
	check("Map 2 opens from the menu", world.scene_file_path == "res://Maps/Map2.tscn")
	coll = world.get_node("FishCollection")
	for i in 3:
		coll.add_fish(m2.fish_types[i])
	check("3 kinds caught in Map 2", coll.get_kinds_caught() == 3)
	world.get_node("MapTimer").try_again()   # a new round of the same map
	await frames(10)
	world = current_scene
	coll = world.get_node("FishCollection")
	check("Try Again: the unfinished Map 2 starts with an empty collection", world.scene_file_path == "res://Maps/Map2.tscn" \
		and coll.get_kinds_caught() == 0 and world.get_node("FishHUD").kinds_label.text == "Kinds 0/15")
	check("Map 1's finished collection is kept meanwhile", coll.get_kinds_caught("map1") == 10 and coll.is_completed("map1"))
	world = await play_map(1)
	coll = world.get_node("FishCollection")
	check("opening Map 2 from the menu again: empty too", coll.get_kinds_caught() == 0)
	fake_popup = catch_all(coll, m2)
	fake_popup.queue_free()
	done = world.get_node("MapComplete")
	next_button = done.get_node("Panel/VBox/Buttons/NextMap")
	await wait_until(func(): return done.visible and not next_button.disabled, 180)
	check("Map 2 finished: Go to Map 3", done.visible and next_button.visible and next_button.text == "Go to Map 3")
	await key(KEY_ENTER)   # the focused Go to Map 3 button
	await frames(10)
	world = current_scene
	check("Go to Map 3 (Enter) opens Map 3, not paused", world.scene_file_path == "res://Maps/Map3.tscn" and not paused)
	check("saved: Map 1 and Map 2 are finished", saved_completed() == ["map1", "map2"])

	# --- 6. Map 3, the last map: Continue, then the main menu by itself with the game-finished notice.
	coll = world.get_node("FishCollection")
	fake_popup = catch_all(coll, Maps.by_id("map3"))
	fake_popup.queue_free()
	done = world.get_node("MapComplete")
	menu_button = done.get_node("Panel/VBox/Buttons/ReturnToTitle")
	await wait_until(func(): return done.visible, 60)
	var going: Label = done.get_node("Panel/VBox/Going")
	check("the last map: no next map, one button Continue, 'Going to the title screen'", done.visible \
		and not done.get_node("Panel/VBox/Buttons/NextMap").visible and menu_button.text == "Continue" and going.visible)
	var waited := 0
	while waited < 60 * 8 and (current_scene == null or current_scene.scene_file_path != "res://UI/main.tscn"):
		await process_frame
		waited += 1
	print("      went to the main menu after %.1f s" % (waited / 60.0))
	check("after about 5 seconds it goes to the main menu by itself", current_scene != null \
		and current_scene.scene_file_path == "res://UI/main.tscn" and waited > 60 * 4 and not paused)
	await frames(3)
	menu = current_scene
	var finished: Control = menu.get_node("%GameFinished")
	var lines := [finished.get_node("Panel/VBox/Title").text, finished.get_node("Panel/VBox/Text").text]
	print("      main menu notice: ", lines)
	check("the main menu says: Congratulations, you have finished the game! / I hope you had a great time.", finished.visible \
		and lines == ["Congratulations, you have finished the game!", "I hope you had a great time."])
	check("its OK button has the keyboard focus, nothing behind it", root.gui_get_focus_owner() == menu.get_node("%btnFinishedOk") \
		and not menu.get_node("%Start").visible and not menu.get_node("%MapChoice").visible)
	await key(KEY_ENTER)
	check("OK closes it: the main menu buttons", not finished.visible and menu.get_node("%Start").visible)
	menu.get_node("%btnPlay").pressed.emit()
	await frames(2)
	texts = map_buttons(menu).map(func(b): return b.text)
	check("every map is finished and open", texts == ["Map 1 - Night  (finished)", "Map 2 - Day  (finished)", "Map 3 - Noon  (finished)"] \
		and map_buttons(menu).all(func(b): return not b.disabled))
	menu = await open_menu()
	check("the game-finished notice is shown only once", not menu.get_node("%GameFinished").visible)

	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	print("RESULT: %d failed" % fails)
	quit(1 if fails > 0 else 0)
