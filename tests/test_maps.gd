extends SceneTree

# Every map (Map1, Map2, Map3) is set up the same way: the sky background, its own kinds of fish
# (Map 1: 10, at most 10 at once; Map 2 and Map 3: 15, at most 15) - no fish at the start, new
# ones coming in at the sides and crossing the map (rare fish with a gold outline and a "Rare fish
# spawn" notice), the same player in the boat sitting on the water and stopped at the edges,
# fishing works and a catch goes into THAT map's collection, the counter and the Collection
# screen show that map, the timer runs (6, 8, 10 minutes), and the Paused and map-finished
# notices are there. Uses a test save file (never the real one) and the default keys.
# Usage: godot --headless --fixed-fps 60 --path <project> --script tests/test_maps.gd
const TEST_SAVE := "user://test_maps_collection.cfg"
const Maps = preload("res://Maps/maps.gd")
const FishTypes = preload("res://Fish/fish_types.gd")
const Keys = preload("res://scripts/keys.gd")
const Tutorial = preload("res://UI/tutorial.gd")
# map id -> [kinds, most fish at once, round seconds, obstacles]
const EXPECT := {"map1": [10, 10, 360.0, 6], "map2": [15, 15, 480.0, 8], "map3": [15, 15, 600.0, 10]}
const IDLE := 1
var fails := 0
var body
var hook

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

func popup():
	for c in body.get_children():
		if c is FishingPopup:
			return c
	return null

func row(action: String, n: int) -> void:
	Input.action_press(action)
	await frames(n)
	Input.action_release(action)

func _initialize() -> void:
	Keys.settings_path = "user://test_settings_none.cfg"   # default keys; never the real settings
	Tutorial.enabled = false   # the Map 1 tutorial is tested in test_round.gd
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	# A window that is not 16:9 (e.g. maximized) shows the whole 1152x648 map scaled to fit with
	# black bars (stretch aspect "keep"), not extra grey space past the map ("expand").
	var old_size := root.size
	root.size = Vector2i(1600, 700)
	await frames(2)
	var wide := root.get_visible_rect().size
	root.size = Vector2i(900, 900)
	await frames(2)
	var tall := root.get_visible_rect().size
	root.size = old_size
	await frames(2)
	check("a 1600x700 or 900x900 window still shows exactly the 1152x648 map, scaled with black bars (aspect keep, not stretched or grey): %s, %s" % [wide, tall], \
		wide == Vector2(1152, 648) and tall == Vector2(1152, 648) and root.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_KEEP)
	for m in Maps.ALL:
		await test_map(m)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	print("RESULT: %d failed" % fails)
	quit(1 if fails > 0 else 0)

func test_map(m: Resource) -> void:
	var n: String = m.display_name
	var world: Node = load(m.scene_path).instantiate()
	world.get_node("FishCollection").save_path = TEST_SAVE
	root.add_child(world)
	await frames(5)

	var info := world.get_node_or_null("MapInfo")
	check(n + ": has MapInfo with this map's settings", info != null and info.map_config == m)
	check(n + ": sky background is the first child", world.get_child(0).name == "Background")
	var water := world.get_node("Water")
	var spawner := world.get_node("FishSpawner")
	var coll := world.get_node("FishCollection")
	var hud := world.get_node("FishHUD")
	var menu := world.get_node("FishCollectionMenu")
	var timer := world.get_node("MapTimer")
	check(n + ": FishSpawner is above Player2 (line drawn over the fish)", spawner.get_index() < world.get_node("Player2").get_index())
	var want: Array = EXPECT[m.map_id]
	var obstacles: Node = world.get_node_or_null("ObstacleSpawner")
	check(n + ": %d obstacles in the water (old boots, shoes, tires), drawn behind the fish and the line" % want[3], \
		obstacles != null and m.obstacle_count == want[3] and obstacles.get_obstacles().size() == want[3] \
		and obstacles.get_index() < spawner.get_index())
	check(n + ": %d kinds of fish, at most %d at once" % [want[0], want[1]], spawner.kinds.size() == want[0] \
		and m.fish_types.size() == want[0] and spawner.max_fish == want[1])
	check(n + ": 5 of its kinds are rare", m.fish_types.filter(func(k): return FishTypes.is_rare(k)).size() == 5)
	var fish: Array = spawner.get_fish()
	check(n + ": starts with no fish", m.start_fish == 0 and fish.is_empty() and not hud.rare_notice.visible)
	check(n + ": collection saves catches to this map", coll.current_map_id() == m.map_id)
	check(n + ": %d-minute timer" % int(want[2] / 60.0), timer.time_left() > want[2] - 2.0 and timer.time_left() <= want[2] \
		and is_equal_approx(timer.get_time_limit(), want[2]) and not timer.is_over())
	check(n + ": has the Paused notice and the map-finished notice (hidden)", world.has_node("PauseMenu") \
		and world.has_node("MapComplete") and not world.get_node("PauseMenu").visible and not world.get_node("MapComplete").visible)
	check(n + ": the Paused notice has Continue, Settings and Return to Title Screen", world.has_node("PauseMenu/Panel/VBox/Continue") \
		and world.has_node("PauseMenu/Panel/VBox/Settings") and world.has_node("PauseMenu/Panel/VBox/TitleScreen") \
		and world.has_node("PauseMenu/SettingsMenu"))
	check(n + ": " + ("has the tutorial (after the timer and the spawner)" if m.map_id == "map1" else "has no tutorial"), \
		world.has_node("Tutorial") == (m.map_id == "map1") and (m.map_id != "map1" \
		or world.get_node("Tutorial").get_index() > maxi(timer.get_index(), spawner.get_index())))
	var music: Node = world.get_node_or_null("Music")
	check(n + ": has its Music node (the last node), playing this map's music", music != null and world.get_child(-1) == music \
		and music.track == m.map_id and music.stream == m.music and music.is_music_on())

	# --- the same player, in the boat, on the water
	var player := world.get_node("Player2")
	body = player.get_node("CharacterBody2D")
	hook = body.get_node("Visual/PlayerHook")
	check(n + ": player is the character folder's PlayerRow (with PlayerIdle and PlayerHook)", \
		player.scene_file_path == "res://character/PlayerRow.tscn" and body.has_node("Visual/PlayerIdle") and hook != null)
	var surface: float = water.surface_y
	print("   %s: surface %.0f, boat body y %.1f" % [n, surface, body.global_position.y])
	check(n + ": boat floats on the water like in Map 1 (8 px above the surface line)", absf(body.global_position.y - (surface - 8.0)) <= 1.0)

	# --- new fish come in at the left or right side (in open water, between the walls) and
	#     swim across to the other side
	var reach: Vector2 = spawner._reach
	var mid := (reach.x + reach.y) / 2.0
	var made := 0
	var sides := {1: 0, -1: 0}
	var side_ok := true
	var near_wall := 0
	var first_open := 0
	var rare_ok := true
	for i in 40:
		var nf: Node2D = spawn_new_fish(spawner)
		if nf == null:
			continue
		made += 1
		var is_rare: bool = FishTypes.is_rare(nf.fish_data)
		rare_ok = rare_ok and nf.rare == is_rare and (nf.get_node("Sprite2D").material != null) == is_rare
		var way: int = nf.travel
		sides[way] = int(sides.get(way, 0)) + 1
		side_ok = side_ok and way != 0 and (1 if nf.move_direction.x > 0.0 else -1) == way \
			and (nf.position.x - mid) * way < 0.0 and water.is_water(nf.global_position) \
			and nf.position.x >= reach.x - 40.0 and nf.position.x <= reach.y + 40.0
		if nf.position.x < reach.x + 80.0 or nf.position.x > reach.y - 80.0:
			near_wall += 1
		# Exactly at the first open water from its side at its depth (right at the wall, or a deep
		# fish just past a dome or rock there).
		if absf(nf.position.x - spawner._side_x(nf.position.y, way > 0)) < 0.01:
			first_open += 1
		nf.queue_free()
	print("   %s: open water x %.0f .. %.0f, %d new fish: %d from the left, %d from the right, %d right at a wall" \
		% [n, reach.x, reach.y, made, sides[1], sides[-1], near_wall])
	check(n + ": new fish come in at a side, facing into the map, in open water", made == 40 and side_ok)
	check(n + ": from both sides, each at the first open water from its side (at the wall, or past a dome or rock)", \
		sides[1] >= 8 and sides[-1] >= 8 and first_open == made)
	check(n + ": rare fish have the gold outline, the others not", rare_ok)
	# A rare fish coming in shows "Rare fish spawn" with its name at the top of the screen. (No
	# other new fish meanwhile: a rare one coming in by itself would show the notice again.)
	spawner.max_fish = 0
	var rare_kind: Resource = m.fish_types.filter(func(k): return FishTypes.is_rare(k))[0]
	spawner._spawn_at_side(rare_kind)
	await frames(20)
	var notice: Control = hud.rare_notice
	var title: Label = notice.get_node("HBox/VBox/Title")
	var rare_name: Label = notice.get_node("HBox/VBox/Name")
	print("   %s: rare notice '%s' / '%s' at %s" % [n, title.text, rare_name.text, notice.get_global_rect()])
	check(n + ": a rare fish coming in shows 'Rare fish spawn' and its name, top middle", notice.visible \
		and title.text == "Rare fish spawn" and rare_name.text.begins_with(rare_kind.item_name) \
		and absf(notice.get_global_rect().get_center().x - 576.0) < 120.0 and notice.get_global_rect().position.y < 140.0)
	var shared_kind: Resource = m.fish_types.filter(func(k): return not FishTypes.is_rare(k))[0]
	await frames(240)
	check(n + ": the notice goes away after a few seconds", not notice.visible)
	spawner._spawn_at_side(shared_kind)
	await frames(20)
	check(n + ": no notice for a normal fish", not notice.visible)

	# --- every kind of this map crosses the map both ways and leaves at the other side
	await check_crossing(n, m, spawner, water)
	spawner.max_fish = m.max_fish

	# --- the boat rows across and is stopped at the edges; fishing works right at each wall
	var y0: float = body.global_position.y
	await row("row_left", 900)
	var left_x: float = body.global_position.x
	await check_fishing_here(n, "left", water, spawner)
	await row("row_right", 1300)
	var right_x: float = body.global_position.x
	await check_fishing_here(n, "right", water, spawner)
	print("   %s: boat range %.0f .. %.0f" % [n, left_x, right_x])
	check(n + ": boat rows almost the full width", left_x < 200.0 and right_x > 950.0)
	check(n + ": walls stop the boat inside the map", left_x > 30.0 and right_x < 1122.0)
	check(n + ": boat stays on the water while rowing", absf(body.global_position.y - y0) < 3.0)
	await wait_until(func(): return body.state == IDLE, 600)

	# --- fishing: a fish of this map bites, is caught, goes into this map's collection only
	await row("row_left", 200)   # back towards the middle of the open water
	await wait_until(func(): return body.state == IDLE, 600)
	hook.min_wait = 0.2
	hook.max_wait = 0.3
	await clear_obstacles_under_boat()
	body.start_fishing()
	await frames(60)
	check(n + ": the line drops into the water", hook.hook_end.global_position.y > surface)
	var only_here: Array = m.fish_types.filter(func(k): return FishTypes.is_rare(k))
	var others_before := _others_total(coll, m)
	var bait: Vector2 = hook.hook_end.to_global(hook.FISH_ON_BAIT)
	var f = spawner.spawn(only_here[0], bait + Vector2(4, 0), 1)
	f._depth = f.position.y - f._wave_offset()
	f._target_depth = f._depth
	var bit: bool = await wait_until(func(): return popup() != null, 400)
	check(n + ": a fish touching the bait bites -> Fishing action pop-up", bit)
	if bit:
		var kind = popup().fish
		check(n + ": the pop-up has the 10 second timer", is_equal_approx(popup().minigame.time_limit, 10.0))
		popup().notice_time = 0.4
		var game = popup().minigame
		var fs: Sprite2D = game.get_node("fish")
		fs.stop()
		game.get_node("Timer").timeout.disconnect(fs._on_timer_timeout)
		game.get_node("%TextureProgressBar").value = 94
		fs.position.y = game.get_node("outside").position.y + game.green_bar.position.y
		var shown: bool = await wait_until(func(): return popup() != null and popup().notice.visible, 300)
		check(n + ": catch notice shown", shown)
		check(n + ": the fish is in this map's collection", coll.get_count(kind, m.map_id) >= 1)
		check(n + ": the other maps' collections did not change", _others_total(coll, m) == others_before)
		check(n + ": counter shows this map's catches", hud.total_label.text == "Catches: %d" % coll.get_total(m.map_id) and coll.get_total(m.map_id) >= 1)
		await wait_until(func(): return body.state == IDLE, 600)
	menu.open()
	await frames(2)
	check(n + ": Collection screen opens on this map, %d cards" % want[0], menu.shown_map == m.map_id and menu.grid.get_child_count() == want[0])
	menu.close()
	await frames(2)

	root.remove_child(world)
	world.queue_free()
	await frames(3)

# These fishing checks are about fish: take the obstacles under the boat away first (a bait
# touching one gets stuck - that is tested in test_obstacles.gd).
func clear_obstacles_under_boat() -> void:
	for o in get_nodes_in_group("obstacles"):
		if absf(o.global_position.x - body.global_position.x) < 160.0:
			o.queue_free()
	await frames(2)


# Make the spawner add one new fish the way it does during play; returns it (or null).
func spawn_new_fish(spawner: Node) -> Node2D:
	var before: Array = spawner.get_children()
	spawner._spawn_new(spawner.pick_kind())
	for c in spawner.get_children():
		if not before.has(c):
			return c
	return null


# Start fishing where the boat is (facing the wall it just rowed to): the bait must hang in
# open water, under the surface and above the ground (not inside a rock shelf). New fish never
# appear near that line, also not when they fade in at a side (the line is near a wall here,
# where side fish appear).
func check_fishing_here(n: String, where: String, water: Node, spawner: Node) -> void:
	await wait_until(func(): return body.state == IDLE, 600)
	for f in get_nodes_in_group("swimming_fish"):
		if absf(f.global_position.x - body.global_position.x) < 160.0:
			f.queue_free()
	await clear_obstacles_under_boat()
	body.start_fishing()
	await frames(70)
	var bx: float = hook.hook_end.global_position.x
	var ground: float = water.floor_y_between(bx - 2.0, bx + 8.0)
	var bottom: float = hook.hook_end.to_global(Vector2(0, hook.BAIT_HEIGHT)).y
	check(n + ": fishing at the %s wall, the bait is in open water (bait bottom %.0f, ground %.0f)" % [where, bottom, ground], \
		bottom < ground and bottom > water.surface_y)
	var line_x: float = spawner.to_local(hook.hook_end.global_position).x
	var near := []
	var made := 0
	var side_made := 0
	for i in 40:
		var before: Array = spawner.get_children()
		var at_side := i % 2 == 1
		if at_side:
			spawner._spawn_at_side(spawner.pick_kind())   # the fallback when no random spot is found
		else:
			spawner._spawn_new(spawner.pick_kind())
		for c in spawner.get_children():
			if not before.has(c):
				made += 1
				if at_side:
					side_made += 1
				if absf(c.position.x - line_x) < spawner.LINE_GAP:
					near.append(roundi(c.position.x))
				c.queue_free()
	print("   %s: line at x %.0f (%s wall), %d new fish (%d at a side), too near the line: %s" % [n, line_x, where, made, side_made, str(near)])
	# At a wall the other side is always free, so every side try must still give a fish.
	check(n + ": fishing at the %s wall, no new fish appears within %d px of the line (also at the side)" % [where, spawner.LINE_GAP], \
		near.is_empty() and made >= 30 and side_made >= 15)
	body.reel_in()
	await wait_until(func(): return body.state == IDLE, 600)


func _others_total(coll: Node, m: Resource) -> int:
	var total := 0
	for other in Maps.ALL:
		if other != m:
			total += coll.get_total(other.map_id)
	return total


# Every kind of this map comes in at the left side and at the right side (like the spawner does)
# and swims across: it stays in open water, never swims the wrong way for long, and leaves at the
# other side (fades away there, or EXIT_ZONE before it when rock is in the way), well within
# CROSS_LIMIT seconds. No other fish meanwhile.
const CROSS_LIMIT := 150.0
const EXIT_ZONE := 80.0   # Fishmove.EXIT_ZONE: blocked this close to the exit = arrived
func check_crossing(n: String, m: Resource, spawner: Node, water: Node) -> void:
	spawner.max_fish = 0   # no new fish during this part
	for f in get_nodes_in_group("swimming_fish"):
		f.queue_free()
	await frames(2)
	var watch := []
	for kind in m.fish_types:
		for way in [1, -1]:
			var y: float = spawner._depth_y(kind, (spawner._reach.x + spawner._reach.y) / 2.0)
			var x: float = spawner._side_x(y, way > 0)
			if x == INF:
				continue
			var f: Node2D = spawner.spawn(kind, Vector2(x, y), way, way)
			watch.append({"fish": f, "kind": kind, "way": way, "from": x, "gone_at": -1.0, "gone_x": 0.0,
				"out": 0, "back": 0.0, "max_back": 0.0, "figure8": int(kind.move_style) == 17})
	var started := watch.size()
	var t := 0
	while t < int(CROSS_LIMIT * 60.0):
		await process_frame
		t += 1
		var swimming := 0
		for w in watch:
			if w["gone_at"] >= 0.0:
				continue
			var f = w["fish"]
			if not is_instance_valid(f) or f.leaving:
				w["gone_at"] = t / 60.0
				w["gone_x"] = f.position.x if is_instance_valid(f) else w["gone_x"]
				continue
			w["gone_x"] = f.position.x
			swimming += 1
			if not f.hooked and (not water.is_water(f.body_centre_global()) or not water.is_water(f.global_position)):
				w["out"] += 1
			var facing := 1 if f.move_direction.x > 0.0 else -1
			w["back"] = w["back"] + 1.0 / 60.0 if facing != w["way"] else 0.0
			w["max_back"] = maxf(w["max_back"], w["back"])
		if swimming == 0:
			break
	var not_across := []
	var out := []
	var long_back := []
	var slowest := 0.0
	var slowest_name := ""
	for w in watch:
		var name: String = "%s %s" % [w["kind"].item_name, "->" if w["way"] > 0 else "<-"]
		var exit_x: float = spawner._reach.y if w["way"] > 0 else spawner._reach.x
		if w["gone_at"] < 0.0 or (w["gone_x"] - exit_x) * w["way"] < -EXIT_ZONE - 1.0:
			not_across.append("%s (gone at x %.0f after %.0f s)" % [name, w["gone_x"], w["gone_at"]])
		elif w["gone_at"] > slowest:
			slowest = w["gone_at"]
			slowest_name = name
		if w["out"] > 0:
			out.append("%s (%d frames)" % [name, w["out"]])
		if not w["figure8"] and w["max_back"] > 5.0:
			long_back.append("%s (%.1f s)" % [name, w["max_back"]])
	print("   %s: %d fish crossed in %.0f s at most (slowest %s)" % [n, started - not_across.size(), slowest, slowest_name])
	check(n + ": every kind crosses the map both ways and leaves at the other side " + str(not_across), \
		started == m.fish_types.size() * 2 and not_across.is_empty())
	check(n + ": crossing fish stay in open water " + str(out), out.is_empty())
	check(n + ": crossing fish never swim the wrong way for long " + str(long_back), long_back.is_empty())
	for w in watch:
		if is_instance_valid(w["fish"]):
			w["fish"].queue_free()
	await frames(2)
