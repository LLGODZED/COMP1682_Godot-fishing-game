extends SceneTree

# Sound effects (2026-11-24, the owner's 5 sounds cut and edited by tools/make_sfx.gd into
# Sounds/SFX; played by character/boat_sounds.gd, the "Sounds" child of the player in every map).
# 1. The clips: made from the owner's 5 sounds (by uid), the right length, not silent, never
#    clipping; the line and the reel loop, the others play once.
# 2. The SFX volume: "sfx" in the sound settings (default 80 %), the "SFX" bus (sends to Master),
#    used at once, muted at 0, saved and loaded.
# 3. Every map: rowing (A / D) splashes once per oar stroke (not while gliding, a different splash
#    each time), the line drop (F) whooshes, moving the line (W / S) reels only while it really
#    moves (not while it drops in, not at the top / bottom), a fish biting plays the catch sound
#    (before the Fishing action opens), the Fishing action reel plays only while pulling and stops
#    when the game ends; every sound is on the SFX bus; the sounds wait while the game is paused.
# 4. Settings > Audio: a "Sound effects (SFX)" slider under the master volume, in the main menu
#    and in the Paused menu of a map (with the master volume and that map's music); moving it
#    changes the SFX bus at once (also while paused) and plays a short sound (not more than every
#    0.3 s); Save settings keeps it, Cancel and Return to default put it back; everything fits the
#    panel.
# Music and sound are never heard (Godot's Dummy driver): the sounds count what they play.
# Uses a test save and its own settings file (never the real ones).
# Usage: godot --headless --fixed-fps 60 --path <project> --script tests/test_sfx.gd
const TEST_SAVE := "user://test_sfx_collection.cfg"
const TEST_SETTINGS := "user://test_sfx_settings.cfg"
const Maps = preload("res://Maps/maps.gd")
const Keys = preload("res://scripts/keys.gd")
const AudioSettings = preload("res://scripts/audio_settings.gd")
const Tutorial = preload("res://UI/tutorial.gd")
const ObstacleSpawner = preload("res://Obstacles/obstacle_spawner.gd")
const ROW := 0
const IDLE := 1
const HOOK := 2
# The owner's sounds (uid) and what was made from each.
const SOURCES := {
	"uid://dudeap8xh12x3": ["juliush-footsteps-in-water-nature-sounds-8185.mp3", ["row_1", "row_2", "row_3", "row_4"]],
	"uid://damoyjrsicfx2": ["freesound_community-spinning-reel-27903.mp3", ["line_loop"]],
	"uid://drbgahhh04vna": ["spinopel-fishing-rod-whoosh-411640.mp3", ["cast"]],
	"uid://c78xqaeruoa2m": ["stu9-catch-357083.mp3", ["bite"]],
	"uid://cctye7djiulxp": ["audiopapkin-fishing-reel-302355.mp3", ["reel_loop"]],
	"uid://cg1endn4pys3p": ["freesound_community-fish-jumping-splash-2-96871.mp3", ["fish_out"]],
}
# Clip -> [shortest, longest] seconds.
const LENGTHS := {"row_1": [0.45, 0.55], "row_2": [0.45, 0.55], "row_3": [0.45, 0.55], "row_4": [0.45, 0.55],
	"line_loop": [1.5, 2.5], "reel_loop": [1.0, 2.5], "cast": [0.15, 0.35], "bite": [0.3, 0.45],
	"fish_out": [1.4, 1.8]}
const SOUNDS := ["row", "line", "cast", "bite", "reel", "fish_out"]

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


func near(a: float, b: float) -> bool:
	return absf(a - b) < 0.02


## True if the loop stays off (and does not start) for n frames.
func stays_off(sounds: Node, id: String, n: int) -> bool:
	var count: int = sounds.played[id]
	for i in n:
		if sounds.is_on(id) or sounds.played[id] != count:
			return false
		await process_frame
	return not sounds.is_on(id) and sounds.played[id] == count


func sfx_bus_volume() -> float:
	var i := AudioServer.get_bus_index(AudioSettings.SFX_BUS)
	return 0.0 if AudioServer.is_bus_mute(i) else db_to_linear(AudioServer.get_bus_volume_db(i))


func _initialize() -> void:
	Keys.settings_path = TEST_SETTINGS   # never the real settings
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	Tutorial.enabled = false               # the tutorial is tested in test_round.gd
	ObstacleSpawner.enabled = false        # a bait touching an obstacle would get stuck, not bite
	Keys.ensure()
	AudioSettings.ensure()
	check_clips()
	check_volume_setting()
	for m in Maps.ALL:
		await check_map(m)
	await check_settings_screen()
	await check_paused_settings()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	print("RESULT: %d failed" % fails)
	quit(1 if fails > 0 else 0)


# --- 1. The clips -------------------------------------------------------------------------------

func peak_db(stream: AudioStream) -> float:
	var pb := stream.instantiate_playback()
	pb.start(0.0)
	var peak := 0.0
	var left := int(stream.get_length() * AudioServer.get_mix_rate())
	while left > 0:
		var chunk: PackedVector2Array = pb.mix_audio(1.0, mini(4096, left))
		if chunk.is_empty():
			break
		for v in chunk:
			peak = maxf(peak, maxf(absf(v.x), absf(v.y)))
		left -= chunk.size()
	return linear_to_db(maxf(peak, 1e-5))


func check_clips() -> void:
	for uid: String in SOURCES:
		var path := ResourceUID.get_id_path(ResourceUID.text_to_id(uid)) if ResourceUID.has_id(ResourceUID.text_to_id(uid)) else ""
		check("%s is the owner's %s" % [uid, SOURCES[uid][0]], path == "res://Sounds/Action sounds/" + SOURCES[uid][0])
		for clip: String in SOURCES[uid][1]:
			var w := load("res://Sounds/SFX/%s.wav" % clip) as AudioStreamWAV
			if w == null:
				check("Sounds/SFX/%s.wav loads" % clip, false)
				continue
			var len_ok: bool = w.get_length() >= LENGTHS[clip][0] and w.get_length() <= LENGTHS[clip][1]
			var loops := w.loop_mode == AudioStreamWAV.LOOP_FORWARD
			var p := peak_db(w)
			print("   %s: %.2f s, peak %.1f dB, loop %s" % [clip, w.get_length(), p, loops])
			check("%s.wav (from %s): %.2f s, %s, loud enough and not clipping (peak %.1f dB)" % [clip, SOURCES[uid][0],
				w.get_length(), "loops" if clip.ends_with("_loop") else "plays once", p],
				len_ok and loops == clip.ends_with("_loop") and p > -8.0 and p < -0.3)


# --- 2. The SFX volume --------------------------------------------------------------------------

func check_volume_setting() -> void:
	var d := AudioSettings.defaults()
	check("the sound settings have \"sfx\" (default 80 %)", d.has("sfx") and near(d["sfx"], 0.8))
	var i := AudioServer.get_bus_index(AudioSettings.SFX_BUS)
	check("there is an \"SFX\" audio bus that goes to Master", i > 0 and AudioServer.get_bus_send(i) == &"Master")
	check("the SFX bus is at 80 %", near(sfx_bus_volume(), 0.8) and near(AudioSettings.sfx_volume(), 0.8))
	var v := AudioSettings.current()
	v["sfx"] = 0.35
	AudioSettings.apply(v)
	check("apply(): the SFX bus at 35 % at once, the master volume as it was", near(sfx_bus_volume(), 0.35) \
		and near(AudioSettings.master_volume(), 0.8))
	v["sfx"] = 0.0
	AudioSettings.apply(v)
	check("SFX 0 %: the SFX bus is muted", AudioServer.is_bus_mute(i))
	v["sfx"] = 0.6
	AudioSettings.save(v)
	var cfg := ConfigFile.new()
	cfg.load(TEST_SETTINGS)
	check("saved in [audio] sfx and loaded again (60 %)", near(float(cfg.get_value("audio", "sfx", -1.0)), 0.6) \
		and near(AudioSettings.load_saved()["sfx"], 0.6) and not AudioServer.is_bus_mute(i))
	AudioSettings.save(AudioSettings.defaults())


# --- 3. Every map -------------------------------------------------------------------------------

func check_map(m: Resource) -> void:
	var name: String = m.display_name
	var world: Node = load(m.scene_path).instantiate()
	world.get_node("FishCollection").save_path = TEST_SAVE
	root.add_child(world)
	await frames(3)
	var body: Node = world.get_node("Player2/CharacterBody2D")
	var hook: Node = body.get_node("Visual/PlayerHook")
	var spawner: Node = world.get_node("FishSpawner")
	spawner.max_fish = 0   # no fish come by themselves here
	for f in spawner.get_fish():
		f.queue_free()
	var sounds: Node = body.get_node_or_null("Sounds")
	check("%s: the player has its sound effects (node Sounds)" % name, sounds != null)
	if sounds == null:
		world.queue_free()
		return
	var on_bus := true
	for id in SOUNDS:
		var p: AudioStreamPlayer = sounds.player(id)
		on_bus = on_bus and p != null and p.bus == AudioSettings.SFX_BUS
	check("%s: all 6 sounds play on the SFX bus" % name, on_bus)
	check("%s: the right clips (line_loop, cast, bite, reel_loop, fish_out)" % name, \
		sounds.player("line").stream.resource_path.ends_with("line_loop.wav") \
		and sounds.player("cast").stream.resource_path.ends_with("cast.wav") \
		and sounds.player("bite").stream.resource_path.ends_with("bite.wav") \
		and sounds.player("reel").stream.resource_path.ends_with("reel_loop.wav") \
		and sounds.player("fish_out").stream.resource_path.ends_with("fish_out.wav"))
	await wait_until(func(): return body.state == IDLE, 300)

	# Rowing: a splash each time the oar goes into the water (every 0.8 s), none while gliding.
	var start: int = sounds.played["row"]
	var clips := {}
	var last: int = start
	Input.action_press(&"row_right")
	for i in 150:   # 2.5 s
		await process_frame
		if sounds.played["row"] != last:
			last = sounds.played["row"]
			clips[sounds.player("row").stream.resource_path] = true
	Input.action_release(&"row_right")
	var rowed: int = sounds.played["row"] - start
	print("   %s: %d splashes in 2.5 s of rowing, %d different clips" % [name, rowed, clips.size()])
	check("%s: rowing (D) splashes once per oar stroke (3-4 in 2.5 s), with different splashes" % name, \
		rowed >= 3 and rowed <= 4 and clips.size() >= 2 and sounds.player("row").stream.resource_path.contains("row_"))
	var gliding: int = sounds.played["row"]
	await frames(20)
	check("%s: no splash while the boat only glides" % name, sounds.played["row"] == gliding and body.state == ROW)
	await wait_until(func(): return body.state == IDLE, 600)
	# Let go while the oar is in the water, row again while the boat glides: that stroke does not
	# splash a second time; the next stroke does.
	var before: int = sounds.played["row"]
	Input.action_press(&"row_right")
	# The second stroke: the boat has speed by then, so it glides on after A / D is let go.
	await wait_until(func(): return sounds.played["row"] > before + 1 and body.rower.frame == 0, 120)
	Input.action_release(&"row_right")
	await frames(25)   # gliding, longer than SPLASH_GAP (0.3 s)
	var resumed: int = sounds.played["row"]
	var still_in: bool = body.rower.frame == 0 and body.state == ROW
	Input.action_press(&"row_right")
	await frames(3)
	var no_second: bool = sounds.played["row"] == resumed and body.rower.frame == 0
	var next: bool = await wait_until(func(): return sounds.played["row"] > resumed, 60)
	Input.action_release(&"row_right")
	print("   %s: let go on frame 0 and row again: oar still in %s, no second splash %s, next stroke splashes %s" \
		% [name, still_in, no_second, next])
	check("%s: one stroke never splashes twice (let go and row again with the oar in the water), the next one does" % name, \
		still_in and no_second and next)
	await wait_until(func(): return body.state == IDLE, 600)
	# The sounds wait while the game is paused.
	Input.action_press(&"row_left")
	await frames(10)
	paused = true
	await frames(2)
	var at_pause: int = sounds.played["row"]
	# Godot pauses the sound of every player that stops with the game (with no sound device
	# nothing plays here, so this checks that they all stop with the game).
	var all_stop := not sounds.can_process()
	for id in SOUNDS:
		all_stop = all_stop and not sounds.player(id).can_process()
	await frames(90)
	check("%s: paused: every sound waits with the game, no new splash while A is held" % name, all_stop \
		and sounds.played["row"] == at_pause)
	paused = false
	await frames(60)   # a whole oar stroke (0.8 s) and a bit
	check("%s: unpaused: the sounds go on (splashing again)" % name, sounds.can_process() \
		and sounds.player("row").can_process() and sounds.played["row"] > at_pause)
	Input.action_release(&"row_left")
	await wait_until(func(): return body.state == IDLE, 600)

	# Dropping the line (F): the whoosh; no reel sound while it drops in by itself.
	var cast0: int = sounds.played["cast"]
	await key(KEY_F)
	var no_line_while_dropping := true
	for i in 50:
		await process_frame
		no_line_while_dropping = no_line_while_dropping and not sounds.is_on("line")
	check("%s: F drops the line with the whoosh (once)" % name, body.state == HOOK and sounds.played["cast"] == cast0 + 1)
	check("%s: no reel sound while the line drops in by itself" % name, no_line_while_dropping)

	# Moving the line (S / W): the reel only while it really moves.
	var line0: int = sounds.played["line"]
	Input.action_press(&"line_down")
	await frames(20)
	var on_down: bool = sounds.is_on("line")
	Input.action_release(&"line_down")
	await frames(3)
	var off_after: bool = not sounds.is_on("line")
	check("%s: S lowers the line with the reel sound, it stops when S is let go" % name, on_down and off_after \
		and sounds.played["line"] == line0 + 1)
	Input.action_press(&"line_up")
	await frames(10)
	var on_up: bool = sounds.is_on("line")
	await wait_until(func(): return hook.bait_depth() <= hook.min_bait_depth() + 0.01, 400)
	await frames(10)
	var quiet_top := await stays_off(sounds, "line", 200)
	check("%s: W raises it with the reel sound; at the top it stops and stays quiet (3.3 s, a whole bob of the boat) although W is held" \
		% name, on_up and quiet_top)
	Input.action_release(&"line_up")
	Input.action_press(&"line_down")
	await wait_until(func(): return hook.bait_depth() >= hook.max_bait_depth() - 0.01, 600)
	await frames(15)
	var quiet_bottom := await stays_off(sounds, "line", 200)
	check("%s: at the bottom it stops and stays quiet (3.3 s, a whole bob of the boat) although S is held" % name, quiet_bottom)
	Input.action_release(&"line_down")
	Input.action_press(&"line_up")
	await frames(30)   # a little up from the bottom, so a fish fits under the boat
	Input.action_release(&"line_up")
	await frames(5)

	# A fish bites: the catch sound, before the Fishing action opens.
	var bite0: int = sounds.played["bite"]
	var fish: Node2D = spawner.spawn(m.fish_types[0], hook.hook_end.to_global(hook.FISH_ON_BAIT) + Vector2(4, 0), 1)
	fish._depth = fish.position.y - fish._wave_offset()
	fish._target_depth = fish._depth
	var bite_frame := -1
	var popup: Node = null
	for i in 240:
		await process_frame
		if bite_frame < 0 and sounds.played["bite"] > bite0:
			bite_frame = i
		popup = get_first_node_in_group("fishing_popup")
		if popup:
			break
	check("%s: a fish bites: the catch sound plays once, before the Fishing action opens" % name, popup != null \
		and bite_frame >= 0 and sounds.played["bite"] == bite0 + 1)
	if popup == null:
		world.queue_free()
		await frames(2)
		return
	await frames(5)

	# The Fishing action: the reel only while pulling.
	var reel0: int = sounds.played["reel"]
	check("%s: the Fishing action is open: no reel sound before you pull" % name, not sounds.is_on("reel"))
	Input.action_press(&"pull")
	await frames(5)
	var pulling: bool = sounds.is_on("reel")
	Input.action_release(&"pull")
	await frames(3)
	var let_go: bool = not sounds.is_on("reel")
	Input.action_press(&"pull")
	await frames(5)
	var again: bool = sounds.is_on("reel")
	check("%s: the reel plays while you pull (hold Space / Up), stops when you let go, plays again" % name, \
		pulling and let_go and again and sounds.played["reel"] == reel0 + 2)
	var out0: int = sounds.played["fish_out"]
	popup.minigame._end_minigame(true)
	await frames(3)
	check("%s: the reel stops when the Fishing action ends (still pulling)" % name, not sounds.is_on("reel"))
	var caught_notice: bool = popup.notice.visible and popup.notice_label.text.begins_with("You caught")
	Input.action_release(&"pull")
	# The splash comes when the line (with the fish) comes out of the water, not before.
	var quiet_notice := true
	var splash_frame := -1
	var out_frame := -1
	for i in 300:
		if out_frame < 0 and hook.phase == hook.Phase.FINISHING and not hook.underwater.visible:
			out_frame = i
		if splash_frame < 0 and sounds.played["fish_out"] > out0:
			splash_frame = i
		if out_frame < 0 and splash_frame >= 0:
			quiet_notice = false
		if out_frame >= 0 and splash_frame >= 0:
			break
		await process_frame
	print("   %s: line out of the water at frame %d, fish splash at frame %d" % [name, out_frame, splash_frame])
	check("%s: the fish is caught: no splash during 'You caught a ...!', then once when the line and the fish come out of the water" \
		% name, caught_notice and quiet_notice and out_frame > 60 and splash_frame == out_frame \
		and sounds.played["fish_out"] == out0 + 1)
	await wait_until(func(): return body.state == IDLE, 600)
	check("%s: no sound is left on, the splash played only once" % name, not sounds.is_on("line") \
		and not sounds.is_on("reel") and sounds.played["fish_out"] == out0 + 1)

	# A fish that gets away: no fish splash.
	body.start_fishing()
	await frames(50)
	var fish2: Node2D = spawner.spawn(m.fish_types[1], hook.hook_end.to_global(hook.FISH_ON_BAIT) + Vector2(4, 0), 1)
	fish2._depth = fish2.position.y - fish2._wave_offset()
	fish2._target_depth = fish2._depth
	var popup2: Node = null
	for i in 240:
		await process_frame
		popup2 = get_first_node_in_group("fishing_popup")
		if popup2:
			break
	if popup2:
		await frames(5)
		popup2.minigame._end_minigame(false)
		await frames(3)
		var got_away: bool = popup2.notice_label.text == "The fish got away..."
		await wait_until(func(): return body.state == IDLE, 600)
		check("%s: the fish gets away: no fish splash (also not when the line comes out)" % name, got_away \
			and sounds.played["fish_out"] == out0 + 1)
	else:
		check("%s: a second fish bites (for the 'got away' check)" % name, false)
	world.queue_free()
	await frames(3)


# --- 4. Settings > Audio ------------------------------------------------------------------------

func check_settings_screen() -> void:
	var settings: Control = load("res://UI/SettingsMenu.tscn").instantiate()
	root.add_child(settings)
	await frames(2)
	settings.open()
	settings.show_tab("audio")
	await frames(2)
	var grid: GridContainer = settings.get_node("%Audio")
	var names := []
	for c in grid.get_children():
		if c.name.ends_with("_label"):
			names.append(String(c.name).trim_suffix("_label"))
	print("   main menu Audio rows: %s" % [names])
	var s: HSlider = settings.slider("sfx")
	check("main menu Settings > Audio: \"Sound effects (SFX)\" right under the master volume, at 80 %", s != null \
		and names.slice(0, 2) == ["master", "sfx"] and s.visible and s.value == 80 \
		and (grid.get_node("sfx_label") as Label).text == "Sound effects (SFX)")
	var panel: Rect2 = settings.get_node("Panel").get_global_rect()
	var device: Rect2 = settings.get_node("%Device").get_global_rect()
	var last_row: Rect2 = settings.slider("map3").get_global_rect()
	print("   panel %s, last slider %s, device list %s" % [panel, last_row, device])
	check("all the sliders and the device list fit in the panel", panel.encloses(last_row) and panel.encloses(device) \
		and panel.end.y <= 648.0)
	var previews: int = settings.sfx_previews
	s.value = 50
	check("moving it: the SFX bus at 50 % at once, and a short sound effect plays", near(sfx_bus_volume(), 0.5) \
		and settings.sfx_previews == previews + 1)
	s.value = 45
	check("moved again at once: no second sound yet (not more than every 0.3 s)", settings.sfx_previews == previews + 1 \
		and near(sfx_bus_volume(), 0.45))
	await frames(25)
	s.value = 40
	check("0.4 s later: the sound plays again", settings.sfx_previews == previews + 2)
	check("the music volumes did not change", near(AudioSettings.music_volume("map1"), 0.8) \
		and near(AudioSettings.master_volume(), 0.8))
	settings.cancel()
	check("Cancel: the SFX volume is 80 % again", near(sfx_bus_volume(), 0.8) and near(AudioSettings.sfx_volume(), 0.8))
	settings.open("map2")
	settings.show_tab("audio")
	var shown := []
	for id in ["master", "sfx", "menu", "map1", "map2", "map3"]:
		if settings.slider(id).visible:
			shown.append(id)
	check("from a map (Map 2): master volume, SFX and Map 2 music (got %s)" % [shown], shown == ["master", "sfx", "map2"])
	settings.cancel()
	settings.queue_free()
	await frames(2)


func check_paused_settings() -> void:
	var m: Resource = Maps.by_id("map3")
	var world: Node = load(m.scene_path).instantiate()
	world.get_node("FishCollection").save_path = TEST_SAVE
	root.add_child(world)
	await frames(3)
	var pause_menu: Node = world.get_node("PauseMenu")
	pause_menu.pause()
	await frames(2)
	pause_menu.get_node("Panel/VBox/Settings").pressed.emit()
	await frames(2)
	var settings: Control = pause_menu.get_node("SettingsMenu")
	settings.show_tab("audio")
	await frames(2)
	var s: HSlider = settings.slider("sfx")
	check("Map 3 Paused > Settings > Audio has the SFX slider", paused and settings.visible and s.visible \
		and settings.slider("map3").visible and not settings.slider("map1").visible)
	var previews: int = settings.sfx_previews
	s.value = 25
	await frames(2)
	check("while paused: moving it changes the SFX bus at once (25 %) and plays its short sound", paused \
		and near(sfx_bus_volume(), 0.25) and settings.sfx_previews == previews + 1)
	settings.save_settings()
	var cfg := ConfigFile.new()
	cfg.load(TEST_SETTINGS)
	check("Save settings: SFX 25 % kept and saved", near(AudioSettings.sfx_volume(), 0.25) \
		and near(float(cfg.get_value("audio", "sfx", -1.0)), 0.25))
	pause_menu.get_node("Panel/VBox/Settings").pressed.emit()
	await frames(2)
	settings.return_to_default()
	cfg.load(TEST_SETTINGS)
	check("Return to default settings (from the map): SFX 80 % again, saved", near(sfx_bus_volume(), 0.8) \
		and near(float(cfg.get_value("audio", "sfx", -1.0)), 0.8))
	settings.cancel()
	pause_menu.resume()
	await frames(2)
	world.queue_free()
	await frames(3)
