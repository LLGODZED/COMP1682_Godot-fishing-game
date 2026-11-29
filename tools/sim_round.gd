extends SceneTree

# Plays one round of a map by itself (Map 1: 6, Map 2: 8, Map 3: 10 minutes), like a careful
# player, and prints how many of the
# map's kinds it caught and when. Used to check that finishing a map is possible (not a test).
# The "player": goes for a rare fish it has not caught yet (gold outline) - rows ahead of it and
# hangs the bait at its depth; otherwise for the nearest kind it has not caught yet. Every bite
# is played; it wins the Fishing action after `win_after` seconds (a real player needs 3.6 s at
# best, 2.8 s in Map 1). Saves to a test file (never the real collection) in which the maps before this one are
# finished, so this map is open; default keys.
# Obstacles (since 2026-11-24): like a careful player it does not fish where an old boot, shoe or
# tire is in the way of the line (it rows a little to the side first, or picks another fish) and
# never moves the bait into one; if the hook still gets stuck it waits (counted as "snags").
# Usage: godot --headless --fixed-fps 60 --path <project> --script res://tools/sim_round.gd -- map=map1 seed=1
const Maps = preload("res://Maps/maps.gd")
const FishTypes = preload("res://Fish/fish_types.gd")
const Keys = preload("res://scripts/keys.gd")
const Tutorial = preload("res://UI/tutorial.gd")
const SAVE := "user://sim_collection.cfg"
const IDLE := 1
const HOOK := 2

var win_after := 5.0
var body
var hook
var spawner
var coll
var timer
var water


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func popup():
	for c in body.get_children():
		if c is FishingPopup:
			return c
	return null


func bait_x() -> float:
	return body.global_position.x + (49.0 if body.visual.scale.x > 0.0 else -49.0)


func uncaught(f) -> bool:
	return coll.get_count(f.fish_data) == 0


func pick_target():
	var best = null
	var best_score := INF
	for f in spawner.get_fish():
		if not uncaught(f) or f.modulate.a < 0.85:
			continue
		var score := absf(f.global_position.x - body.global_position.x)
		if FishTypes.is_rare(f.fish_data):
			score -= 2000.0   # rare first
		if score < best_score:
			best_score = score
			best = f
	return best


func release_all() -> void:
	for a in [&"row_left", &"row_right", &"line_up", &"line_down"]:
		Input.action_release(a)


# An obstacle in the way of the line at the boat (anywhere from the surface down to `deep`)?
func path_blocked(deep: float) -> bool:
	var x := bait_x()
	for o in get_nodes_in_group("obstacles"):
		var r: Rect2 = o.hit_rect().grow(6.0)
		if r.position.x < x + 10.0 and r.end.x > x - 10.0 and r.position.y < deep + 12.0:
			return true
	return false


# Would the bait touch an obstacle if it moved `dy` pixels?
func bait_would_touch(dy: float) -> bool:
	var r: Rect2 = hook.bait_rect()
	var moved := Rect2(r.position + Vector2(0.0, dy), r.size).grow(2.0)
	for o in get_nodes_in_group("obstacles"):
		if o.touches(moved):
			return true
	return false


# Row until the bait is at `goal_x` (or it would have to turn), then wait for the boat to stop.
func row_to(goal_x: float) -> void:
	var dir := signf(goal_x - bait_x())
	if absf(goal_x - bait_x()) > 20.0:
		Input.action_press(&"row_right" if dir > 0.0 else &"row_left")
		var rowed := 0
		while absf(goal_x - bait_x()) > 20.0 and rowed < 600 and signf(goal_x - bait_x()) == dir:
			await frames(1)
			rowed += 1
		release_all()
	var stopped := 0
	while body.state != IDLE and stopped < 400:
		await frames(1)
		stopped += 1


func _initialize() -> void:
	Keys.settings_path = "user://test_settings_none.cfg"
	Tutorial.enabled = false   # the bot does not need the Map 1 tutorial (it only holds the round)
	var map_id := "map1"
	var seed_value := 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("map="):
			map_id = arg.substr(4)
		elif arg.begins_with("seed="):
			seed_value = int(arg.substr(5))
		elif arg.begins_with("win="):
			win_after = float(arg.substr(4))
	seed(seed_value)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	var m: Resource = Maps.by_id(map_id)
	# The maps before this one count as finished in the test save, so this map is open and can be
	# finished (a locked map is only practice: it could never print FINISHED).
	var before := []
	for other in Maps.ALL:
		if other == m:
			break
		before.append(other.map_id)
	if not before.is_empty():
		var progress := ConfigFile.new()
		progress.set_value("progress", "completed", before)
		progress.save(SAVE)
	var world: Node = load(m.scene_path).instantiate()
	world.get_node("FishCollection").save_path = SAVE
	root.add_child(world)
	await frames(5)
	body = world.get_node("Player2/CharacterBody2D")
	hook = body.get_node("Visual/PlayerHook")
	spawner = world.get_node("FishSpawner")
	coll = world.get_node("FishCollection")
	timer = world.get_node("MapTimer")
	water = world.get_node("Water")
	print("   %s is open (can be finished): %s, %d obstacles" % [map_id, coll.is_unlocked(map_id),
		get_nodes_in_group("obstacles").size()])
	var new_kinds := []
	var catches := 0
	var bites := 0
	var snags := 0
	var moved_aside := 0
	while not timer.is_over() and not coll.is_completed(map_id):
		# --- choose a fish and row ahead of it
		var target = pick_target()
		if target != null:
			var goal: float = target.global_position.x + target.travel * 120.0
			var dir := signf(goal - bait_x())
			if absf(goal - bait_x()) > 30.0:
				Input.action_press(&"row_right" if dir > 0.0 else &"row_left")
				var rowed := 0
				while absf(goal - bait_x()) > 20.0 and rowed < 600 and is_instance_valid(target):
					await frames(1)
					rowed += 1
					if not is_instance_valid(target):
						break   # it has left the map
					goal = target.global_position.x + target.travel * 120.0
					if signf(goal - bait_x()) != dir:
						break
				release_all()
		var stopped := 0
		while body.state != IDLE and stopped < 400:
			await frames(1)
			stopped += 1
		if timer.is_over():
			break
		# --- an obstacle in the way of the line: row a little to the side (right, left, further)
		var deep: float = water.surface_y + 100.0
		if target != null and is_instance_valid(target):
			deep = maxf(deep, target.global_position.y)
		var aside := 0
		while path_blocked(deep) and aside < 4 and not timer.is_over():
			await row_to(bait_x() + 70.0 * (aside + 1) * (1.0 if aside % 2 == 0 else -1.0))
			aside += 1
			moved_aside += 1
		if path_blocked(deep):
			await frames(30)
			continue   # no free spot here: pick a fish again
		# --- fish: bait at the target's depth, wait for a bite (at most 15 s)
		body.start_fishing()
		await frames(50)
		var waited := 0
		while popup() == null and waited < 900 and not timer.is_over():
			if hook.is_snagged() or body.state != HOOK:
				break
			if is_instance_valid(target) and not target.leaving:
				var want: float = target.global_position.y
				var at: float = hook.hook_end.to_global(hook.FISH_ON_BAIT).y
				Input.action_release(&"line_up")
				Input.action_release(&"line_down")
				if want > at + 4.0 and not bait_would_touch(6.0):
					Input.action_press(&"line_down")
				elif want < at - 4.0 and not bait_would_touch(-6.0):
					Input.action_press(&"line_up")
				# It has gone past the bait: look for another one.
				if (target.global_position.x - bait_x()) * target.travel > 60.0 and waited > 120:
					break
			elif waited > 120:
				break
			await frames(1)
			waited += 1
		release_all()
		if hook.is_snagged():
			snags += 1
			var out := 0
			while body.state != IDLE and out < 600:
				await frames(1)
				out += 1
			continue
		if popup() == null:
			body.reel_in()
			await frames(2)
			continue
		# --- the Fishing action: won after win_after seconds
		bites += 1
		var p = popup()
		var kind: Resource = p.fish
		var count_before: int = coll.get_count(kind)
		await frames(int(win_after * 60.0) - 6)
		if is_instance_valid(p) and not p.notice.visible:
			# The player has kept the green bar on the fish: the fish sits in the bar, meter almost full.
			var game = p.minigame
			var fs: Sprite2D = game.get_node("fish")
			fs.stop()
			game.get_node("Timer").timeout.disconnect(fs._on_timer_timeout)
			fs.position.y = game.get_node("outside").position.y + game.green_bar.position.y
			game.get_node("%TextureProgressBar").value = 96
		var closing := 0
		while body.state != IDLE and closing < 900:
			await frames(1)
			closing += 1
		if coll.get_count(kind) > count_before:
			catches += 1
			if count_before == 0:
				new_kinds.append("%s %s%s" % [_clock(), kind.item_name, " (rare)" if FishTypes.is_rare(kind) else ""])
	release_all()
	var kinds: int = coll.get_kinds_caught(map_id)
	print("SIM %s seed %d win %.1f s: %d/%d kinds, %d catches of %d bites, %s" % [map_id, seed_value, win_after, kinds, coll.all_fish(map_id).size(), catches, bites,
		("FINISHED at " + _clock()) if coll.is_completed(map_id) else "time up"])
	print("   new kinds: ", ", ".join(new_kinds))
	print("   obstacles: rowed aside %d times, hook stuck %d times" % [moved_aside, snags])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	quit()


func _clock() -> String:
	var used: float = timer.get_time_limit() - timer.time_left()
	return "%d:%02d" % [floori(used / 60.0), int(used) % 60]
