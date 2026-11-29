extends SceneTree

# Obstacles under water (2026-11-24): old boots, shoes and tires (pictures cut from the owner's
# item sheet by tools/make_obstacles.gd), put in the water once when a map starts - Map 1 6,
# Map 2 8, Map 3 10 - at random spots in open water; the hook gets stuck on them.
# 1. Every map: the right number, only boots / shoes / tires (about as many of each), each fully
#    in open water, between the walls, below the boat, not touching each other, about the size of
#    a fish (not bigger), drawn like the fish, behind the fish and the line.
# 2. They come once: the same ones at the same spots after a while (and many new fish), no new
#    ones; a new round puts them at new random spots.
# 3. The bait touching one (lowered onto it, or dropping in onto it): the hook gets stuck - a
#    notice with its name and picture, 2 s in which the boat, the line and Reel in do nothing and
#    no fish bites (the time waits while paused), then he pulls the line out and stands (Idle);
#    the obstacle stays; fishing again works. The empty corners of its picture do not count.
# Uses a test save and the default keys (never the real save or settings).
# Usage: godot --headless --fixed-fps 60 --path <project> --script tests/test_obstacles.gd
const TEST_SAVE := "user://test_obstacles_collection.cfg"
const Maps = preload("res://Maps/maps.gd")
const Keys = preload("res://scripts/keys.gd")
const Tutorial = preload("res://UI/tutorial.gd")
const IDLE := 1
const HOOK := 2
const WANT := {"map1": 6, "map2": 8, "map3": 10}

var fails := 0
var snags := []
var snag_frame := 0
var finished := []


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


func add_map(m: Resource) -> Node:
	var world: Node = load(m.scene_path).instantiate()
	world.get_node("FishCollection").save_path = TEST_SAVE
	root.add_child(world)
	await frames(3)
	return world


func remove_map(world: Node) -> void:
	root.remove_child(world)
	world.queue_free()
	await frames(3)


func _initialize() -> void:
	Keys.settings_path = "user://test_settings_none.cfg"   # default keys; never the real settings
	Tutorial.enabled = false   # the tutorial is tested in test_round.gd
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	Keys.ensure()
	for m in Maps.ALL:
		await check_map(m)
	await check_once_and_random()
	await check_snag()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	print("RESULT: %d failed" % fails)
	quit(1 if fails > 0 else 0)


# --- 1. Every map ------------------------------------------------------------------------------

func check_map(m: Resource) -> void:
	var world := await add_map(m)
	var n: String = m.display_name
	var sp: Node = world.get_node("ObstacleSpawner")
	var water: Node = world.get_node("Water")
	var obs: Array = sp.get_obstacles()
	var kinds := {}
	for o in obs:
		kinds[o.kind] = int(kinds.get(o.kind, 0)) + 1
	print("   %s: %d obstacles %s" % [n, obs.size(), kinds])
	check(n + ": %d obstacles (map setting obstacle_count)" % WANT[m.map_id], m.obstacle_count == WANT[m.map_id] \
		and obs.size() == WANT[m.map_id] and get_nodes_in_group("obstacles").size() == WANT[m.map_id])
	var counts: Array = kinds.values()
	check(n + ": old boots, shoes and tires, about as many of each", kinds.size() == 3 and kinds.has("boot") \
		and kinds.has("shoe") and kinds.has("tire") and counts.max() - counts.min() <= 1)
	# Fully in open water, between the walls, below the boat.
	var reach: Vector2 = sp._reach_range()
	var bad := []
	for o in obs:
		var r: Rect2 = o.hit_rect()
		var ok: bool = r.position.y >= water.surface_y + sp.top_gap - 2.0 and r.position.x >= reach.x - 1.0 \
			and r.end.x <= reach.y + 1.0
		var y := r.position.y
		while y <= r.end.y:
			var x := r.position.x
			while x <= r.end.x:
				ok = ok and water.is_water(Vector2(x, y))
				x += 3.0
			y += 3.0
		if not ok:
			bad.append("%s at %s" % [o.kind, o.global_position.round()])
	check(n + ": each one fully in open water (not in sand, rock, domes or buildings), between the walls, below the boat " \
		+ str(bad), bad.is_empty())
	var touching := false
	for i in obs.size():
		for j in range(i + 1, obs.size()):
			touching = touching or obs[i].hit_rect().intersects(obs[j].hit_rect())
	check(n + ": no two obstacles touch", not touching)
	# About the size of a fish (16 px pictures drawn 2x = 32 px; the owner asked for smaller
	# obstacles on 2026-11-24, before they were 36-44 px); drawn like a fish.
	var fish: Node2D = load("res://Fish/fish.tscn").instantiate()
	var size_ok := true
	var look_ok := true
	var sizes := {}
	for o in obs:
		var s: Vector2 = o.hit_rect().size.round()
		sizes[o.kind] = s
		size_ok = size_ok and s.x >= 20.0 and s.y >= 20.0 and s.x <= 32.0 and s.y <= 32.0 and maxf(s.x, s.y) >= 28.0
		look_ok = look_ok and o.scale == fish.scale and o.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST \
			and o.modulate.is_equal_approx(fish.modulate)
	fish.free()
	check(n + ": each about the size of a fish, not bigger (28-32 px on its longest side; a fish picture is 32 px) " \
		+ str(sizes), size_ok)
	check(n + ": drawn like the fish (2x, sharp pixels, the same underwater tint)", look_ok)
	check(n + ": drawn behind the fish and the fishing line (before FishSpawner and Player2)", \
		sp.get_index() < world.get_node("FishSpawner").get_index())
	await remove_map(world)


# --- 2. Only once, new spots every round --------------------------------------------------------

func check_once_and_random() -> void:
	var m2: Resource = Maps.by_id("map2")
	var world := await add_map(m2)
	var sp: Node = world.get_node("ObstacleSpawner")
	var spawner: Node = world.get_node("FishSpawner")
	var first: Array = sp.get_obstacles()
	var spots: Array = first.map(func(o): return o.global_position)
	spawner.normal_interval = 1.0   # many fish come meanwhile
	spawner.rare_start_time = 0.0
	spawner.rare_interval = 1.0
	spawner.plan_round()
	await frames(600)   # 10 s
	var now: Array = sp.get_obstacles()
	var same := now.size() == first.size()
	for i in mini(now.size(), first.size()):
		same = same and now[i] == first[i] and now[i].global_position.distance_to(spots[i]) < 0.01
	print("   Map 2 after 10 s: %d obstacles, %d fish" % [now.size(), spawner.get_fish().size()])
	check("they come only once, when the map starts: after 10 s (and many new fish) the same 8 at the same spots, no new ones", \
		same and get_nodes_in_group("obstacles").size() == 8 and spawner.get_fish().size() >= 5)
	await remove_map(world)
	world = await add_map(m2)
	var again: Array = world.get_node("ObstacleSpawner").get_obstacles().map(func(o): return o.global_position)
	var moved := 0
	for p in again:
		if not spots.any(func(q): return q.distance_to(p) < 1.0):
			moved += 1
	check("a new round (the map started again) puts them at new random spots (%d of 8 moved)" % moved, again.size() == 8 and moved >= 6)
	await remove_map(world)


# --- 3. The hook gets stuck -----------------------------------------------------------------------

func _on_snagged(o: Node2D) -> void:
	snags.append(o)
	snag_frame = Engine.get_process_frames()


func _on_finished(caught: bool) -> void:
	finished.append(caught)


func popup(body: Node):
	for c in body.get_children():
		if c is FishingPopup:
			return c
	return null


func check_snag() -> void:
	var m1: Resource = Maps.by_id("map1")
	var world := await add_map(m1)
	var body: Node = world.get_node("Player2/CharacterBody2D")
	var hook: Node = body.get_node("Visual/PlayerHook")
	var hud: Node = world.get_node("FishHUD")
	var spawner: Node = world.get_node("FishSpawner")
	var sp: Node = world.get_node("ObstacleSpawner")
	spawner.max_fish = 0   # no fish come by themselves here
	for f in spawner.get_fish():
		f.queue_free()
	var obs: Array = sp.get_obstacles()
	var boot: Node2D = obs.filter(func(o): return o.kind == "boot")[0]
	for o in obs:
		if o != boot:
			o.queue_free()
	var away := Vector2(300, 560)   # open water far from the boat (it starts at x 700)
	boot.global_position = away
	body.fishing_snagged.connect(_on_snagged)
	body.fishing_finished.connect(_on_finished)
	await wait_until(func(): return body.state == IDLE, 600)
	body.start_fishing()
	await frames(60)   # the line has dropped in
	check("fishing with no obstacle under the line: no snag, the line waits for a fish", snags.is_empty() \
		and hook.phase == hook.Phase.WAITING)

	# Lower the line onto an old boot.
	var bait: Rect2 = hook.bait_rect()
	boot.global_position = Vector2(bait.get_center().x, bait.end.y + 44.0)
	await frames(2)
	check("no snag before the bait touches it", snags.is_empty())
	Input.action_press(&"line_down")
	var stuck: bool = await wait_until(func(): return not snags.is_empty(), 240)
	Input.action_release(&"line_down")
	check("lowering the line onto an old boot: the hook gets stuck on it", stuck and snags[0] == boot \
		and hook.is_snagged() and hook.snag == boot and body.state == HOOK)
	await frames(10)
	var notice: Control = hud.snag_notice
	print("   notice: '%s' / '%s' at %s" % [hud.snag_title.text, hud.snag_text.text, notice.get_global_rect()])
	check("notice: 'Your hook got stuck on an old boot!' / 'Wait 2 seconds, then cast again.' with the boot's picture", \
		notice.visible and hud.snag_title.text == "Your hook got stuck on an old boot!" \
		and hud.snag_text.text == "Wait 2 seconds, then cast again." and hud.snag_icon.texture == boot.sprite.texture)
	var nr := notice.get_global_rect()
	var box: Rect2 = hud.get_node("Box").get_global_rect()
	print("   notice %s, counter %s, rare-fish notice %s" % [nr, box, hud.rare_notice.get_global_rect()])
	check("the notice is at the top: right of the counter, above the rare-fish notice and the tutorial", nr.position.y >= 0.0 \
		and nr.end.y <= 70.0 and nr.position.x > box.end.x and nr.end.x <= 1152.0)
	# While stuck nothing works: rowing, moving the line, Reel in; a fish at the bait does not bite.
	var x0: float = body.global_position.x
	var depth0: float = hook.bait_depth()
	Input.action_press(&"row_left")
	Input.action_press(&"line_up")
	await frames(30)
	Input.action_release(&"row_left")
	Input.action_release(&"line_up")
	body.reel_in()
	var fish: Node2D = spawner.spawn(m1.fish_types[0], hook.hook_end.to_global(hook.FISH_ON_BAIT) + Vector2(4, 0), 1)
	fish._depth = fish.position.y - fish._wave_offset()
	fish._target_depth = fish._depth
	await frames(20)
	check("while stuck: the boat and the line do not move, Reel in does nothing, a fish at the bait does not bite", \
		absf(body.global_position.x - x0) < 0.5 and absf(hook.bait_depth() - depth0) < 0.5 and hook.is_snagged() \
		and body.state == HOOK and popup(body) == null)
	fish.queue_free()
	# The stuck time waits while the game is paused.
	paused = true
	await frames(180)
	var still: bool = hook.is_snagged()
	paused = false
	check("the stuck time waits while the game is paused", still)
	var start_frame := Engine.get_process_frames()
	await wait_until(func(): return not hook.is_snagged(), 600)
	var stuck_s := (Engine.get_process_frames() - snag_frame - 180) / 60.0   # minus the 3 s paused
	var idle: bool = await wait_until(func(): return body.state == IDLE, 300)
	print("   stuck for %.2f s (without the pause), then back to Idle after %.2f s more" % [stuck_s, \
		(Engine.get_process_frames() - start_frame) / 60.0])
	check("after 2 s he pulls the line out and stands again (Idle): cast again", stuck_s > 1.9 and stuck_s < 2.3 \
		and idle and finished == [false] and not hook.underwater.visible)
	check("the notice goes away", await wait_until(func(): return not notice.visible, 120))
	check("the boot stays in the water (obstacles stay all round)", is_instance_valid(boot) and boot.is_inside_tree() \
		and sp.get_obstacles().has(boot))
	boot.global_position = away
	body.start_fishing()
	await frames(60)
	check("fishing again works (no obstacle under the line now: it waits for a fish)", body.state == HOOK \
		and hook.phase == hook.Phase.WAITING and snags.size() == 1)
	body.reel_in()
	await wait_until(func(): return body.state == IDLE, 120)

	# The line dropping in onto an obstacle gets stuck too.
	boot.global_position = Vector2(hook.hook_end.global_position.x, bait.position.y + 6.0)
	await frames(2)
	body.start_fishing()
	var stuck_again: bool = await wait_until(func(): return snags.size() == 2, 90)
	check("the line dropping in onto an obstacle gets stuck too", stuck_again and hook.is_snagged())
	await wait_until(func(): return body.state == IDLE, 400)

	# Only the obstacle itself counts, not the empty corners of its picture.
	var img: Image = boot.sprite.texture.get_image()
	var empty := Vector2i(-1, -1)
	var solid := Vector2i(-1, -1)
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a == 0.0 and empty.x < 0:
				empty = Vector2i(x, y)
			if img.get_pixel(x, y).a > 0.5 and solid.x < 0 and y * 2 > img.get_height():
				solid = Vector2i(x, y)
	var size := Vector2(img.get_size())
	var to_world := func(p: Vector2i) -> Vector2:
		var lx := float(p.x) if not boot.sprite.flip_h else size.x - 1.0 - p.x
		return boot.sprite.to_global(Vector2(lx + 0.5, p.y + 0.5) - size / 2.0)
	var at_empty: Vector2 = to_world.call(empty)
	var at_solid: Vector2 = to_world.call(solid)
	check("only the obstacle's own pixels count (an empty corner of its picture does not catch the bait)", empty.x >= 0 \
		and not boot.touches(Rect2(at_empty - Vector2(0.5, 0.5), Vector2(1, 1))) \
		and boot.touches(Rect2(at_solid - Vector2(0.5, 0.5), Vector2(1, 1))))
	await remove_map(world)
