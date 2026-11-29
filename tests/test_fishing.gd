extends SceneTree

# End-to-end test of fishing in Map1.tscn: wait -> bite -> pop-up -> notice -> pull out -> Idle.
# Usage: godot --headless --fixed-fps 60 --path <project> --script tests/test_fishing.gd
const Keys = preload("res://scripts/keys.gd")
const Tutorial = preload("res://UI/tutorial.gd")
const ObstacleSpawner = preload("res://Obstacles/obstacle_spawner.gd")
const ROW := 0
const IDLE := 1
const HOOK := 2
var body
var hook
var fails := 0
var finished_log := []

func check(label: String, cond: bool) -> void:
	print(("PASS  " if cond else "FAIL  ") + label)
	if not cond:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func press_key(code: Key) -> void:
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

func wait_until(cond: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await physics_frame
	return cond.call()

# Drive the minigame through its own meter logic: put the fish in the green bar (or far
# from it) and let the timer ticks fill (or empty) the meter.
func place_nearest_on_bait() -> void:
	var bait: Vector2 = hook.hook_end.to_global(hook.FISH_ON_BAIT)
	var best = null
	for f in get_nodes_in_group("swimming_fish"):
		if not f.leaving and not f.is_queued_for_deletion() and f.modulate.a > 0.85 and (best == null or f.global_position.distance_to(bait) < best.global_position.distance_to(bait)):
			best = f
	best.global_position = bait + Vector2(4, 0)
	best._depth = best.position.y - best._wave_offset()
	best._target_depth = best._depth

func play_minigame(win: bool) -> void:
	var p = popup()
	var game = p.minigame
	var fish_sprite: Sprite2D = game.get_node("fish")
	fish_sprite.stop()
	fish_sprite.set_process(false)
	game.get_node("Timer").timeout.disconnect(fish_sprite._on_timer_timeout)
	var bar: RigidBody2D = game.green_bar
	var meter: TextureProgressBar = game.get_node("%TextureProgressBar")
	if win:
		meter.value = 94
		fish_sprite.position.y = game.get_node("outside").position.y + bar.position.y
	else:
		meter.value = 4
		fish_sprite.position.y = 26

func run_fish(win: bool, label: String) -> void:
	# With up to 10 fish a shallow one can touch the bait while the line is still going down.
	# Clear the water under the boat so this test always sees the whole drop first.
	for f in get_nodes_in_group("swimming_fish"):
		if absf(f.global_position.x - body.global_position.x) < 160.0:
			f.queue_free()
	await frames(2)
	await press_key(KEY_F)
	await frames(60)
	check(label + ": F -> Hook", body.state == HOOK and hook.visible)
	check(label + ": line and bait under the water", hook.underwater.visible and hook.phase != hook.Phase.NONE and hook.line.points[1].y > 40.0)
	check(label + ": holds Hook frame 0 while waiting", hook.phase != hook.Phase.WAITING or (hook.body.frame == 0 and not hook.body.is_playing()))
	if hook.phase == hook.Phase.WAITING:
		place_nearest_on_bait()
	var bit: bool = await wait_until(func(): return popup() != null, 420)
	check(label + ": fish bites -> Fishing action pop-up opens", bit)
	if not bit:
		return
	check(label + ": fish visible at the bait", hook.fish.visible and hook.phase == hook.Phase.REELING)
	var x0: float = body.global_position.x
	Input.action_press("row_right")
	await frames(20)
	Input.action_release("row_right")
	check(label + ": cannot row while the pop-up is open", body.state == HOOK and absf(body.global_position.x - x0) < 0.01)
	var p = popup()
	var vw: float = root.get_visible_rect().size.x
	var game_center: float = p.game.position.x + p.GAME_RECT.position.x + p.GAME_RECT.size.x / 2.0
	var boat_x: float = body.get_global_transform_with_canvas().origin.x
	print("   boat screen x %.0f, minigame centre x %.0f, view width %.0f" % [boat_x, game_center, vw])
	check(label + ": pop-up opens on the side away from the boat", (game_center < vw / 2.0) == (boat_x > vw / 2.0))
	check(label + ": Map 1 is easier: the meter fills by 5 and drops by 1 (Map 2/3: 4 and 2)", \
		is_equal_approx(p.minigame.gain_per_tick, 5.0) and is_equal_approx(p.minigame.loss_per_tick, 1.0) \
		and is_equal_approx(p.minigame.time_limit, 10.0))
	p.notice_time = 1.0
	play_minigame(win)
	var shown: bool = await wait_until(func(): return popup() != null and popup().notice.visible, 600)
	check(label + ": notice pops up", shown)
	if shown:
		var t: String = popup().notice_label.text
		print("   notice text: ", t)
		check(label + ": notice text", (t.begins_with("You caught a") and t.split("\n")[0].ends_with("!") and t.contains("in your collection: ")) if win else t == "The fish got away...")
		check(label + ": notice icon", popup().notice_icon.visible == win)
		check(label + ": hook knows the result at once (RESULT phase)", hook.phase == hook.Phase.RESULT)
		var nr: Rect2 = popup().notice.get_global_rect()
		print("   notice spans x %.0f..%.0f" % [nr.position.x, nr.end.x])
		check(label + ": notice on the minigame's side, not over the boat", (nr.get_center().x < vw / 2.0) == (boat_x > vw / 2.0) and (boat_x < nr.position.x - 40.0 or boat_x > nr.end.x + 40.0))
		if not win:
			check(label + ": escaping fish turns to face away from the bait", (not hook.fish.visible) or hook.fish_pivot.scale.x == hook._fish_side)   # real swimming fish: the hook fish is hidden and the swimmer swims off
		await frames(45)
		if win:
			check(label + ": caught fish stays on the hook during the notice", hook.fish.visible and hook.fish.modulate.a > 0.99 and hook.body.frame == 1)
		else:
			check(label + ": escaped fish swims away and disappears during the notice", not hook.fish.visible and hook.body.frame == 0)
	var seen := []
	var on_frame := func():
		if hook.phase == hook.Phase.FINISHING:
			seen.append(hook.body.frame)
	hook.body.frame_changed.connect(on_frame)
	var finishing: bool = await wait_until(func(): return hook.phase == hook.Phase.FINISHING, 120)
	check(label + ": after the notice he pulls the line out", finishing and not hook.underwater.visible)
	check(label + ": pop-up removed", popup() == null)
	var x1: float = body.global_position.x
	Input.action_press("row_right")
	await frames(10)
	Input.action_release("row_right")
	check(label + ": cannot row while the line comes out", body.state == HOOK and absf(body.global_position.x - x1) < 0.01)
	var back: bool = await wait_until(func(): return body.state == IDLE, 180)
	hook.body.frame_changed.disconnect(on_frame)
	print("   end-of-Hook frames: ", seen)
	check(label + ": end of Hook plays 2,3,5 then casts back 3,2 (never frame 4)", seen == [2, 3, 5, 3, 2])
	check(label + ": back to Idle after the Hook animation", back and not hook.visible)
	check(label + ": fishing_finished(%s)" % win, finished_log.size() > 0 and finished_log[-1] == win)

func _initialize() -> void:
	Keys.settings_path = "user://test_settings_none.cfg"   # default keys; never the real settings
	Tutorial.enabled = false   # the Map 1 tutorial is tested in test_round.gd
	ObstacleSpawner.enabled = false   # no obstacles under the line (they are tested in test_obstacles.gd)
	var world: Node = load("res://Maps/Map1.tscn").instantiate()
	world.get_node("FishCollection").save_path = "user://test_fish_collection.cfg"   # never touch the real save
	root.add_child(world)
	body = world.get_node("Player2/CharacterBody2D")
	hook = body.get_node("Visual/PlayerHook")
	body.fishing_finished.connect(func(c): finished_log.append(c))
	hook.min_wait = 0.3
	hook.max_wait = 0.4
	hook.swim_time = 0.4
	await frames(5)
	check("starts in Idle", body.state == IDLE)
	# Map 1 starts with no fish: fill the water quickly for this test (a fish of every kind
	# every 3 s; the real timing is tested in test_round.gd).
	var spawner: Node = world.get_node("FishSpawner")
	spawner.normal_interval = 3.0
	spawner.rare_start_time = 0.0
	spawner.rare_interval = 3.0
	spawner.plan_round()
	await wait_until(func(): return spawner.get_fish().size() >= 10, 1200)

	await run_fish(true, "CATCH")
	await frames(5)
	await run_fish(false, "ESCAPE")
	await frames(5)

	# Rowing before a bite cancels fishing.
	await press_key(KEY_F)
	await frames(3)
	Input.action_press("row_left")
	await frames(5)
	Input.action_release("row_left")
	check("CANCEL: rowing before a bite -> Row, no pop-up, line hidden", body.state == ROW and popup() == null and not hook.visible and hook.phase == hook.Phase.NONE)
	await frames(200)
	check("CANCEL: boat stops -> Idle again", body.state == IDLE)

	# Standalone minigame (main menu > Play): must not end by itself any more, and the meter
	# must not drop during the grace time.
	world.queue_free()
	await frames(2)
	var game: Node = load("res://Fishing action/Fishing action.tscn").instantiate()
	root.add_child(game)
	var fs: Sprite2D = game.get_node("fish")
	fs.stop()
	game.get_node("Timer").timeout.disconnect(fs._on_timer_timeout)
	fs.position.y = 26   # far from the green bar
	var meter: TextureProgressBar = game.get_node("%TextureProgressBar")
	var v0: float = meter.value
	await frames(48)     # 0.8 s < grace_time
	check("STANDALONE: meter does not drop during the grace time", meter.value == v0)
	await frames(360)    # 6 s more: meter reaches 0
	check("STANDALONE: meter emptied but minigame did not freeze/end", meter.value == meter.min_value and not game.is_finished)

	print("RESULT: %d failed" % fails)
	quit(1 if fails > 0 else 0)



