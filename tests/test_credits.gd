extends SceneTree

# The Credits screen (UI/Credits.tscn = %Credits in main.tscn, since 2026-11-26): the main menu's
# Credits button (between Settings and Quit), the "Credits" tab (every entry of credits.gd's
# ENTRIES, and every picture and sound the game uses is covered by an entry), the "Licences" tab
# (the Godot Engine's MIT text, the Godot logo's licence, every part of Godot made by others and
# every licence text, all read from the engine), the keys (Up / Down / Page Up / Page Down / Home /
# End scroll, Left / Right switch the tab, Esc / Back / Enter close it; the mouse wheel is Godot's
# own, see its check), and the panel fitting the screen.
# The main menu's FishCollection gets a test save path (that never exists) before it enters the
# tree, so the real save is never read or written. Usage:
# godot --headless --fixed-fps 60 --path <project> --script tests/test_credits.gd
const Keys = preload("res://scripts/keys.gd")
const Maps = preload("res://Maps/maps.gd")
const CreditsScript = preload("res://UI/credits.gd")
const TEST_SAVE := "user://test_credits_collection.cfg"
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


# Every picture and sound the game uses: the files the scenes and resources depend on (from
# main.tscn, every map's scene and every .tres in Maps/ and Fish/types/), the res:// files named in
# the game's scripts (e.g. the obstacle pictures and the sound effects, and scenes the scripts
# preload, which are followed too), and the project icon. Tests and tools are not part of the
# game, and credits.gd only names files (its ENTRIES), so it is skipped.
func game_media() -> Array:
	var seen := {}
	var todo: Array = ["res://UI/main.tscn", "res://Fishing action/FishingPopup.tscn", "res://Fishing action/Fishing action.tscn"]
	for m in Maps.ALL:
		todo.append(m.scene_path)
	for dir in ["res://Maps/", "res://Fish/types/"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".tres"):
				todo.append(dir + f)
	var scripts: Array = []
	_find_scripts("res://", scripts)
	scripts.erase("res://UI/credits.gd")
	# Only file names in quotes (comments also name files, with other words around them).
	var file_re := RegEx.create_from_string("\"(res://[^\"\\n]+?\\.(?:png|svg|jpg|webp|mp3|wav|ogg|tscn|tres|res))\"")
	for s in scripts:
		for m in file_re.search_all(FileAccess.get_file_as_string(s)):
			todo.append(m.get_string(1))
	todo.append(String(ProjectSettings.get_setting("application/config/icon")))
	while not todo.is_empty():
		var path: String = todo.pop_back()
		if seen.has(path):
			continue
		seen[path] = true
		if path.get_extension() in ["tscn", "tres", "res"]:
			for d in ResourceLoader.get_dependencies(path):
				var p: String = d.get_slice("::", 2) if d.contains("::") else d
				if p.begins_with("uid://"):
					p = ResourceUID.get_id_path(ResourceUID.text_to_id(p))
				if p != "":
					todo.append(p)
	var media: Array = []
	for p in seen:
		if p.get_extension() in ["png", "svg", "jpg", "webp", "mp3", "wav", "ogg"]:
			media.append(p)
	media.sort()
	return media


func _find_scripts(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		if d.begins_with(".") or d in ["tests", "tools"]:
			continue
		_find_scripts(dir.path_join(d), out)


func covered(path: String) -> bool:
	for e in CreditsScript.ENTRIES:
		for f in e["files"]:
			if path == f or (String(f).ends_with("/") and path.begins_with(f)):
				return true
	return false


func _initialize() -> void:
	Keys.settings_path = "user://test_settings_none.cfg"   # default keys; never the real settings
	# The menu's FishCollection loads its save when it enters the tree: give it the test path first.
	var menu: Node = load("res://UI/main.tscn").instantiate()
	menu.get_node("FishCollection").set("save_path", TEST_SAVE)
	root.add_child(menu)
	current_scene = menu
	await frames(5)
	var screen := root.get_visible_rect()

	# --- The main menu: Play, Settings, Credits, Quit. ---
	var start: Control = menu.get_node("%Start")
	var buttons: Array = menu.get_node("UI/Screen/Start/Buttons").get_children()
	var names: Array = buttons.map(func(b): return b.text)
	print("      main menu buttons: ", names)
	check("the main menu has Play, Settings, Credits, Quit (in this order)", names == ["Play", "Settings", "Credits", "Quit"])
	var credits_button: Button = menu.get_node("%btnCredits")
	check("Credits is connected", credits_button.pressed.is_connected(Callable(menu, "_on_btn_credits_pressed")))
	var title: Control = menu.get_node("UI/Screen/Title")
	var message: Control = menu.get_node("%Message")
	var panel_rect := start.get_global_rect()
	print("      menu panel: ", panel_rect, "   title: ", title.get_global_rect(), "   message: ", message.get_global_rect())
	check("the menu panel is on the screen, below the title, above the \"Settings saved.\" line", screen.encloses(panel_rect) \
		and panel_rect.position.y >= title.get_global_rect().end.y and message.get_global_rect().position.y >= panel_rect.end.y)
	var all_in := true
	for b in buttons:
		all_in = all_in and panel_rect.encloses(b.get_global_rect())
	check("all four buttons are inside the panel", all_in)

	# --- The Credits screen opens on its "Credits" tab, focus on Back. ---
	var credits: Control = menu.get_node("%Credits")
	check("the Credits screen is hidden at first", not credits.visible)
	credits_button.pressed.emit()
	await frames(3)
	var back: Button = credits.get_node("%Back")
	var credits_text: RichTextLabel = credits.get_node("%CreditsText")
	var licences_text: RichTextLabel = credits.get_node("%LicencesText")
	check("Credits opens the Credits screen and hides the menu buttons", credits.is_visible_in_tree() and not start.visible)
	check("it opens on the \"Credits\" tab with the focus on Back", credits.current_tab() == "credits" \
		and credits_text.is_visible_in_tree() and not licences_text.visible and root.gui_get_focus_owner() == back)
	var panel: Control = credits.get_node("Panel")
	print("      credits panel: ", panel.get_global_rect())
	check("the Credits panel fits on the screen (1152x648)", screen.encloses(panel.get_global_rect()))
	check("the Credits screen has the main menu's look (blue buttons with gold borders)", \
		back.get_theme_stylebox("normal") is StyleBoxFlat and (back.get_theme_stylebox("normal") as StyleBoxFlat).border_color.is_equal_approx(Color(0.784314, 0.592157, 0.352941, 0.6)))

	# --- The credits list. ---
	var entries: Array = CreditsScript.ENTRIES
	var ok := entries.size() >= 10
	var bad: Array = []
	for e in entries:
		var needs_files: bool = e.get("section", "") in ["Pictures", "Music", "Sound effects"]
		var fine: bool = e.get("section", "") in CreditsScript.SECTIONS and e.get("what", "") != "" \
			and e.get("by", "") != "" and e.get("licence", "") != "" and e.has("files") \
			and (e["files"].size() > 0 or not needs_files)
		for f in e.get("files", []):
			var p := String(f)
			fine = fine and (DirAccess.dir_exists_absolute(p) if p.ends_with("/") else FileAccess.file_exists(p))
		if not fine:
			bad.append(e.get("what", "?"))
	if not bad.is_empty():
		print("      entries with a missing part or a missing file: ", bad)
	check("every credit (%d) has a section, what, by whom, a licence and existing files" % entries.size(), ok and bad.is_empty())
	var shown := credits_text.get_parsed_text()
	check("it starts with the game's name and \"Made by LLGODZED\" (the owner's choice)", \
		shown.begins_with(CreditsScript.GAME_TITLE + "\nMade by LLGODZED\n") and CreditsScript.MADE_BY == "LLGODZED")
	var missing: Array = []
	for e in entries:
		for k in ["what", "by", "source", "licence", "note"]:
			if e.get(k, "") != "" and not shown.contains(e[k]):
				missing.append(e[k])
	var order_ok := true
	var last := -1
	for s in CreditsScript.SECTIONS:
		var at := shown.find(s + "\n")
		order_ok = order_ok and at > last
		last = at
		if CreditsScript.SECTIONS[s] != "" and not shown.contains(CreditsScript.SECTIONS[s]):
			missing.append(CreditsScript.SECTIONS[s])
	# Each entry is shown under its own section: before the next section's heading.
	var keys: Array = CreditsScript.SECTIONS.keys()
	for e in entries:
		var i: int = keys.find(e["section"])
		var at := shown.find(e["what"])
		var from := shown.find(keys[i] + "\n")
		var to := shown.find(keys[i + 1] + "\n") if i + 1 < keys.size() else shown.length()
		if at < from or at > to:
			order_ok = false
	if not missing.is_empty():
		print("      not shown: ", missing)
	check("the Credits tab shows every credit (what, by, website, licence, note) under its section, in order", missing.is_empty() and order_ok)
	check("the AI help with the code is not mentioned (the owner's choice)", not shown.contains("Claude") and not shown.contains("Anthropic"))
	var media := game_media()
	var uncovered: Array = media.filter(func(p): return not covered(p))
	print("      the game uses %d picture / sound files" % media.size())
	if not uncovered.is_empty():
		print("      not credited: ", uncovered)
	check("every picture and sound the game uses (%d files, incl. the icon, the obstacles and the sound effects) has a credit" % media.size(), \
		media.size() >= 98 and uncovered.is_empty())

	# --- Scrolling the credits. ---
	var bar := credits_text.get_v_scroll_bar()
	check("the credits are longer than the box, so it scrolls", bar.max_value > bar.page + 50.0)
	await key(KEY_DOWN)
	var after_down: float = credits.scroll_position()
	await key(KEY_UP)
	check("Down scrolls down %d px, Up back to the top" % int(after_down), after_down > 20.0 and credits.scroll_position() == 0.0)
	await key(KEY_PAGEDOWN)
	var after_page: float = credits.scroll_position()
	check("Page Down scrolls about one box height", after_page > bar.page * 0.6)
	await key(KEY_END)
	check("End goes to the bottom", is_equal_approx(credits.scroll_position(), bar.max_value - bar.page))
	await key(KEY_HOME)
	check("Home goes back to the top", credits.scroll_position() == 0.0)
	# The mouse wheel: Godot's RichTextLabel scrolls itself when the wheel turns over it. A headless
	# run gets no mouse events (the window never has the mouse), so check what that needs: the
	# box takes the mouse, its scrolling is on, and no other control of the panel covers it.
	var blocked := false
	for c in panel.find_children("*", "Control", true, false):
		if c != credits_text and c.is_visible_in_tree() and c.mouse_filter != Control.MOUSE_FILTER_IGNORE \
				and not c.is_ancestor_of(credits_text) and not credits_text.is_ancestor_of(c) \
				and c.get_global_rect().intersects(credits_text.get_global_rect()):
			print("      over the text: ", c.get_path())
			blocked = true
	check("the mouse wheel can scroll the text (the box takes the mouse, scrolling on, nothing covers it)", \
		credits_text.mouse_filter == Control.MOUSE_FILTER_STOP and credits_text.scroll_active and not blocked)
	check("the keys never moved the focus away from Back", root.gui_get_focus_owner() == back and credits.visible)

	# --- The "Licences" tab. ---
	var t0 := Time.get_ticks_msec()
	await key(KEY_RIGHT)
	var build_ms := Time.get_ticks_msec() - t0
	print("      the Licences tab was written in %d ms" % build_ms)
	check("Right shows the \"Licences\" tab", credits.current_tab() == "licences" and licences_text.is_visible_in_tree() \
		and not credits_text.visible and credits.get_node("%TabLicences").button_pressed and not credits.get_node("%TabCredits").button_pressed)
	check("the Licences tab is ready quickly (under 1.5 s)", build_ms < 1500)
	var lic := licences_text.get_parsed_text()
	var godot_text := Engine.get_license_text().strip_edges()
	check("it shows Godot's MIT licence text, word for word, after the line the Godot docs ask for", lic.contains(godot_text) \
		and lic.contains("This game uses Godot Engine, available under the following license:") \
		and lic.contains("Permission is hereby granted, free of charge") and lic.contains("Godot Engine contributors"))
	check("it shows the Godot logo's licence (the game's icon): Andrea Calabró, CC BY 4.0", lic.contains("Andrea Calabró") \
		and lic.contains("CC BY 4.0") and lic.contains("creativecommons.org/licenses/by/4.0"))
	var parts_missing: Array = []
	var count := 0
	for c in Engine.get_copyright_info():
		if c["name"] == "Godot Engine":
			continue
		count += 1
		if not lic.contains(String(c["name"]) + "\n"):
			parts_missing.append(c["name"])
		for part in c["parts"]:
			if not lic.contains("Licence: " + String(part["license"])):
				parts_missing.append(c["name"] + " licence")
	check("it names all %d parts of Godot made by others, with their licence" % count, count > 50 and parts_missing.is_empty())
	var texts: Dictionary = Engine.get_license_info()
	var texts_missing: Array = []
	for n in texts:
		if not (lic.contains(String(n) + "\n") and lic.contains(String(texts[n]).strip_edges().substr(0, 200))):
			texts_missing.append(n)
	check("it has every licence text (%d)" % texts.size(), texts.size() > 10 and texts_missing.is_empty())
	var lbar := licences_text.get_v_scroll_bar()
	await key(KEY_END)
	check("the licences scroll too (End: the bottom)", lbar.max_value > lbar.page * 10 \
		and is_equal_approx(credits.scroll_position(), lbar.max_value - lbar.page))
	await key(KEY_LEFT)
	check("Left shows the \"Credits\" tab again (still at the top)", credits.current_tab() == "credits" \
		and credits_text.is_visible_in_tree() and credits.scroll_position() == 0.0)
	credits.get_node("%TabLicences").pressed.emit()
	await frames(2)
	check("clicking the Licences tab shows it, the focus stays on Back", credits.current_tab() == "licences" and root.gui_get_focus_owner() == back)
	credits.get_node("%TabCredits").pressed.emit()
	await frames(2)
	check("clicking the Credits tab shows it", credits.current_tab() == "credits")

	# --- Closing. ---
	await key(KEY_END)   # both texts away from the top (the Licences one is still at its bottom)
	check("before closing, both texts are scrolled down", credits.scroll_position() > 0.0 \
		and licences_text.get_v_scroll_bar().value > 0.0)
	await key(KEY_ESCAPE)
	check("Esc closes it: the menu buttons again, the focus on Credits", not credits.visible and start.is_visible_in_tree() \
		and root.gui_get_focus_owner() == credits_button and not menu.get_node("%MapChoice").visible)
	await key(KEY_ENTER)   # Enter on the focused Credits button opens it again
	await frames(2)
	check("Enter on the Credits button opens it again, on the Credits tab, both texts at the top", credits.visible \
		and credits.current_tab() == "credits" and credits.scroll_position() == 0.0 \
		and licences_text.get_v_scroll_bar().value == 0.0 and root.gui_get_focus_owner() == back)
	await key(KEY_RIGHT)
	await key(KEY_ENTER)   # Enter presses Back
	await frames(2)
	check("Enter presses Back: closed", not credits.visible and start.is_visible_in_tree() and root.gui_get_focus_owner() == credits_button)
	credits_button.pressed.emit()
	await frames(2)
	check("it opens on the Credits tab again (not where it was left)", credits.visible and credits.current_tab() == "credits")
	back.pressed.emit()
	await frames(2)
	check("Back closes it", not credits.visible and start.is_visible_in_tree())
	await key(KEY_ESCAPE)
	check("Esc in the main menu itself does nothing to it", not credits.visible and start.is_visible_in_tree())

	# --- The scene on its own (the scene sweep runs it like this). ---
	var alone: Control = load("res://UI/Credits.tscn").instantiate()
	root.add_child(alone)
	await frames(2)
	check("UI/Credits.tscn works on its own (Credits tab written)", alone.get_node("%CreditsText").get_parsed_text().contains(entries[0]["what"]))
	alone.queue_free()
	await frames(2)

	check("the test save was never written", not FileAccess.file_exists(TEST_SAVE))
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	print("RESULT: %d failed" % fails)
	quit(1 if fails > 0 else 0)
