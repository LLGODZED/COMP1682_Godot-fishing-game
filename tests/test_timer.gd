extends SceneTree

# Map timer (res://UI/MapTimer.tscn): counts down from the map's time limit in the top-right
# corner (Map 1: 6, Map 2: 8, Map 3: 10 minutes), stops while the game is paused (also "Paused":
# Esc, see UI/PauseMenu.tscn) or held (the Map 1 tutorial), and at 0
# shows "Time's Up / You Fail" with
# Try Again (restart the map) and Quit (main menu).
# Uses a small temporary map scene in user:// (deleted at the end); no real map, no save file.
# Usage: godot --headless --fixed-fps 60 --path <project> --script tests/test_timer.gd
const MapTimerScene = preload("res://UI/MapTimer.tscn")
const MapInfoScript = preload("res://Maps/map_info.gd")
const Keys = preload("res://scripts/keys.gd")
const PauseMenuScene = preload("res://UI/PauseMenu.tscn")
const Maps = preload("res://Maps/maps.gd")
const TEMP_SCENE := "user://test_timer_map.tscn"
const SHORT_TIME := 2.0
const RED := Color(1, 0.35, 0.3)

var fails := 0
var time_up_count := 0
var probe: Node   # counts C key presses that reach _unhandled_input (like the Collection screen)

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

func click(control: Control) -> void:
	# Mouse events use window pixels (the headless window is tiny), so scale from the game's.
	var pos := root.get_final_transform() * control.get_global_rect().get_center()
	var move := InputEventMouseMotion.new()
	move.position = pos
	move.global_position = pos
	Input.parse_input_event(move)
	await process_frame
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = pos
	ev.global_position = pos
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	var up: InputEventMouseButton = ev.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	await process_frame

func label_color(label: Label) -> Color:
	return label.get_theme_color("font_color")

func timer_node():
	return get_first_node_in_group("map_timer")

func on_time_up() -> void:
	time_up_count += 1

# A map scene with only a MapInfo, a MapTimer and a PauseMenu.
func make_map(config: Resource, override: float) -> Node2D:
	var map := Node2D.new()
	map.name = "TimerTestMap"
	var info := Node.new()
	info.name = "MapInfo"
	info.set_script(MapInfoScript)
	info.set("map_config", config)
	map.add_child(info)
	info.owner = map
	var timer: Node = MapTimerScene.instantiate()
	timer.set("time_limit_override", override)
	map.add_child(timer)
	timer.owner = map
	var pause_menu: Node = PauseMenuScene.instantiate()
	map.add_child(pause_menu)
	pause_menu.owner = map
	return map

func make_probe() -> Node:
	var script := GDScript.new()
	script.source_code = "extends Node\nvar c_presses := 0\nfunc _unhandled_input(event: InputEvent) -> void:\n\tif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_C:\n\t\tc_presses += 1\n"
	script.reload()
	var node := Node.new()
	node.set_script(script)
	node.process_mode = Node.PROCESS_MODE_ALWAYS
	return node

# The editor view of each map (since 2026-11-24): its timer shows that map's time
# (UI/map_time_label.gd) and the counter / Collection screen that map's number of fish kinds
# (UI/map_kinds_label.gd) - before, every map showed the saved "Time 8:00" and "0/15" (Map 1 has
# 10 kinds). Both are @tool scripts whose code is the same in the editor, so it is checked here on
# the real map scenes (only instanced, never added to the tree: no game script runs).
func check_editor_view() -> void:
	for want in [["Map1", 360.0, "Time 6:00", 10], ["Map2", 480.0, "Time 8:00", 15], ["Map3", 600.0, "Time 10:00", 15]]:
		var scene: Node = (load("res://Maps/%s.tscn" % want[0]) as PackedScene).instantiate()
		var label: Label = scene.get_node("MapTimer/Box/Time")
		var is_tool: bool = label.get_script() != null and (label.get_script() as Script).is_tool()
		label.show_map_time()
		check("editor: %s.tscn's timer shows its own time (%s)" % [want[0], want[2]], is_tool \
			and is_equal_approx(label.map_time(), want[1]) and label.text == want[2])
		scene.get_node("MapTimer").set("time_limit_override", 90.0)
		label.show_map_time()
		check("editor: %s with a time_limit_override of 90 s shows Time 1:30" % want[0], label.text == "Time 1:30")
		var kinds: Label = scene.get_node("FishHUD/Box/VBox/Top/Kinds")
		var summary: Label = scene.get_node("FishCollectionMenu/Panel/VBox/Summary")
		var both_tool: bool = kinds.get_script() != null and (kinds.get_script() as Script).is_tool() \
			and summary.get_script() == kinds.get_script()
		kinds.show_map_kinds()
		summary.show_map_kinds()
		check("editor: %s.tscn's counter shows 'Kinds 0/%d' and the Collection screen 'Kinds caught: 0 / %d'" \
			% [want[0], want[3], want[3]], both_tool and kinds.map_kinds() == want[3] \
			and kinds.text == "Kinds 0/%d" % want[3] and summary.text == "Kinds caught: 0 / %d      Fish caught: 0" % want[3])
		scene.free()
	var alone: Node = MapTimerScene.instantiate()
	var alone_label: Label = alone.get_node("Box/Time")
	alone_label.show_map_time()
	check("editor: MapTimer.tscn on its own (no map) keeps its saved text", alone_label.map_time() == 0.0 \
		and alone_label.text == "Time 8:00")
	alone.free()
	var hud: Node = (load("res://UI/FishHUD.tscn") as PackedScene).instantiate()
	var menu: Node = (load("res://UI/FishCollectionMenu.tscn") as PackedScene).instantiate()
	var hud_kinds: Label = hud.get_node("Box/VBox/Top/Kinds")
	var menu_summary: Label = menu.get_node("Panel/VBox/Summary")
	hud_kinds.show_map_kinds()
	menu_summary.show_map_kinds()
	check("editor: FishHUD.tscn / FishCollectionMenu.tscn on their own keep their saved text", hud_kinds.map_kinds() == 0 \
		and hud_kinds.text == "Kinds 0/15" and menu_summary.text == "Kinds caught: 0 / 15      Fish caught: 0")
	hud.free()
	menu.free()


func _initialize() -> void:
	Keys.settings_path = "user://test_settings_none.cfg"   # default keys; never the real settings
	check_editor_view()
	# --- 1. Time comes from the map (480 s = 8:00), white until the last 30 s.
	var map := make_map(Maps.by_id("map2"), 0.0)
	root.add_child(map)
	await frames(3)
	var timer = timer_node()
	check("MapTimer is in group map_timer", timer != null and timer.name == "MapTimer")
	check("MapTimer is a CanvasLayer that runs while paused", timer is CanvasLayer and timer.process_mode == Node.PROCESS_MODE_ALWAYS)
	check("time comes from the map (480 s = 8 minutes)", is_equal_approx(timer.get_time_limit(), 480.0) and timer.time_left() > 479.9)
	var time_label: Label = timer.get_node("Box/Time")
	check("label shows Time 8:00", time_label.text == "Time 8:00")
	check("label is white with 8:00 left", label_color(time_label) == Color.WHITE)
	var box: Control = timer.get_node("Box")
	var screen := root.get_visible_rect()
	var r := box.get_global_rect()
	print("      box rect %s, screen %s" % [r, screen])
	check("box is in the top-right corner", r.end.x <= screen.end.x - 4 and r.end.x >= screen.end.x - 30 and r.position.y >= 4 and r.position.y <= 30 and r.size.x > 60)
	check("notice is hidden at the start", not timer.get_node("TimeUp").visible and not timer.is_over())
	# Red only in the last 30 seconds.
	timer._time_left = 30.2
	await frames(1)
	check("31 s left: 0:31 and still white", time_label.text == "Time 0:31" and label_color(time_label) == Color.WHITE)
	await wait_until(func(): return timer.time_left() <= 29.99, 2000)
	await frames(1)
	check("30 s left: 0:30 and red", time_label.text == "Time 0:30" and label_color(time_label).is_equal_approx(RED))
	root.remove_child(map)
	map.free()

	# Map 1: 6 minutes, Map 3: 10 minutes. The clock can be held (the Map 1 tutorial does that).
	for want in [["map1", 360.0, "Time 6:00"], ["map3", 600.0, "Time 10:00"]]:
		map = make_map(Maps.by_id(want[0]), 0.0)
		root.add_child(map)
		await frames(2)
		timer = timer_node()
		check("%s: %d minutes (%s)" % [want[0], int(want[1] / 60.0), want[2]], is_equal_approx(timer.get_time_limit(), want[1]) \
			and timer.get_node("Box/Time").text == want[2])
		root.remove_child(map)
		map.free()
	map = make_map(Maps.by_id("map1"), 0.0)
	root.add_child(map)
	await frames(2)
	timer = timer_node()
	timer.hold_clock()
	var at_hold: float = timer.time_left()
	await frames(90)
	check("a held clock does not count", timer.is_held() and timer.time_left() == at_hold and at_hold > 359.9 \
		and timer.get_node("Box/Time").text == "Time 6:00")
	timer.release_clock()
	await frames(90)
	check("after release_clock() it counts", not timer.is_held() and timer.time_left() < 359.0)
	root.remove_child(map)
	map.free()

	# A map with another time limit.
	var config: Resource = Maps.by_id("map3").duplicate()
	config.time_limit = 90.0
	map = make_map(config, 0.0)
	root.add_child(map)
	await frames(2)
	timer = timer_node()
	check("map with time_limit 90 shows Time 1:30", timer.get_node("Box/Time").text == "Time 1:30")
	root.remove_child(map)
	map.free()
	await frames(1)

	# --- 2. Short round in a real current scene (so Try Again can reload it).
	map = make_map(Maps.by_id("map2"), SHORT_TIME)
	var packed := PackedScene.new()
	packed.pack(map)
	map.free()
	check("temporary test map saved", ResourceSaver.save(packed, TEMP_SCENE) == OK)
	probe = make_probe()
	root.add_child(probe)
	change_scene_to_file(TEMP_SCENE)
	await frames(3)
	timer = timer_node()
	check("test map is the current scene", current_scene != null and current_scene.scene_file_path == TEMP_SCENE and timer != null)
	timer.time_up.connect(on_time_up)
	time_label = timer.get_node("Box/Time")
	check("override time: label shows Time 0:02 (m:ss)", time_label.text == "Time 0:02")
	check("label is red in the last 30 s", label_color(time_label).is_equal_approx(RED))
	var before: float = timer.time_left()
	await wait_until(func(): return timer.time_left() < before - 0.3, 2000)
	var after: float = timer.time_left()
	print("      time left %.3f -> %.3f" % [before, after])
	check("it counts down", after < before - 0.3 and after > 0.5)
	await key(KEY_C)
	check("keys still reach the game while the time runs (C)", probe.c_presses == 1)

	# Esc: the "Paused" notice with one button, Continue. The clock stops meanwhile.
	var pause_menu: CanvasLayer = current_scene.get_node("PauseMenu")
	var continue_button: Button = pause_menu.get_node("Panel/VBox/Continue")
	check("PauseMenu is hidden while playing", not pause_menu.visible and not pause_menu.is_open())
	await key(KEY_ESCAPE)
	check("Esc pauses the game and shows Paused", paused and pause_menu.is_open() and pause_menu.visible \
		and (pause_menu.get_node("Panel/VBox/Title") as Label).text == "Paused")
	var pause_buttons: Array = pause_menu.get_node("Panel/VBox").get_children().filter(func(c): return c is Button)
	check("its buttons: Continue (with the keyboard focus), Settings, Return to Title Screen", \
		pause_buttons.map(func(b): return b.text) == ["Continue", "Settings", "Return to Title Screen"] \
		and root.gui_get_focus_owner() == continue_button and not pause_menu.get_node("SettingsMenu").visible)
	check("Paused is drawn over the map (layer 25)", pause_menu.layer >= 25)
	var at_esc: float = timer.time_left()
	await frames(90)
	check("the clock does not count while Paused", timer.time_left() == at_esc)
	await key(KEY_ESCAPE)
	check("Esc again: Paused closes and the game goes on", not paused and not pause_menu.visible and not pause_menu.is_open())
	await key(KEY_ESCAPE)
	await key(KEY_ENTER)   # presses the focused Continue button
	check("Continue (Enter) closes Paused and the game goes on", not paused and not pause_menu.visible)
	await key(KEY_ESCAPE)
	await click(continue_button)
	check("Continue (mouse click) closes Paused too", not paused and not pause_menu.visible)
	await frames(2)
	check("the clock counts again after Continue", timer.time_left() < at_esc)

	# Paused (e.g. the Collection screen is open): the clock stops.
	paused = true
	var at_pause: float = timer.time_left()
	var text_at_pause := time_label.text
	await frames(90)
	check("it does not count while the game is paused", timer.time_left() == at_pause and time_label.text == text_at_pause)
	paused = false

	check("label shows Time 0:01 under 1 s", await wait_until(func(): return time_label.text == "Time 0:01", 2000))
	await wait_until(func(): return timer.is_over(), 2000)
	check("time is up at 0", timer.is_over() and timer.time_left() == 0.0 and time_label.text == "Time 0:00")
	check("time_up was emitted", time_up_count == 1)
	check("the game is paused", paused)
	var notice: CanvasLayer = timer.get_node("TimeUp")
	var title: Label = notice.find_child("Title", true, false)
	var fail: Label = notice.find_child("Fail", true, false)
	var try_again: Button = notice.find_child("TryAgain", true, false)
	var quit_button: Button = notice.find_child("Quit", true, false)
	check("notice is shown above everything (layer 30)", notice.visible and notice.layer >= 30)
	check("notice says Time's Up", title != null and title.text == "Time's Up" and title.is_visible_in_tree())
	check("notice says You Fail in red", fail != null and fail.text == "You Fail" and fail.is_visible_in_tree() and label_color(fail).is_equal_approx(RED))
	check("buttons Try Again and Quit", try_again != null and try_again.text == "Try Again" and try_again.is_visible_in_tree() \
		and quit_button != null and quit_button.text == "Quit" and quit_button.is_visible_in_tree())
	check("buttons wait a moment first (a key pressed while playing cannot restart the map)", try_again.disabled and quit_button.disabled)
	var scene_at_up := current_scene
	await key(KEY_SPACE)
	await key(KEY_ENTER)
	await frames(2)
	check("Space/Enter right when the time runs out do not restart the map", current_scene == scene_at_up and timer.is_over() and paused)
	await wait_until(func(): return not try_again.disabled, 120)
	check("then the buttons work and Try Again has the keyboard focus", not try_again.disabled and not quit_button.disabled \
		and root.gui_get_focus_owner() == try_again)
	var dim: ColorRect = notice.get_node("Dim")
	var dr := dim.get_global_rect()
	check("dim covers the screen and blocks the mouse", dim.mouse_filter == Control.MOUSE_FILTER_STOP and dr.position == Vector2.ZERO and dr.size.x >= screen.size.x and dr.size.y >= screen.size.y)
	await frames(60)
	check("time_up is emitted only once", time_up_count == 1 and paused)
	await key(KEY_C)
	check("C does nothing while the notice is shown (Collection cannot un-pause)", probe.c_presses == 1 and paused)
	await key(KEY_ESCAPE)
	check("Esc does not open Paused over Time's Up", not current_scene.get_node("PauseMenu").is_open() and paused and timer.is_over())
	await key(KEY_RIGHT)
	check("Right moves the focus to Quit", root.gui_get_focus_owner() == quit_button)
	await key(KEY_LEFT)
	check("Left moves it back to Try Again", root.gui_get_focus_owner() == try_again)

	# Try Again with the keyboard (Enter on the focused button): same map, fresh timer.
	var old_scene := current_scene
	var old_timer = timer
	await key(KEY_ENTER)
	await frames(3)
	timer = timer_node()
	check("Try Again reloads the same map", current_scene != null and current_scene != old_scene and current_scene.scene_file_path == TEMP_SCENE)
	check("old map is gone", not is_instance_valid(old_scene) and not is_instance_valid(old_timer))
	check("game is not paused after Try Again", not paused)
	check("fresh timer after Try Again", timer != null and timer != old_timer and not timer.is_over() \
		and timer.time_left() > SHORT_TIME - 0.2 and not timer.get_node("TimeUp").visible and timer.get_node("Box/Time").text == "Time 0:02")
	await wait_until(func(): return timer.time_left() < SHORT_TIME - 0.1, 2000)
	check("new timer counts", timer.time_left() < SHORT_TIME - 0.1)

	# Time's up again, then Quit with the mouse: back to the main menu.
	time_up_count = 0
	timer.time_up.connect(on_time_up)
	await wait_until(func(): return timer.is_over(), 2000)
	check("time is up again", timer.is_over() and paused and time_up_count == 1)
	quit_button = timer.get_node("TimeUp").find_child("Quit", true, false)
	await wait_until(func(): return not quit_button.disabled, 120)   # the buttons work after the short wait
	await click(quit_button)
	await frames(5)
	check("Quit (mouse click) opens the main menu", current_scene != null and current_scene.scene_file_path == "res://UI/main.tscn")
	check("game is not paused in the main menu", not paused)

	# --- 3. Tidy up.
	probe.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP_SCENE))
	check("temporary test map deleted", not FileAccess.file_exists(TEMP_SCENE))
	print("RESULT: %d failed" % fails)
	quit(1 if fails > 0 else 0)
