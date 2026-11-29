extends SceneTree

# Settings screen (main menu > Settings, UI/SettingsMenu.tscn + scripts/keys.gd):
# - the Settings button (between Play and Quit) shows every key and what it is for,
# - click a key + press a new key changes it (two boat actions swap a key they would share,
#   Esc keeps the old key), only Save settings uses and saves the changes,
# - Esc asks "Save settings" or "Return to default settings" (Esc again: back to the keys),
# - Save settings / Return to default settings / Cancel at the bottom,
# - a changed key works in the game (J rows left instead of A), saved keys load at the next start.
# Uses test files for the keys and the collection (never the real ones).
# Usage: godot --headless --fixed-fps 60 --path <project> --script tests/test_settings.gd
const TEST_SETTINGS := "user://test_settings.cfg"
const TEST_SAVE := "user://test_settings_collection.cfg"
const Keys = preload("res://scripts/keys.gd")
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


func key_event(code: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)


func key(code: Key) -> void:
	key_event(code, true)
	await process_frame
	key_event(code, false)
	await process_frame


# Hold a key for n frames.
func hold(code: Key, n: int) -> void:
	key_event(code, true)
	await frames(n)
	key_event(code, false)
	await frames(2)


func _on_node_added(node: Node) -> void:
	if node.name == "FishCollection" and "save_path" in node:
		node.set("save_path", TEST_SAVE)


func open_menu() -> Node:
	change_scene_to_file("res://UI/main.tscn")
	await frames(5)
	return current_scene


func saved_keys(action: String) -> Variant:
	var cfg := ConfigFile.new()
	if cfg.load(TEST_SETTINGS) != OK:
		return null
	return cfg.get_value("keys", action, null)


func _initialize() -> void:
	Keys.settings_path = TEST_SETTINGS
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	node_added.connect(_on_node_added)

	var menu := await open_menu()
	var start: Control = menu.get_node("%Start")
	var settings_button: Button = menu.get_node("%btnSettings")
	var order: Array = start.get_node("Buttons").get_children().map(func(b): return b.text)
	check("the main menu has Play, Settings, Credits, Quit", order == ["Play", "Settings", "Credits", "Quit"])
	check("the menu panel is on the screen", root.get_visible_rect().encloses(start.get_global_rect()))
	settings_button.pressed.emit()
	await frames(2)
	var settings: Control = menu.get_node("%Settings")
	check("Settings shows the Settings screen", settings.visible and not start.visible)
	check("the Settings screen fits on the screen", root.get_visible_rect().encloses(settings.get_node("Panel").get_global_rect()))

	# --- every key and what it is for
	var rows := []
	for a in Keys.ACTIONS:
		var action: StringName = a["action"]
		rows.append("%s: %s / %s" % [a["label"], settings.key_button(action, 0).text, settings.key_button(action, 1).text])
	print("      ", rows)
	check("every action with its keys", rows == ["Row left: A / Left", "Row right: D / Right", "Start fishing / reel in: F / Space",
		"Line down: S / Down", "Line up: W / Up", "Fish Collection: C / -", "Pull the fish (hold): Space / Up"])
	check("it says what Esc and the mouse do", (settings.get_node("Panel/VBox/Info") as Label).text.contains("Esc") \
		and (settings.get_node("Panel/VBox/Info") as Label).text.contains("mouse"))
	var bottom: Array = settings.get_node("Panel/VBox/Buttons").get_children().map(func(b): return b.text)
	check("buttons at the bottom: Save settings, Return to default settings, Cancel", bottom == ["Save settings", "Return to default settings", "Cancel"])

	# --- change Row left from A to J
	settings.key_button(&"row_left", 0).pressed.emit()
	await frames(1)
	check("click a key: it waits for the new key", settings.is_waiting() and settings.key_button(&"row_left", 0).text == "Press a key...")
	await key(KEY_J)
	check("pressing J makes J the Row left key", not settings.is_waiting() and settings.key_button(&"row_left", 0).text == "J" \
		and settings.binds[&"row_left"] == [KEY_J, KEY_LEFT])
	check("the game does not use it before Save settings", Keys.current()[&"row_left"] == [KEY_A, KEY_LEFT])
	# The same key on two boat actions: they swap.
	settings.key_button(&"row_right", 0).pressed.emit()
	await key(KEY_J)
	print("      status: ", settings.status.text)
	check("J for Row right too: Row left gets Row right's old key D (no key used twice)", settings.binds[&"row_right"] == [KEY_J, KEY_RIGHT] \
		and settings.binds[&"row_left"] == [KEY_D, KEY_LEFT] and settings.status.text.contains("Row left"))
	# Pull the fish is only used in the pop-up: it may share keys with the boat.
	settings.key_button(&"pull", 0).pressed.emit()
	await key(KEY_F)
	check("Pull the fish may use the same key as a boat action (F)", settings.binds[&"pull"] == [KEY_F, KEY_UP] and settings.binds[&"fish"] == [KEY_F, KEY_SPACE])
	# Esc while waiting keeps the old key.
	settings.key_button(&"line_up", 0).pressed.emit()
	await key(KEY_ESCAPE)
	check("Esc while it waits keeps the old key", not settings.is_waiting() and settings.binds[&"line_up"] == [KEY_W, KEY_UP] \
		and settings.key_button(&"line_up", 0).text == "W" and settings.visible)

	# --- Esc: "Save settings" or "Return to default settings"
	var dialog: Control = settings.get_node("%EscDialog")
	await key(KEY_ESCAPE)
	var dialog_buttons: Array = dialog.find_children("*", "Button", true, false).map(func(b): return b.text)
	check("Esc asks: Save settings or Return to default settings", dialog.visible and dialog_buttons == ["Save settings", "Return to default settings"])
	check("Save settings has the keyboard focus", root.gui_get_focus_owner() == settings.get_node("%DialogSave"))
	var in_dialog := true
	for code in [KEY_DOWN, KEY_DOWN, KEY_RIGHT, KEY_TAB, KEY_TAB, KEY_TAB, KEY_UP, KEY_UP, KEY_LEFT]:
		await key(code)
		var focused := root.gui_get_focus_owner()
		in_dialog = in_dialog and (focused == settings.get_node("%DialogSave") or focused == settings.get_node("%DialogDefault"))
	check("arrow keys and Tab keep the focus on the question's two buttons (not Cancel behind it)", in_dialog)
	await key(KEY_ESCAPE)
	check("Esc again goes back to the keys (nothing saved)", not dialog.visible and settings.visible and not FileAccess.file_exists(TEST_SETTINGS))

	# --- Cancel forgets the changes
	settings.get_node("%Cancel").pressed.emit()
	await frames(2)
	check("Cancel goes back to the main menu", not settings.visible and start.visible and root.gui_get_focus_owner() == menu.get_node("%btnPlay"))
	check("and forgets the changes (nothing saved)", Keys.current()[&"row_left"] == [KEY_A, KEY_LEFT] and not FileAccess.file_exists(TEST_SETTINGS))
	settings_button.pressed.emit()
	await frames(2)
	check("the keys show the game's keys again", settings.key_button(&"row_left", 0).text == "A" and settings.key_button(&"row_right", 0).text == "D")

	# --- J for Row left, then Esc -> Save settings
	settings.key_button(&"row_left", 0).pressed.emit()
	await key(KEY_J)
	await key(KEY_ESCAPE)
	await key(KEY_ENTER)   # Save settings (focused)
	await frames(2)
	var message: Label = menu.get_node("%Message")
	check("Esc + Save settings: back to the main menu, 'Settings saved.'", not settings.visible and start.visible \
		and message.visible and message.text == "Settings saved.")
	check("the game uses the new key now", Keys.current()[&"row_left"] == [KEY_J, KEY_LEFT])
	check("and it is saved", saved_keys("row_left") == [KEY_J, KEY_LEFT] and saved_keys("row_right") == [KEY_D, KEY_RIGHT])

	# --- the new key in the game: J rows left, A does nothing now
	menu.get_node("%btnPlay").pressed.emit()
	await frames(2)
	(menu.get_node("%MapButtons").get_child(0) as Button).pressed.emit()
	await frames(10)
	var body: Node2D = current_scene.get_node("Player2/CharacterBody2D")
	var x0 := body.global_position.x
	await hold(KEY_A, 60)
	var after_a := body.global_position.x
	await hold(KEY_J, 60)
	var after_j := body.global_position.x
	print("      boat x: %.1f, after A %.1f, after J %.1f" % [x0, after_a, after_j])
	check("in the map, A no longer rows", absf(after_a - x0) < 0.5)
	check("J rows left now", after_j < after_a - 10.0)
	await hold(KEY_LEFT, 30)
	check("the other Row left key (Left) still works", body.global_position.x < after_j - 3.0)

	# --- saved keys are loaded when the game starts again
	for a in Keys.ACTIONS:
		InputMap.erase_action(a["action"])
	Keys.ensure()
	check("the next game start uses the saved keys", Keys.current()[&"row_left"] == [KEY_J, KEY_LEFT] and Keys.current()[&"fish"] == [KEY_F, KEY_SPACE])

	# --- Return to default settings (bottom button): saved at once, the screen stays open
	menu = await open_menu()
	settings = menu.get_node("%Settings")
	menu.get_node("%btnSettings").pressed.emit()
	await frames(2)
	check("the Settings screen shows the saved key J", settings.key_button(&"row_left", 0).text == "J")
	settings.get_node("%DefaultSettings").pressed.emit()
	await frames(2)
	print("      status: ", settings.status.text)
	check("Return to default settings: the default keys, used and saved at once", settings.visible \
		and settings.key_button(&"row_left", 0).text == "A" and Keys.current()[&"row_left"] == [KEY_A, KEY_LEFT] \
		and saved_keys("row_left") == [KEY_A, KEY_LEFT])
	# The same from the Esc question.
	settings.key_button(&"fish", 0).pressed.emit()
	await key(KEY_G)
	await key(KEY_ESCAPE)
	settings.get_node("%DialogDefault").pressed.emit()
	await frames(2)
	check("Esc + Return to default settings: default keys again, back to the keys", settings.visible and not settings.get_node("%EscDialog").visible \
		and settings.key_button(&"fish", 0).text == "F" and Keys.current()[&"fish"] == [KEY_F, KEY_SPACE] and saved_keys("fish") == [KEY_F, KEY_SPACE])
	settings.get_node("%Cancel").pressed.emit()
	await frames(2)
	check("Cancel: back to the main menu", not settings.visible and menu.get_node("%Start").visible)

	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	print("RESULT: %d failed" % fails)
	quit(1 if fails > 0 else 0)
