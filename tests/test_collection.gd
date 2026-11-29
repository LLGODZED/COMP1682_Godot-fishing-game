extends SceneTree

# Tests the swimming fish, real-fish bites, the collection, the top-left counter and the
# Collection screen (one page per map) in Map1.tscn. Uses a test save file (never the real collection).
# Usage: godot --headless --fixed-fps 60 --path <project> --script tests/test_collection.gd
const TEST_SAVE := "user://test_fish_collection.cfg"
const Keys = preload("res://scripts/keys.gd")
const Tutorial = preload("res://UI/tutorial.gd")
const ObstacleSpawner = preload("res://Obstacles/obstacle_spawner.gd")
const IDLE := 1
var fails := 0
var world
var body
var hook
var spawner
var coll
var hud
var menu
var hooked_fish   # member: lambdas cannot assign outer locals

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

func popup():
	for c in body.get_children():
		if c is FishingPopup:
			return c
	return null

func swimmers() -> Array:
	return get_nodes_in_group("swimming_fish").filter(func(f): return not f.is_queued_for_deletion())

## With up to 10 fish, another fish can touch the bait while the line is still going down.
## Clear the water under the boat before fishing, so the test's own fish is the one that bites.
func clear_under_boat() -> void:
	for f in swimmers():
		if absf(f.global_position.x - body.global_position.x) < 160.0:
			f.queue_free()
	await frames(2)

func place_nearest_on_bait() -> void:
	var bait: Vector2 = hook.hook_end.to_global(hook.FISH_ON_BAIT)
	var best = null
	for f in swimmers():
		if not f.leaving and f.modulate.a > 0.85 and (best == null or f.global_position.distance_to(bait) < best.global_position.distance_to(bait)):
			best = f
	best.global_position = bait + Vector2(4, 0)
	best._depth = best.position.y - best._wave_offset()
	best._target_depth = best._depth

func play_minigame(win: bool) -> void:
	var game = popup().minigame
	var fs: Sprite2D = game.get_node("fish")
	fs.stop()
	game.get_node("Timer").timeout.disconnect(fs._on_timer_timeout)
	var meter: TextureProgressBar = game.get_node("%TextureProgressBar")
	if win:
		meter.value = 94
		fs.position.y = game.get_node("outside").position.y + game.green_bar.position.y
	else:
		meter.value = 4
		fs.position.y = 26

func _initialize() -> void:
	Keys.settings_path = "user://test_settings_none.cfg"   # default keys; never the real settings
	Tutorial.enabled = false   # the Map 1 tutorial is tested in test_round.gd
	ObstacleSpawner.enabled = false   # no obstacles under the line (they are tested in test_obstacles.gd)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	world = load("res://Maps/Map1.tscn").instantiate()
	world.get_node("FishCollection").save_path = TEST_SAVE
	root.add_child(world)
	body = world.get_node("Player2/CharacterBody2D")
	hook = body.get_node("Visual/PlayerHook")
	spawner = world.get_node("FishSpawner")
	coll = world.get_node("FishCollection")
	hud = world.get_node("FishHUD")
	menu = world.get_node("FishCollectionMenu")
	hook.min_wait = 0.2
	hook.max_wait = 0.3
	await frames(10)
	check("the map starts with no fish", swimmers().is_empty())
	# Fill the water quickly for this test: a fish of every kind every 3 s (in play a normal kind
	# comes once a minute and a rare kind after 3:00; see test_round.gd).
	spawner.normal_interval = 3.0
	spawner.rare_start_time = 0.0
	spawner.rare_interval = 3.0
	spawner.plan_round()
	await wait_until(func(): return swimmers().size() >= 10, 1200)

	# --- spawning
	var water = world.get_node("Water")
	var fish: Array = swimmers()
	var inside := true
	var xs := {}
	for f in fish:
		inside = inside and water.is_water(f.body_centre_global())
		xs[f] = f.position.x
	check("10 swimming fish (Map 1 has at most 10)", fish.size() == 10)
	check("all fish start in open water", inside)
	await frames(60)
	var moved := 0.0
	for f in fish:
		if is_instance_valid(f):
			moved = maxf(moved, absf(f.position.x - xs[f]))
	check("fish swim (move on their own)", moved > 0.5)
	# Turning keeps the body in place (no sideways hop).
	var worst_turn := 0.0
	for f in swimmers():
		var c0: Vector2 = f._body_centre()
		f.turn_around()
		worst_turn = maxf(worst_turn, c0.distance_to(f._body_centre()))
	print("   body moved on turn: %.3f px" % worst_turn)
	check("turning does not move the body", worst_turn < 0.01)
	# Normal swimming never jumps (depth drifts slowly).
	var max_step := 0.0
	var worst := ""
	var prev := {}
	for i in 600:
		await process_frame
		for f in swimmers():
			var c: Vector2 = f._body_centre()
			if prev.has(f) and c.distance_to(prev[f]) > max_step:
				max_step = c.distance_to(prev[f])
				worst = "%s (style %d, travel %d, frame %d, from %s to %s, age %.1f, alpha %.2f, leaving %s)" % [f.fish_data.item_name,
					f.fish_data.move_style, f.travel, i, prev[f], c, f._age, f.modulate.a, f.leaving]
			prev[f] = c
	print("   largest body move in one frame over 600 frames: %.2f px: %s" % [max_step, worst])
	check("fish swim smoothly (no jumps)", max_step < 4.0)
	var in_water := true
	for f in swimmers():
		in_water = in_water and water.is_water(f.body_centre_global())
	check("fish stay in open water (clear of rocks, domes, sand)", in_water)

	# --- HUD at start
	check("HUD shows Catches: 0 and Kinds 0/10", hud.total_label.text == "Catches: 0" and hud.kinds_label.text == "Kinds 0/10")
	check("HUD fish row hidden before any catch", not hud.fish_row.visible)
	check("HUD is at the top left", hud.get_node("Box").get_global_rect().position.x < 30 and hud.get_node("Box").get_global_rect().position.y < 30)

	# --- a real fish bites and is caught
	await clear_under_boat()
	await key(KEY_F)
	await frames(60)
	place_nearest_on_bait()
	hooked_fish = null
	var picked: bool = await wait_until(func():
		for f in swimmers():
			if f.hooked:
				hooked_fish = f
				return true
		return false, 120)
	check("a swimming fish touching the bait takes it", picked)
	var kind = hooked_fish.fish_data if hooked_fish else null
	# The very frame it bites, the fish on the line must start where the swimming fish is.
	var at_bite: bool = await wait_until(func(): return hook.phase == hook.Phase.BITE, 400)
	var swap_gap: float = hook.fish_pivot.global_position.distance_to(hooked_fish.global_position) if at_bite else 999.0
	print("   swap gap at the bite: %.2f px" % swap_gap)
	check("swap is seamless (hook fish starts exactly where the swimming fish was)", swap_gap < 0.5)
	var bit: bool = await wait_until(func(): return popup() != null, 400)
	check("it bites -> pop-up opens", bit)
	if not bit:
		print("RESULT: %d failed" % fails)
		quit(1)
		return
	check("the fish on the hook is the same kind", hook.fish_data == kind and popup().fish == kind)
	check("swimming fish hidden, hook fish shown with its icon", not hooked_fish.visible and hook.fish.visible and hook.fish.texture == kind.icon)
	var bait_mouth: Vector2 = hook.hook_end.to_global(hook.FISH_ON_BAIT)
	check("hook fish mouth is on the bait while reeling", hook.fish_pivot.global_position.distance_to(bait_mouth) < 2.5)
	await key(KEY_C)
	hud.collection_button.pressed.emit()
	await frames(2)
	check("the Collection screen does not open while a fish is on the line (C or the button)", not menu.visible and not paused and popup() != null)
	popup().notice_time = 0.6
	play_minigame(true)
	var shown: bool = await wait_until(func(): return popup() != null and popup().notice.visible, 240)
	check("catch notice shown", shown)
	if shown:
		var t: String = popup().notice_label.text
		print("   notice: ", t.replace("\n", " | "))
		check("notice says how many of that fish you have", t.contains("%s in your collection: 1" % kind.item_name))
	check("collection has 1 of that kind", coll.get_count(kind) == 1 and coll.get_total() == 1)
	check("HUD shows Catches: 1 and Kinds 1/10", hud.total_label.text == "Catches: 1" and hud.kinds_label.text == "Kinds 1/10")
	check("HUD main icon is the fish just caught", hud.icon.texture == kind.icon)
	check("HUD has that fish's icon with x1", hud.fish_row.get_child_count() == 1 \
		and hud.fish_row.get_child(0).get_child(0).texture == kind.icon and hud.fish_row.get_child(0).get_node("Count").text == "x1")
	check("while the pop-up is open the counter shows only its top line (no overlap)", not hud.fish_row.visible)
	var cfg := ConfigFile.new()
	check("saved to the collection file, in the Map 1 part", cfg.load(TEST_SAVE) == OK and int(cfg.get_value("map1", FishTypesId(kind), 0)) == 1 and not cfg.has_section("map2"))
	await wait_until(func(): return hook.phase == hook.Phase.FINISHING, 240)
	await frames(2)
	check("caught swimming fish removed when the line comes out", not is_instance_valid(hooked_fish) or hooked_fish.is_queued_for_deletion())
	var back: bool = await wait_until(func(): return body.state == IDLE, 400)
	check("back to Idle", back)
	check("pop-up closed: the counter shows its fish icons again", hud.fish_row.visible)

	# --- a fish gets away
	await clear_under_boat()
	await key(KEY_F)
	await frames(60)
	place_nearest_on_bait()
	hooked_fish = null
	await wait_until(func():
		for f in swimmers():
			if f.hooked:
				hooked_fish = f
				return true
		return false, 120)
	bit = await wait_until(func(): return popup() != null, 400)
	check("ESCAPE: second fish bites", bit)
	if bit:
		popup().notice_time = 0.6
		play_minigame(false)   # not caught: the 10 s timer runs out
		await wait_until(func(): return popup() != null and popup().notice.visible, 900)   # 10 s timer
		await frames(5)
		check("ESCAPE: that fish is back in the water, swimming away", is_instance_valid(hooked_fish) and hooked_fish.visible and not hooked_fish.hooked)
		check("ESCAPE: collection unchanged", coll.get_total() == 1)
		await wait_until(func(): return body.state == IDLE, 400)

	# --- Collection screen
	await key(KEY_C)
	await frames(3)
	check("C opens the Collection screen", menu.visible)
	check("game is paused while it is open", paused)
	var cards: Array = menu.grid.get_children()
	check("opens on this map (Map 1)", menu.shown_map == "map1")
	check("10 cards, one per kind of this map", cards.size() == 10)
	var rare_tags := cards.filter(func(c): return c.find_child("OnlyHere", true, false) != null \
		and (c.find_child("OnlyHere", true, false) as Label).text == "Rare")
	check("5 cards have the gold Rare tag (the rare fish of this map)", rare_tags.size() == 5)
	var caught_cards := 0
	var right_count := false
	for card in cards:
		var lbl: Label = card.find_child("Count", true, false)
		if lbl.text != "Not caught":
			caught_cards += 1
			right_count = lbl.text == "x1"
	check("1 caught kind shows x1, the rest 'Not caught'", caught_cards == 1 and right_count)
	print("   summary: ", menu.summary.text)
	check("summary counts kinds and fish", menu.summary.text.contains("1 / 10") and menu.summary.text.contains("Fish caught: 1"))
	check("3 map tabs (Map 1, Map 2, Map 3)", menu.map_tabs.get_child_count() == 3)
	menu.map_tabs.get_node("map2").pressed.emit()
	await frames(2)
	var cards2: Array = menu.grid.get_children()
	var names2 := cards2.map(func(c): return (c.get_child(0).get_child(1) as Label).text)
	check("Map 2 tab shows Map 2's 15 fish (with Cod, not Perch)", menu.shown_map == "map2" and cards2.size() == 15 and names2.has("Cod") and not names2.has("Perch"))
	check("Map 2 page: locked until Map 1 is finished (nothing shown as caught)", menu.summary.text.begins_with("Locked: finish Map 1") \
		and cards2.all(func(c): return (c.find_child("Count", true, false) as Label).text == "Not caught"))
	menu.map_tabs.get_node("map1").pressed.emit()
	await frames(2)
	check("Map 1 tab shows the catch again", menu.summary.text.contains("1 / 10"))
	await key(KEY_C)
	await frames(3)
	check("C closes it and un-pauses", not menu.visible and not paused)
	hud.collection_button.pressed.emit()
	await frames(3)
	check("Collection button opens it", menu.visible)
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	Input.parse_input_event(esc)
	await frames(3)
	check("Esc closes it", not menu.visible and not paused)

	# --- saved between sessions
	var again: Node = load("res://Fish/fish_collection.gd").new()
	again.save_path = TEST_SAVE
	root.add_child(again)
	check("the saved collection can be read again (e.g. by the Collection screen of another map)", again.get_count(kind) == 1 and again.get_total() == 1)
	again.queue_free()

	# --- old saves (one [fish] section, from before there were maps) belong to Map 1;
	#     every map keeps its own catches; a map that is not open yet has none
	var old_path := "user://test_old_collection.cfg"
	var old := ConfigFile.new()
	old.set_value("fish", "bluegill", 3)
	old.set_value("map2", "clownfish", 2)
	old.set_value("map3", "catfish", 4)
	old.set_value("progress", "completed", ["map1"])
	old.save(old_path)
	var migrated: Node = load("res://Fish/fish_collection.gd").new()
	migrated.save_path = old_path
	root.add_child(migrated)
	var bluegill = load("res://Fish/types/bluegill.tres")
	var clown = load("res://Fish/types/clownfish.tres")
	check("old save: its fish count for Map 1", migrated.get_count(bluegill, "map1") == 3 and migrated.get_count(bluegill, "map2") == 0)
	check("each map keeps its own catches", migrated.get_count(clown, "map2") == 2 and migrated.get_total("map2") == 2 \
		and migrated.all_fish("map3").size() == 15)
	check("a locked map (Map 3: Map 2 not finished) has no catches from an old save", migrated.is_unlocked("map2") \
		and not migrated.is_unlocked("map3") and migrated.get_kinds_caught("map3") == 0 \
		and migrated.get_count(load("res://Fish/types/catfish.tres"), "map3") == 0)
	migrated.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(old_path))

	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	print("RESULT: %d failed" % fails)
	quit(1 if fails > 0 else 0)

func FishTypesId(fish) -> String:
	return fish.resource_path.get_file().get_basename()

