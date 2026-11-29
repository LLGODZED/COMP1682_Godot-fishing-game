extends SceneTree

# Checks the sound effects with the real sound driver (the tests use the silent Dummy driver, where
# nothing really plays): opens Map 1 in a window with the Master bus MUTED (nothing is heard), rows,
# drops the line, moves it, lets a fish bite, pulls in the Fishing action and wins it (the fish
# splash), and prints which
# AudioStreamPlayer really plays at each moment, that the loops keep playing (they loop), and that
# the sounds really pause with the game. Ends with MusicPlayer.quit_game() (no "leaked" warning).
# It waits by real seconds (sound plays in real time), so run it WITHOUT --fixed-fps.
# Test save user://sfx_check_collection.cfg (deleted at the end), default keys, tutorial and
# obstacles off. Not while the owner is playing (it opens a window).
# Usage: Godot.exe --path <project> --script res://tools/sfx_check.gd

const Keys = preload("res://scripts/keys.gd")
const Tutorial = preload("res://UI/tutorial.gd")
const ObstacleSpawner = preload("res://Obstacles/obstacle_spawner.gd")
const MusicPlayer = preload("res://scripts/music_player.gd")
const SAVE := "user://sfx_check_collection.cfg"

var fails := 0


func check(label: String, cond: bool) -> void:
	print(("PASS  " if cond else "FAIL  ") + label)
	if not cond:
		fails += 1


## Wait `seconds` of real time (also while the game is paused).
func secs(seconds: float) -> void:
	await create_timer(seconds, true, false, true).timeout


## Wait until cond is true (or `seconds` have passed); true if it became true.
func wait_until(cond: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await process_frame
	return cond.call()


## Seconds (real time) out of `seconds` in which the player was playing.
func playing_time(p: AudioStreamPlayer, seconds: float) -> float:
	var on := 0.0
	var last := Time.get_ticks_msec()
	var end := last + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame
		var now := Time.get_ticks_msec()
		if p.playing:
			on += (now - last) / 1000.0
		last = now
	return on


func _initialize() -> void:
	Keys.settings_path = "user://test_settings_none.cfg"
	Tutorial.enabled = false
	ObstacleSpawner.enabled = false
	_run()


func _run() -> void:
	var master := AudioServer.get_bus_index("Master")
	print("driver: %s, output device: %s" % [AudioServer.get_driver_name(), AudioServer.output_device])
	var world: Node = load("res://Maps/Map1.tscn").instantiate()
	world.get_node("FishCollection").save_path = SAVE
	root.add_child(world)
	AudioServer.set_bus_mute(master, true)   # after the map applied the sound settings: silent
	await process_frame
	AudioServer.set_bus_mute(master, true)
	var body: Node = world.get_node("Player2/CharacterBody2D")
	var hook: Node = body.get_node("Visual/PlayerHook")
	var sounds: Node = body.get_node("Sounds")
	var spawner: Node = world.get_node("FishSpawner")
	spawner.max_fish = 0
	for f in spawner.get_fish():
		f.queue_free()
	check("real sound driver (not Dummy)", MusicPlayer.has_sound_device())
	await secs(0.5)

	# Rowing 2.4 s: 3 strokes of 0.8 s, each splash 0.5 s long -> about 1.5 s of splashing.
	Input.action_press(&"row_right")
	var splash := await playing_time(sounds.player("row"), 2.4)
	check("rowing 2.4 s: the splashes really play, with gaps between strokes (%.2f s of sound)" % splash, \
		splash > 1.0 and splash < 2.1)
	await wait_until(func(): return sounds.player("row").playing, 1.0)
	paused = true
	await secs(0.1)
	var splash_paused: bool = sounds.player("row").stream_paused
	paused = false
	Input.action_release(&"row_right")
	check("paused while a splash plays: it pauses", splash_paused)
	await wait_until(func(): return body.is_fishing() == false and body.is_rowing() == false, 5.0)

	body.start_fishing()
	await secs(0.05)
	check("casting: the whoosh plays", sounds.player("cast").playing)
	await secs(1.0)
	Input.action_press(&"line_down")
	await secs(0.3)
	check("moving the line: the reel sound plays", sounds.player("line").playing)
	# Down for 1.2 s in all, then straight up for 1.4 s: 2.6 s of moving, longer than the 2 s clip.
	var gaps := 0
	var end_down := Time.get_ticks_msec() + 900
	while Time.get_ticks_msec() < end_down:
		await process_frame
		gaps += 0 if sounds.player("line").playing else 1
	Input.action_release(&"line_down")
	Input.action_press(&"line_up")
	var end_up := Time.get_ticks_msec() + 1400
	while Time.get_ticks_msec() < end_up:
		await process_frame
		gaps += 0 if sounds.player("line").playing else 1
	var depth: float = hook.bait_depth()
	Input.action_release(&"line_up")
	check("the line sound loops: no gap in 2.6 s of moving the line down and up (longer than its 2 s clip)", \
		gaps == 0 and depth > hook.min_bait_depth() + 0.01)
	await secs(0.3)
	check("let go: the line sound has stopped (faded out)", not sounds.player("line").playing)

	var fish: Node2D = spawner.spawn(load("res://Maps/map1.tres").fish_types[0], hook.hook_end.to_global(hook.FISH_ON_BAIT) + Vector2(4, 0), 1)
	fish._depth = fish.position.y - fish._wave_offset()
	fish._target_depth = fish._depth
	var bite_heard := false
	var popup: Node = null
	var end := Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < end:
		await process_frame
		bite_heard = bite_heard or sounds.player("bite").playing
		popup = get_first_node_in_group("fishing_popup")
		if popup:
			break
	check("a fish bites: the catch sound plays (before the Fishing action opens)", bite_heard and popup != null)
	if popup:
		await secs(0.2)
		Input.action_press(&"pull")
		await secs(0.2)
		var reel_on: bool = sounds.player("reel").playing
		await secs(1.8)   # longer than the 1.6 s clip
		var reel_loops: bool = sounds.player("reel").playing
		paused = true
		await secs(0.1)
		var reel_paused: bool = sounds.player("reel").stream_paused
		paused = false
		await secs(0.1)
		var reel_again: bool = sounds.player("reel").playing and not sounds.player("reel").stream_paused
		Input.action_release(&"pull")
		await secs(0.3)
		check("pulling: the reel plays, loops (after 2 s), pauses with the game and goes on", reel_on and reel_loops \
			and reel_paused and reel_again)
		check("let go: the reel has stopped", not sounds.player("reel").playing)
		Input.action_press(&"pull")
		await secs(0.2)
		popup.minigame._end_minigame(true)
		await secs(0.3)
		var quiet_notice: bool = not sounds.player("fish_out").playing
		Input.action_release(&"pull")
		check("the Fishing action ends: the reel has stopped", not sounds.player("reel").playing)
		await wait_until(func(): return not hook.underwater.visible, 4.0)
		await secs(0.1)
		check("the fish is caught: no splash during the notice, then it plays when the line comes out of the water", \
			quiet_notice and sounds.player("fish_out").playing)
	print("RESULT: %d failed" % fails)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	# Quit while a sound plays (the bite again), the way the game quits: no "leaked" warning.
	sounds.player("bite").play()
	MusicPlayer.quit_game(self)
