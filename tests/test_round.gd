extends SceneTree

# A round of a map (the 2026-11-23 rules):
# 1. The fish of each map: Map 1 has 10 kinds with the first fish pictures (1 Fisherman/fish
#    icon/sprites), Map 2 15 saltwater kinds, Map 3 15 freshwater kinds (+ the Eel); no kind lives
#    in two maps; 5 rare kinds per map. Round 6 / 8 / 10 minutes, at most 10 / 15 / 15 fish.
# 2. When the fish come (FishSpawner): no fish at the start; every normal kind once a minute (in
#    the first minute one after another); no rare fish before 3:00, then every rare kind once
#    every 30 s ("Rare fish spawn" for each); the round time stops while the game is paused; a
#    fish that is due while the water is full waits for room.
# 3. The Map 1 tutorial: 6 notices, 3/3/5/5/4/4 s (24 s; the 5th about the obstacles), with the
#    keys of the Settings screen; the
#    clock and the fish wait for it; you can row meanwhile; Enter = next notice, Skip = end; it
#    waits while the game is paused. Map 2 and Map 3 have no tutorial. It shows once each time the
#    game is opened (not on Try Again / Map 1 again), and never once Map 1 was finished.
# 4. The Paused menu: Continue, Settings (the key binds, with the menu's blue/gold buttons; Save
#    settings / Cancel come back to Paused, the new keys work at once), Return to Title Screen.
# 5. A finished map whose kinds were changed later starts a round again and can be finished again
#    (the next map stays open); no Paused just before the map-finished notice.
# 6. "Rare fish spawn" only for rare kinds not caught yet in this map (none in a finished map).
# Uses a test save and a test settings file (deleted at the end), never the real ones.
# Usage: godot --headless --fixed-fps 60 --path <project> --script tests/test_round.gd
const TEST_SAVE := "user://test_round_collection.cfg"
const TEST_SETTINGS := "user://test_round_settings.cfg"
const Maps = preload("res://Maps/maps.gd")
const FishTypes = preload("res://Fish/fish_types.gd")
const Keys = preload("res://scripts/keys.gd")
const Tutorial = preload("res://UI/tutorial.gd")
const IDLE := 1

var fails := 0
var spawns := []        # [round time, kind] for every new fish (part 2)
var rare_signals := []  # kinds of "rare fish spawn" signals (part 2)
var free_new_fish := true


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


func _on_node_added(node: Node) -> void:
	if node.name == "FishCollection" and "save_path" in node:
		node.set("save_path", TEST_SAVE)


func add_map(m: Resource) -> Node:
	var world: Node = load(m.scene_path).instantiate()
	root.add_child(world)
	await frames(3)
	return world


func remove_map(world: Node) -> void:
	root.remove_child(world)
	world.queue_free()
	await frames(3)


func _initialize() -> void:
	Keys.settings_path = TEST_SETTINGS   # never the real settings
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	node_added.connect(_on_node_added)   # every FishCollection saves to the test file
	Keys.ensure()
	check_fish_of_the_maps()
	await check_spawn_times()
	await check_full_water()
	await check_tutorial()
	await check_changed_finished_map()
	await check_rare_notice()
	await check_pause_menu()
	Keys.apply(Keys.defaults())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	print("RESULT: %d failed" % fails)
	quit(1 if fails > 0 else 0)


# --- 1. The fish of each map -----------------------------------------------------------------

func check_fish_of_the_maps() -> void:
	var want := {"map1": [10, "res://1 Fisherman/fish icon/sprites/", 360.0, 10],
		"map2": [15, "res://4 Icons/Saltwater Fish/", 480.0, 15],
		"map3": [15, "res://4 Icons/Freshwater Fish/", 600.0, 15]}
	var seen := {}
	var in_two := []
	for m in Maps.ALL:
		var w: Array = want[m.map_id]
		var kinds: Array = m.fish_types
		var rare: Array = kinds.filter(func(k): return FishTypes.is_rare(k))
		var from_folder: Array = kinds.filter(func(k): return k.icon != null and k.icon.resource_path.begins_with(w[1]))
		print("   %s: %d kinds, rare: %s" % [m.display_name, kinds.size(), ", ".join(rare.map(func(k): return k.item_name))])
		check("%s: %d kinds, 5 of them rare" % [m.display_name, w[0]], kinds.size() == w[0] and rare.size() == 5)
		# Map 3 also has the Eel (from the Saltwater folder: eels live in rivers too).
		check("%s: the icons come from %s" % [m.display_name, w[1]], from_folder.size() >= w[0] - (1 if m.map_id == "map3" else 0) \
			and kinds.all(func(k): return k.icon != null and (k.icon.resource_path.begins_with(w[1]) \
			or k.icon.resource_path.begins_with("res://4 Icons/"))))
		check("%s: %d-minute round, at most %d fish at once, no fish at the start" % [m.display_name, int(w[2] / 60.0), w[3]], \
			is_equal_approx(m.time_limit, w[2]) and m.max_fish == w[3] and m.start_fish == 0)
		check("%s: every normal kind once a minute, rare kinds after 3:00 every 30 s" % m.display_name, \
			is_equal_approx(m.normal_interval, 60.0) and is_equal_approx(m.rare_start_time, 180.0) and is_equal_approx(m.rare_interval, 30.0))
		for k in kinds:
			if seen.has(k):
				in_two.append(k.item_name)
			seen[k] = true
	check("no kind of fish lives in two maps " + str(in_two), in_two.is_empty())
	var names := {}
	for k in FishTypes.ALL:
		names[k.item_name] = true
	check("FishTypes.ALL = the 40 kinds of the 3 maps, every name different", FishTypes.ALL.size() == 40 \
		and seen.size() == 40 and FishTypes.ALL.all(func(k): return seen.has(k)) and names.size() == 40)
	var m1: Resource = Maps.by_id("map1")
	check("Map 1's Fishing action is easier (meter +5 / -1; Map 2 and 3: +4 / -2)", is_equal_approx(m1.catch_gain_per_tick, 5.0) \
		and is_equal_approx(m1.catch_loss_per_tick, 1.0) and is_equal_approx(Maps.by_id("map2").catch_gain_per_tick, 4.0) \
		and is_equal_approx(Maps.by_id("map3").catch_loss_per_tick, 2.0))


# --- 2. When the fish come -------------------------------------------------------------------

func _on_child_entered(node: Node, spawner: Node) -> void:
	if node.get("fish_data") == null:
		return
	spawns.append([spawner.round_time(), node.fish_data])
	if free_new_fish:
		node.queue_free.call_deferred()   # so the water never gets full in this part


func _on_rare(kind: ItemData, _from_left: bool) -> void:
	rare_signals.append(kind)


func check_spawn_times() -> void:
	var m: Resource = Maps.by_id("map2")
	var world := await add_map(m)
	var spawner: Node = world.get_node("FishSpawner")
	var timer: Node = world.get_node("MapTimer")
	check("Map 2: no tutorial, the clock runs from the start", not world.has_node("Tutorial") and not timer.is_held() \
		and not spawner.is_held())
	check("Map 2: no fish at the start", spawner.get_fish().is_empty())
	spawns.clear()
	rare_signals.clear()
	spawner.child_entered_tree.connect(_on_child_entered.bind(spawner))
	spawner.rare_fish_appeared.connect(_on_rare)
	var paused_ok := true
	var guard := 0
	while spawner.round_time() < 275.0 and guard < 60 * 300:
		await process_frame
		guard += 1
		if guard == 60 * 30:
			# Paused (Esc, Collection screen): the round time stops and no fish come.
			paused = true
			var t0: float = spawner.round_time()
			var n0 := spawns.size()
			await frames(180)
			paused_ok = spawner.round_time() == t0 and spawns.size() == n0
			paused = false
	spawner.child_entered_tree.disconnect(_on_child_entered)
	check("the round time stops while the game is paused (no new fish then)", paused_ok)
	var by_kind := {}
	for s in spawns:
		if not by_kind.has(s[1]):
			by_kind[s[1]] = []
		by_kind[s[1]].append(s[0])
	var normal: Array = m.fish_types.filter(func(k): return not FishTypes.is_rare(k))
	var rare: Array = m.fish_types.filter(func(k): return FishTypes.is_rare(k))
	var first_times := []
	var gaps_ok := true
	var gap_text := []
	for k in normal:
		var times: Array = by_kind.get(k, [])
		if times.is_empty():
			gaps_ok = false
			gap_text.append("%s never came" % k.item_name)
			continue
		first_times.append(times[0])
		for i in range(1, times.size()):
			var gap: float = times[i] - times[i - 1]
			if gap < 59.8 or gap > 60.5:
				gaps_ok = false
				gap_text.append("%s %.1f s" % [k.item_name, gap])
	first_times.sort()
	print("   Map 2 first normal fish at: %s" % ", ".join(first_times.map(func(t): return "%.1f" % t)))
	check("the first fish comes about 1 s after the start", not first_times.is_empty() and first_times[0] > 0.8 and first_times[0] < 1.5)
	var spread_ok := first_times.size() == 10
	for i in range(1, first_times.size()):
		spread_ok = spread_ok and absf(first_times[i] - first_times[i - 1] - 6.0) < 0.5
	check("in the first minute the 10 normal kinds come one after another (every 6 s), not all at once", spread_ok \
		and first_times.back() < 61.0)
	check("then every normal kind comes once every minute " + str(gap_text), gaps_ok \
		and normal.all(func(k): return by_kind.get(k, []).size() >= 3))
	var rare_first := []
	var rare_ok := true
	var rare_text := []
	var early := []
	for k in rare:
		var times: Array = by_kind.get(k, [])
		if times.is_empty():
			rare_ok = false
			rare_text.append("%s never came" % k.item_name)
			continue
		rare_first.append(times[0])
		if times[0] < 179.9:
			early.append("%s at %.1f" % [k.item_name, times[0]])
		for i in range(1, times.size()):
			var gap: float = times[i] - times[i - 1]
			if gap < 29.8 or gap > 30.5:
				rare_ok = false
				rare_text.append("%s %.1f s" % [k.item_name, gap])
		rare_ok = rare_ok and times.size() >= 3
	rare_first.sort()
	print("   Map 2 first rare fish at: %s" % ", ".join(rare_first.map(func(t): return "%.1f" % t)))
	check("no rare fish before 3:00 " + str(early), early.is_empty())
	check("the 5 rare kinds come right after 3:00 (3:00 .. 3:30), one after another", rare_first.size() == 5 \
		and rare_first[0] < 180.5 and rare_first.back() < 210.0)
	check("then every rare kind comes once every 30 s " + str(rare_text), rare_ok)
	var rare_spawns := spawns.filter(func(s): return FishTypes.is_rare(s[1])).size()
	check("the spawner signals every rare fish (for 'Rare fish spawn'), never a normal one (%d rare fish, %d signals)" % [rare_spawns, rare_signals.size()], \
		rare_signals.size() == rare_spawns and rare_signals.all(func(k): return FishTypes.is_rare(k)))
	check("only Map 2's kinds come in Map 2", spawns.all(func(s): return m.fish_types.has(s[1])))
	await remove_map(world)


# A fish that is due while the water is full waits, and comes as soon as there is room.
func check_full_water() -> void:
	var world := await add_map(Maps.by_id("map3"))
	var spawner: Node = world.get_node("FishSpawner")
	spawner.max_fish = 3
	spawner.normal_interval = 0.5
	spawner.rare_start_time = 0.0
	spawner.rare_interval = 0.5
	spawner.plan_round()
	var most := 0
	for i in 180:
		await process_frame
		most = maxi(most, spawner.get_fish().size())
	check("the water fills up to max_fish and never more (3 here)", most == 3 and spawner.get_fish().size() == 3)
	var gone: Node = spawner.get_fish()[0]
	gone.queue_free()
	await frames(2)
	var refilled: bool = await wait_until(func(): return spawner.get_fish().size() == 3, 30)
	check("when a fish leaves, a waiting fish comes in at once (within 0.5 s)", refilled)
	await remove_map(world)


# --- 3. The Map 1 tutorial ---------------------------------------------------------------------

func check_tutorial() -> void:
	Tutorial.enabled = true
	Tutorial.shown_this_run = false   # as when the game has just been opened
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))   # Map 1 not finished
	var m1: Resource = Maps.by_id("map1")
	var world := await add_map(m1)
	var tut: CanvasLayer = world.get_node("Tutorial")
	var timer: Node = world.get_node("MapTimer")
	var spawner: Node = world.get_node("FishSpawner")
	var body: Node = world.get_node("Player2/CharacterBody2D")
	check("Map 1 starts with the tutorial: notice 1 of 6 shown (24 s in all)", tut.is_running() and tut.visible \
		and tut.current_step() == 0 and tut.step_count() == 6 and is_equal_approx(tut.total_time(), 24.0))
	var title: Label = tut.get_node("%Title")
	var text: Label = tut.get_node("%Text")
	print("   tutorial 1: %s / %s" % [title.text, text.text.replace("\n", " | ")])
	check("notice 1 says: catch all 10 kinds; the clock starts after the tutorial", title.text == "Welcome to Map 1!" \
		and text.text.contains("10 kinds") and text.text.contains("clock starts"))
	var all_text := " ".join(tut.steps().map(func(s): return s[0] + " " + s[1]))
	check("the notices name every key with what it does (default keys)", all_text.contains("A / Left: row left") \
		and all_text.contains("D / Right: row right") and all_text.contains("F / Space: drop the line (press again: reel in)") \
		and all_text.contains("S / Down: line down") and all_text.contains("W / Up: line up") \
		and all_text.contains("You have 10 seconds") and all_text.contains("hold Space / Up or the mouse button") \
		and all_text.contains("C: Fish Collection") and all_text.contains("Esc: pause") and all_text.contains("gold outline") \
		and all_text.contains("after 3 minutes"))
	var junk: Array = tut.steps()[4]
	print("   tutorial 5: %s / %s" % [junk[0], junk[1].replace("\n", " | ")])
	check("notice 5 warns about the obstacles: boots, shoes and tires; the hook gets stuck for 2 s, cast again", \
		junk[0] == "Watch out for junk!" and junk[1].contains("Old boots, shoes and tires") \
		and junk[1].contains("gets stuck for 2 seconds") and junk[1].contains("cast again") and tut.steps()[5][0] == "Rare fish")
	check("the longer notices get more time: 3, 3, 5, 5, 4, 4 s", tut.step_times == [3.0, 3.0, 5.0, 5.0, 4.0, 4.0])
	var hud: Node = world.get_node("FishHUD")
	check("the counter shows only its top line meanwhile (the notice never covers its fish rows)", hud._compact)
	var panel: Control = tut.get_node("Panel")
	var widths := []
	for i in tut.step_count():
		tut._show_step(i)
		await frames(2)
		widths.append(roundi(panel.get_global_rect().size.x))
	tut._show_step(0)
	await frames(1)
	var r := panel.get_global_rect()
	print("   tutorial panel %s, widths of the 5 notices %s" % [r, widths])
	check("the notice is at the top middle of the screen, under the counter and the timer", absf(r.get_center().x - 576.0) < 2.0 \
		and r.position.y >= 70.0 and r.end.y <= 250.0)
	check("every notice fits the same 720 px panel (long lines wrap, the panel does not grow)", \
		widths.size() == 6 and widths.all(func(w): return w == 720))
	await frames(300)   # 5 s
	check("while it is shown the clock waits (6:00) and no fish come", timer.is_held() and timer.time_left() == 360.0 \
		and spawner.is_held() and spawner.round_time() == 0.0 and spawner.get_fish().is_empty())
	check("after 3 s the second notice: rowing", tut.current_step() == 1 and title.text == "Row the boat")
	var x0: float = body.global_position.x
	Input.action_press("row_left")
	await frames(60)
	Input.action_release("row_left")
	check("you can already row during the tutorial", body.global_position.x < x0 - 5.0)
	tut._show_step(1)   # a notice with its full time (not one that is just ending)
	await frames(2)
	paused = true
	var step_at: int = tut.current_step()
	var left_at: float = tut._step_left
	await frames(300)
	check("it waits while the game is paused", tut.current_step() == step_at and tut._step_left == left_at and tut.is_running())
	paused = false
	await key(KEY_ENTER)
	check("Enter shows the next notice at once", tut.current_step() == step_at + 1)
	await key(KEY_BACKSPACE)
	check("Backspace shows the notice before again, with its full time", tut.current_step() == step_at \
		and absf(tut._step_left - tut.step_time(step_at)) < 0.05)
	check("the panel says so: 'Enter: next   Backspace: back'", tut.get_node("%NextHint").text.contains("Enter: next") \
		and tut.get_node("%NextHint").text.contains("Backspace: back"))
	# Keys changed in Settings: the notices show the new keys.
	var binds := Keys.defaults()
	binds[&"row_left"] = [KEY_J, KEY_NONE]
	Keys.apply(binds)
	call_group("key_hints", "refresh_keys")
	check("with other keys the notices show them (Row left = J)", tut.steps()[1][1].contains("J: row left"))
	# Enter as a game key (Start fishing = Enter): it fishes, it does not change the notice.
	binds = Keys.defaults()
	binds[&"fish"] = [KEY_ENTER, KEY_SPACE]
	Keys.apply(binds)
	call_group("key_hints", "refresh_keys")
	await wait_until(func(): return body.state == IDLE, 300)
	var step_now: int = tut.current_step()
	await key(KEY_ENTER)
	await frames(2)
	check("when Enter is a game key (Fish = Enter) it does that, not 'next' (and the panel does not say Enter: next)", \
		tut.current_step() == step_now and body.state == 2 and not tut.get_node("%NextHint").text.contains("Enter"))
	body.reel_in()
	Keys.apply(Keys.defaults())
	call_group("key_hints", "refresh_keys")
	await remove_map(world)

	# Map 1 again while the game is still open (chosen again in the menu): no tutorial now.
	check("it was noted that the tutorial has been shown (until the game is closed)", Tutorial.shown_this_run)
	world = await add_map(m1)
	tut = world.get_node("Tutorial")
	timer = world.get_node("MapTimer")
	spawner = world.get_node("FishSpawner")
	await frames(120)
	check("Map 1 again while the game is still open: no tutorial, the clock and the fish start at once", \
		not tut.is_running() and not tut.visible and not timer.is_held() and timer.time_left() < 359.0 \
		and not spawner.is_held() and spawner.get_fish().size() >= 1 and not world.get_node("FishHUD")._compact)
	await remove_map(world)
	# Try Again (Time's Up) reloads the map: no tutorial either.
	change_scene_to_file(m1.scene_path)
	await frames(10)
	current_scene.get_node("MapTimer").try_again()
	await frames(10)
	tut = current_scene.get_node("Tutorial")
	check("after Try Again: no tutorial (same game), the clock runs", current_scene.scene_file_path == m1.scene_path \
		and not tut.is_running() and not current_scene.get_node("MapTimer").is_held())
	var old_scene := current_scene
	unload_current_scene()
	await frames(3)
	check("(the map is closed again)", current_scene == null and not is_instance_valid(old_scene))

	# The game opened again, Map 1 still not finished: the tutorial shows again. The whole
	# tutorial lasts 24 s, then the round starts: the clock runs and the fish come.
	Tutorial.shown_this_run = false   # a new start of the game
	world = await add_map(m1)
	tut = world.get_node("Tutorial")
	timer = world.get_node("MapTimer")
	spawner = world.get_node("FishSpawner")
	check("the game opened again, Map 1 not finished yet: the tutorial shows again", tut.is_running() and tut.visible \
		and tut.current_step() == 0 and timer.is_held())
	var waited := 3
	while tut.is_running() and waited < 60 * 30:
		await process_frame
		waited += 1
	print("   tutorial ended after %.2f s" % (waited / 60.0))
	check("the tutorial ends by itself after 24 s", not tut.is_running() and not tut.visible and absf(waited / 60.0 - 24.0) < 0.2)
	check("then the counter shows its fish rows again (not compact)", not world.get_node("FishHUD")._compact)
	await frames(120)
	check("then the round starts: the clock counts down from 6:00", not timer.is_held() and timer.time_left() < 359.0 \
		and timer.time_left() > 357.0)
	check("and the first fish comes in (about 1 s after the tutorial)", not spawner.is_held() and spawner.get_fish().size() >= 1)
	await remove_map(world)

	# Skip ends it at once.
	Tutorial.shown_this_run = false
	world = await add_map(m1)
	tut = world.get_node("Tutorial")
	timer = world.get_node("MapTimer")
	tut.get_node("%Skip").pressed.emit()
	await frames(60)
	check("Skip tutorial ends it at once and the round starts", not tut.is_running() and not tut.visible \
		and not timer.is_held() and timer.time_left() < 360.0)
	await remove_map(world)

	# Map 1 finished once (the save): no tutorial, also the first time after the game was opened.
	# Also when Map 1's kinds were changed after it was finished (not "finished" any more, but the
	# player knows how to play).
	for kinds_now in [true, false]:
		var save := ConfigFile.new()
		if kinds_now:
			for k in m1.fish_types:
				save.set_value("map1", k.resource_path.get_file().get_basename(), 1)
		save.set_value("progress", "completed", ["map1"])
		save.save(TEST_SAVE)
		Tutorial.shown_this_run = false
		world = await add_map(m1)
		tut = world.get_node("Tutorial")
		timer = world.get_node("MapTimer")
		var coll: Node = world.get_node("FishCollection")
		await frames(2)
		check("Map 1 finished once%s: no tutorial, the clock runs from the start" \
			% ("" if kinds_now else " (with other kinds than now)"), coll.was_finished_once("map1") \
			and coll.is_completed("map1") == kinds_now and not tut.is_running() and not tut.visible and not timer.is_held() \
			and not world.get_node("FishSpawner").is_held())
		await remove_map(world)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	Tutorial.enabled = false


# --- 5. A finished map whose kinds were changed later (the owner's Map 1 on 2026-11-23) ---------
#        + no "Paused" in the moment before the map-finished notice.

func check_changed_finished_map() -> void:
	var old := ConfigFile.new()
	for id in ["sardine", "minnow", "swordfish", "atlantic_salmon", "common_carp", "mackerel", "northern_pike"]:
		old.set_value("map1", id, 2)
	old.set_value("progress", "completed", ["map1"])
	old.save(TEST_SAVE)
	var m1: Resource = Maps.by_id("map1")
	var world := await add_map(m1)
	var coll: Node = world.get_node("FishCollection")
	var hud: Node = world.get_node("FishHUD")
	var done: CanvasLayer = world.get_node("MapComplete")
	var pause_menu: CanvasLayer = world.get_node("PauseMenu")
	check("a map finished with other kinds than it has now is not finished any more (old Map 1 save: 4 of the new 10)", \
		coll.was_finished_once("map1") and not coll.is_completed("map1"))
	check("...but the next map stays open", coll.is_unlocked("map2") and not coll.is_unlocked("map3"))
	check("...and a new round starts there (empty collection, Kinds 0/10)", coll.get_kinds_caught() == 0 \
		and hud.kinds_label.text == "Kinds 0/10")
	var fake := Node.new()
	fake.add_to_group("fishing_popup")   # the catch notice is still open
	root.add_child(fake)
	for k in m1.fish_types:
		coll.add_fish(k)
	check("catching all 10 kinds finishes it again (the Congratulations notice comes)", coll.is_completed("map1") \
		and done.is_waiting())
	var cfg := ConfigFile.new()
	cfg.load(TEST_SAVE)
	check("saved: Map 1 once in the finished list, its new catches, the old kinds gone", \
		Array(cfg.get_value("progress", "completed", [])) == ["map1"] and int(cfg.get_value("map1", "bream", 0)) == 1 \
		and not cfg.has_section_key("map1", "sardine"))
	await key(KEY_ESCAPE)
	check("Esc in the moment before the Congratulations notice does not open Paused (Return to Title would skip it)", \
		not pause_menu.is_open() and not paused)
	fake.queue_free()
	var shown: bool = await wait_until(func(): return done.is_open(), 120)
	check("then the notice comes", shown and paused)
	await remove_map(world)
	paused = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))


# --- 6. "Rare fish spawn" only for rare kinds not caught yet --------------------------------------

func check_rare_notice() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	var m2: Resource = Maps.by_id("map2")
	var rare: Array = m2.fish_types.filter(func(k): return FishTypes.is_rare(k))
	# Map 2 is open in this save (Map 1 finished), not finished: its round starts empty.
	var save := ConfigFile.new()
	for k in Maps.by_id("map1").fish_types:
		save.set_value("map1", k.resource_path.get_file().get_basename(), 1)
	save.set_value("progress", "completed", ["map1"])
	save.save(TEST_SAVE)
	var world := await add_map(m2)
	var spawner: Node = world.get_node("FishSpawner")
	var coll: Node = world.get_node("FishCollection")
	var hud: Node = world.get_node("FishHUD")
	var notice: Control = hud.rare_notice
	var rare_name: Label = notice.get_node("HBox/VBox/Name")
	spawner.hold()   # no other fish come meanwhile
	spawner._spawn_at_side(rare[0])
	await frames(20)
	check("a rare kind you have not caught yet: 'Rare fish spawn' with its name", notice.visible \
		and rare_name.text.begins_with(rare[0].item_name))
	await wait_until(func(): return not notice.visible, 300)
	coll.add_fish(rare[0])   # caught (the test save)
	spawner._spawn_at_side(rare[0])
	await frames(20)
	check("the same rare kind again after you caught it: no notice", not notice.visible)
	spawner._spawn_at_side(rare[1])
	await frames(20)
	check("another rare kind not caught yet: the notice again", notice.visible and rare_name.text.begins_with(rare[1].item_name))
	await wait_until(func(): return not notice.visible, 300)
	# Rare fish already in the water (start fish): only the kinds not caught yet are named.
	var mid := Vector2(576, 500)
	var caught_fish: Node = spawner.spawn(rare[0], mid)
	var new_fish: Node = spawner.spawn(rare[2], mid)
	hud.show_rare_in_water([caught_fish, new_fish])
	await frames(20)
	check("rare fish in the water: only the kind not caught yet is named", notice.visible \
		and rare_name.text == "%s - in the water" % rare[2].item_name)
	await wait_until(func(): return not notice.visible, 300)
	hud.show_rare_in_water([caught_fish])
	await frames(20)
	check("only caught kinds in the water: no notice", not notice.visible)
	await remove_map(world)

	# A finished map keeps its catches: every rare kind is caught there, so no rare notices.
	for k in m2.fish_types:
		save.set_value("map2", k.resource_path.get_file().get_basename(), 1)
	save.set_value("progress", "completed", ["map1", "map2"])
	save.save(TEST_SAVE)
	world = await add_map(m2)
	spawner = world.get_node("FishSpawner")
	notice = world.get_node("FishHUD").rare_notice
	spawner.hold()
	var shown := false
	for k in rare:
		spawner._spawn_at_side(k)
		await frames(5)
		shown = shown or notice.visible
	check("a finished map (all its kinds caught): no 'Rare fish spawn' for any rare kind", \
		world.get_node("FishCollection").is_completed("map2") and not shown)
	await remove_map(world)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))


# --- 4. The Paused menu: Continue, Settings, Return to Title Screen ------------------------------

func check_pause_menu() -> void:
	change_scene_to_file("res://Maps/Map2.tscn")
	await frames(10)
	var world := current_scene
	var pause_menu: CanvasLayer = world.get_node("PauseMenu")
	var panel: Control = pause_menu.get_node("Panel")
	var settings_button: Button = pause_menu.get_node("Panel/VBox/Settings")
	var title_button: Button = pause_menu.get_node("Panel/VBox/TitleScreen")
	var message: Label = pause_menu.get_node("Panel/VBox/Message")
	var settings: Control = pause_menu.get_node("SettingsMenu")
	var hud: Node = world.get_node("FishHUD")
	var body: Node = world.get_node("Player2/CharacterBody2D")
	await key(KEY_ESCAPE)
	check("Esc: Paused with Continue, Settings and Return to Title Screen", paused and pause_menu.is_open() and panel.visible \
		and settings_button.text == "Settings" and title_button.text == "Return to Title Screen" and not settings.visible)
	settings_button.pressed.emit()
	await frames(2)
	check("Settings: the key binds screen, the game stays paused", settings.visible and not panel.visible and paused \
		and pause_menu.is_settings_open())
	var save_style := settings.get_node("%SaveSettings").get_theme_stylebox("normal") as StyleBoxFlat
	check("it has the main menu's blue buttons with gold borders (its own theme)", settings.theme != null \
		and save_style != null and save_style.border_color.is_equal_approx(Color(0.784314, 0.592157, 0.352941, 0.6)))
	await key(KEY_ESCAPE)
	check("Esc in Settings asks 'Save settings / Return to default settings' (Paused stays open)", \
		settings.get_node("%EscDialog").visible and settings.visible and pause_menu.is_open() and paused)
	await key(KEY_ESCAPE)
	check("Esc again: back to the keys", not settings.get_node("%EscDialog").visible and settings.visible and paused)
	settings.get_node("%Cancel").pressed.emit()
	await frames(2)
	check("Cancel: back to Paused (Settings has the keyboard focus)", not settings.visible and panel.visible and paused \
		and root.gui_get_focus_owner() == settings_button and not message.visible)
	settings_button.pressed.emit()
	await frames(2)
	settings.set_key(&"row_left", 0, KEY_J)
	settings.set_key(&"collection", 0, KEY_G)
	settings.get_node("%SaveSettings").pressed.emit()
	await frames(2)
	check("Save settings: back to Paused with 'Settings saved.'", not settings.visible and panel.visible and paused \
		and message.visible and message.text == "Settings saved.")
	check("the new keys are saved and used at once (Row left J, Collection G)", Keys.current()[&"row_left"][0] == KEY_J \
		and Keys.load_saved()[&"collection"][0] == KEY_G)
	check("the Collection button shows the new key", hud.collection_button.text == "Collection (G)")
	pause_menu.get_node("Panel/VBox/Continue").pressed.emit()
	await frames(2)
	check("Continue: the game goes on", not paused and not pause_menu.visible)
	await wait_until(func(): return body.state == IDLE, 300)
	var x0: float = body.global_position.x
	key_event(KEY_J, true)
	await frames(60)
	key_event(KEY_J, false)
	await frames(2)
	check("J (the new key) rows the boat left", body.global_position.x < x0 - 5.0)
	await key(KEY_ESCAPE)
	title_button.pressed.emit()
	await frames(5)
	check("Return to Title Screen: the main menu, not paused", current_scene != null \
		and current_scene.scene_file_path == "res://UI/main.tscn" and not paused)
