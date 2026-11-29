extends SceneTree

# Tests (Map 1): boat range + tower walls, new fish up to the max, move sets, fish stay in water,
# line depth to the floor (not through sand/dome), touch-to-bite, 10 s timer + normal swim
# after escape, catch -> collection, reel in, hint. Uses a test save file.
const TEST_SAVE := "user://test_fish_collection.cfg"
const Keys = preload("res://scripts/keys.gd")
const Tutorial = preload("res://UI/tutorial.gd")
const ObstacleSpawner = preload("res://Obstacles/obstacle_spawner.gd")
const FishTypes = preload("res://Fish/fish_types.gd")
const IDLE := 1
const HOOK := 2
var fails := 0
var world
var body
var hook
var spawner
var water
var coll
var hud
var tracked   # member (lambdas cannot assign outer locals)

func check(label: String, cond: bool) -> void:
	print(("PASS  " if cond else "FAIL  ") + label)
	if not cond:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func wait_until(cond: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await physics_frame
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

func bait_bottom_y() -> float:
	return hook.hook_end.to_global(Vector2(0, hook.BAIT_HEIGHT)).y

func place_on_bait(f) -> void:
	f.global_position = hook.hook_end.to_global(hook.FISH_ON_BAIT) + Vector2(4, 0)
	f._depth = f.position.y - f._wave_offset()
	f._target_depth = f._depth

func ground_under_bait() -> float:
	var a: Vector2 = hook.underwater.to_global(Vector2(hook.hook_end.position.x - 1.0, 0))
	var b: Vector2 = hook.underwater.to_global(Vector2(hook.hook_end.position.x + 4.0, 0))
	return water.floor_y_between(a.x, b.x)

func row_to(target_x: float) -> void:
	var act := "row_right" if target_x > body.global_position.x else "row_left"
	Input.action_press(act)
	await wait_until(func(): return absf(body.global_position.x - target_x) < 12.0, 900)
	Input.action_release(act)
	await wait_until(func(): return body.state == IDLE, 400)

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
	water = world.get_node("Water")
	coll = world.get_node("FishCollection")
	hud = world.get_node("FishHUD")
	await frames(5)
	check("starts with no fish (Map 1 settings)", spawner.start_fish == 0 and spawner.get_fish().size() == 0)
	check("max 10 fish at once in this map", spawner.max_fish == 10)
	var map_kinds: Array = load("res://Maps/map1.tres").fish_types
	check("Map 1 has 10 kinds, and only they come here", map_kinds.size() == 10 and spawner.kinds == map_kinds)

	# --- Water / ground
	print("   floor: x=40 %.0f, x=136 (dome) %.0f, x=600 %.0f, x=1110 %.0f" % [water.floor_y(40), water.floor_y(136), water.floor_y(600), water.floor_y(1110)])
	check("sea floor is the sand in the middle (612)", water.floor_y(600) == 612.0)
	check("dome is solid (floor 560 over the domes)", water.floor_y(136) == 560.0 and water.floor_y(1000) == 560.0)
	check("rocks/towers at the edges are solid", water.floor_y(8) <= 496.0 and water.floor_y(1144) <= 496.0)

	# --- Boat: full width, stopped by the towers
	Input.action_press("row_left")
	await frames(900)
	Input.action_release("row_left")
	var left_x: float = body.global_position.x
	Input.action_press("row_right")
	await frames(12)
	check("boat leaves the tower wall at once when rowing back", body.global_position.x > left_x + 1.0)
	Input.action_release("row_right")
	Input.action_press("row_right")
	await frames(1200)
	Input.action_release("row_right")
	var right_x: float = body.global_position.x
	print("   boat range: %.1f .. %.1f" % [left_x, right_x])
	check("boat reaches the far left (past the old 580 limit)", left_x < 120.0)
	check("left tower stops the boat (no going through it)", left_x >= 16.0 + 69.0)
	check("boat reaches the far right", right_x > 1030.0)
	check("right tower stops the boat", right_x <= 1136.0 - 69.0)
	await wait_until(func(): return body.state == IDLE, 400)

	# --- New fish come up to the max (when they come is tested in test_round.gd)
	spawner.normal_interval = 0.6
	spawner.rare_start_time = 0.0
	spawner.rare_interval = 0.6
	spawner.plan_round()
	var filled: bool = await wait_until(func(): return spawner.get_fish().size() >= 10, 900)
	check("more fish arrive, up to the max of 10", filled)
	await frames(120)
	check("never more than max_fish (10)", spawner.get_fish().size() <= 10)
	check("new fish are always one of the map's 10 kinds", spawner.get_fish().all(func(f): return map_kinds.has(f.fish_data)))
	spawner.normal_interval = 60.0
	spawner.rare_start_time = 180.0
	spawner.rare_interval = 30.0

	# --- New fish start exactly where they are put (both facings), and every kind swims its own way
	var kinds0: Array = load("res://Fish/fish_types.gd").ALL
	var worst_offset := 0.0
	for rep in 40:
		var spot := Vector2(600, 480)
		var nf = spawner.spawn(kinds0[rep % 10], spot, 1 if rep % 2 == 0 else -1)
		worst_offset = maxf(worst_offset, nf.position.distance_to(spot))
		nf.queue_free()
	print("   largest start offset over 40 spawns: %.2f px" % worst_offset)
	check("new fish start exactly where they are put", worst_offset < 0.01)
	var styles := {}
	for k in kinds0:
		styles[k.move_style] = true
	check("40 fish types, using all 25 move sets", styles.size() == 25 and kinds0.size() == 40)
	for m in load("res://Maps/maps.gd").ALL:
		var map_styles := {}
		for k in m.fish_types:
			map_styles[k.move_style] = true
		var want := 10 if m.map_id == "map1" else 15
		check("%s: %d kinds, %d different move sets" % [m.display_name, want, want], m.fish_types.size() == want and map_styles.size() == want)
	await frames(2)

	# --- Move sets: one fish of each kind, watched for 8 s
	for f in spawner.get_fish():
		f.queue_free()
	await frames(2)
	spawner.max_fish = 0   # no new fish during this part
	var watch := {}
	var kinds: Array = load("res://Fish/fish_types.gd").ALL
	for i in kinds.size():
		var k = kinds[i]
		var x := 250.0 + (i % 5) * 140.0
		var y: float = water.depth_to_y(x, (k.min_depth + k.max_depth) / 2.0)
		var f = spawner.spawn(k, Vector2(x, y))
		f.lifetime = 0.0
		watch[k.item_name] = {"fish": f, "ys": [], "speeds": [], "last": f.position, "out": 0}
	var t := 0
	while t < 480:
		await physics_frame
		t += 1
		for n in watch:
			var w = watch[n]
			var f = w["fish"]
			var c: Vector2 = f.body_centre_global()
			w["ys"].append(c.y)
			var dt := 1.0 / 60.0
			w["speeds"].append(absf(f.position.x - w["last"].x) / dt)
			w["last"] = f.position
			if not water.is_water(c) or not water.is_water(f.global_position):
				w["out"] += 1
	var any_out := 0
	for n in watch:
		var w = watch[n]
		var ys: Array = w["ys"]
		var sp: Array = w["speeds"]
		var avg_y := 0.0
		for y in ys: avg_y += y
		avg_y /= ys.size()
		var still := sp.filter(func(s): return s < 3.0).size()
		var fast: float = sp.max()
		var y_range: float = ys.max() - ys.min()
		w["avg_y"] = avg_y; w["still"] = still; w["fast"] = fast; w["y_range"] = y_range
		any_out += w["out"]
		print("   %-15s avg depth y %.0f   y range %4.1f   still frames %3d   top speed %5.1f" % [n, avg_y, y_range, still, fast])
	check("fish never go into rock, dome or sand (or out of the water)", any_out == 0)
	check("BOTTOM fish (carp, flounder) stay near the sea floor", watch["Common Carp"]["avg_y"] > 560.0 and watch["Flounder"]["avg_y"] > 545.0)
	check("shallow fish (minnow, sardine) stay high", watch["Minnow"]["avg_y"] < 480.0 and watch["Sardine"]["avg_y"] < 470.0)
	check("AMBUSH pike waits still and dashes", watch["Northern Pike"]["still"] > 30 and watch["Northern Pike"]["fast"] > 80.0)
	check("WAVE mackerel waves up and down", watch["Mackerel"]["y_range"] > 12.0)
	check("CRUISE salmon is fast", watch["Atlantic Salmon"]["fast"] > 45.0)
	check("DART sardine bursts", watch["Sardine"]["fast"] > 70.0)
	for n in watch:
		watch[n]["fish"].queue_free()
	await frames(2)

	# --- Line depth: to the sand in the middle, not into the dome
	# (no fish at all now, so none can bite while the line goes up and down)
	for f in get_nodes_in_group("swimming_fish"):
		f.queue_free()
	await frames(2)
	await row_to(600.0)
	await key(KEY_F)
	check("F -> fishing, line drops into the water", body.state == HOOK and hook.underwater.visible)
	await frames(60)
	check("line dropped to the start depth", absf(hook.bait_depth() - hook.start_depth) < 1.0)
	print("   hint: ", hud.hint.text)
	check("fishing hint shown at the top, with the keys", hud.hint.visible \
		and hud.hint.text == "Move the line: S / Down (down), W / Up (up)        Reel in: F / Space")
	Input.action_press("line_down")
	await frames(400)
	Input.action_release("line_down")
	var floor_mid: float = water.floor_y(hook.hook_end.global_position.x)
	print("   bait bottom %.1f, floor %.1f" % [bait_bottom_y(), floor_mid])
	check("Down takes the line to the bottom of the map (the sand)", bait_bottom_y() > floor_mid - 6.0)
	check("but not through the sand", bait_bottom_y() <= floor_mid + 0.5)
	Input.action_press("line_up")
	await frames(400)
	Input.action_release("line_up")
	check("Up raises it back to just under the surface", hook.bait_depth() <= hook.MIN_DEPTH + 0.5)
	await key(KEY_F)
	await frames(3)
	check("F again reels the line in (back to Idle)", body.state == IDLE and not hook.visible and not hud.hint.visible)
	# over the left dome
	await row_to(186.0)   # line hangs ~49 px to the left of the boat when facing left
	await key(KEY_F)
	await frames(60)
	Input.action_press("line_down")
	await frames(400)
	Input.action_release("line_down")
	var bx: float = hook.hook_end.global_position.x
	print("   over x=%.0f: bait bottom %.1f, ground %.1f" % [bx, bait_bottom_y(), water.floor_y(bx)])
	print("   ground under the whole bait %.1f" % ground_under_bait())
	check("line stops on top of the dome / rock (does not go through it)", bait_bottom_y() <= ground_under_bait() + 0.5 and bait_bottom_y() > ground_under_bait() - 8.0)
	await key(KEY_F)
	await frames(3)

	# --- Touch to bite, 10 s timer, normal swim after the escape
	await row_to(650.0)
	await key(KEY_F)
	await frames(60)
	var perch: Resource = FishTypes.by_id("perch")
	var swimmer = spawner.spawn(perch, Vector2(300, 480))
	swimmer.lifetime = 0.0
	await frames(2)
	check("no bite while no fish touches the bait", hook.phase == hook.Phase.WAITING)
	place_on_bait(swimmer)
	var bit: bool = await wait_until(func(): return popup() != null, 120)
	check("a fish touching the bait bites -> Fishing action pops up", bit)
	if bit:
		check("the fish on the line is the one that touched it", hook.fish_data == perch and not swimmer.visible)
		check("hint hidden while fishing action is open", not hud.hint.visible)
		var p = popup()
		check("pop-up has a 10 second timer", is_equal_approx(p.minigame.time_limit, 10.0) and p.time_label.text.begins_with("10"))
		p.notice_time = 0.5
		var game = p.minigame
		var fs: Sprite2D = game.get_node("fish")
		fs.stop()
		game.get_node("Timer").timeout.disconnect(fs._on_timer_timeout)
		fs.position.y = 26   # keep it away from the green bar: you don't catch it
		await frames(240)    # 4 s
		check("timer counts down", p.time_label.text.to_float() < 6.6 and p.time_label.text.to_float() > 5.0)
		var shown: bool = await wait_until(func(): return popup() != null and popup().notice.visible, 480)
		check("after 10 s without catching it, the fish gets away", shown and popup().notice_label.text == "The fish got away...")
		await frames(5)
		check("the fish is back in the water", is_instance_valid(swimmer) and swimmer.visible and not swimmer.hooked)
		var x0: float = swimmer.position.x
		await frames(180)
		check("and swims on as normal for its kind", is_instance_valid(swimmer) and not swimmer.hooked and absf(swimmer.position.x - x0) > 2.0 and water.is_water(swimmer.body_centre_global()))
		check("collection unchanged after the escape", coll.get_total() == 0)
		await wait_until(func(): return body.state == IDLE, 400)

	# --- Catch -> collection (the escaped perch would bite again if it swam back to the bait)
	for f in get_nodes_in_group("swimming_fish"):
		f.queue_free()
	await frames(2)
	await key(KEY_F)
	await frames(60)
	Input.action_press("line_down")
	await frames(300)   # bait down on the sand
	Input.action_release("line_down")
	var bream: Resource = FishTypes.by_id("bream")
	var swimmer2 = spawner.spawn(bream, Vector2(300, 560))
	swimmer2.lifetime = 0.0
	await frames(2)
	place_on_bait(swimmer2)
	bit = await wait_until(func(): return popup() != null, 120)
	if bit:
		print("   line end %.1f, deepest with a fish %.1f" % [hook.hook_end.position.y, hook._deepest_with_fish()])
		check("a fish hooked at the bottom hangs clear of the ground (line lifted)", hook.hook_end.position.y <= hook._deepest_with_fish() + 0.5)
		var p2 = popup()
		p2.notice_time = 0.5
		var game2 = p2.minigame
		var fs2: Sprite2D = game2.get_node("fish")
		fs2.stop()
		game2.get_node("Timer").timeout.disconnect(fs2._on_timer_timeout)
		game2.get_node("%TextureProgressBar").value = 94
		fs2.position.y = game2.get_node("outside").position.y + game2.green_bar.position.y
		var caught: bool = await wait_until(func(): return popup() != null and popup().notice.visible, 240)
		check("catch -> notice", caught and popup().notice_label.text.begins_with("You caught a Bream!"))
		check("the fish goes into the collection", coll.get_count(bream) == 1)
		await wait_until(func(): return body.state == IDLE, 400)
		check("caught fish removed from the water", not is_instance_valid(swimmer2) or swimmer2.is_queued_for_deletion())
	else:
		check("second bite", false)

	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	print("RESULT: %d failed" % fails)
	quit(1 if fails > 0 else 0)

