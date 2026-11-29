extends SceneTree

# Screenshots: line at the sea floor (both facings), line on a dome, boat at far left/right,
# fish touching the bait, pop-up with the 10 s timer. Temporary save file, default keys.
const TEST_SAVE := "user://shot_fish_collection.cfg"
const Keys = preload("res://scripts/keys.gd")
const MusicPlayer = preload("res://scripts/music_player.gd")
const Tutorial = preload("res://UI/tutorial.gd")
const ObstacleSpawner = preload("res://Obstacles/obstacle_spawner.gd")
var out_dir: String
var world
var body
var hook
var spawner

func shot(name: String, region := Rect2i()) -> void:
	for i in 2:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if region.size != Vector2i.ZERO:
		img = img.get_region(region)
	img.save_png("%s/%s.png" % [out_dir, name])

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func row_to(x: float) -> void:
	var act := "row_right" if x > body.global_position.x else "row_left"
	Input.action_press(act)
	var n := 0
	while absf(body.global_position.x - x) > 10.0 and n < 1500:
		await physics_frame
		n += 1
	Input.action_release(act)
	n = 0
	while body.state != 1 and n < 600:
		await physics_frame
		n += 1

func fish_line_down() -> void:
	body.start_fishing()
	await frames(50)
	Input.action_press("line_down")
	await frames(300)
	Input.action_release("line_down")
	await frames(5)

func popup():
	for c in body.get_children():
		if c is FishingPopup:
			return c
	return null

func _initialize() -> void:
	Keys.settings_path = "user://test_settings_none.cfg"   # default keys; never the real settings
	preload("res://scripts/audio_settings.gd").ensure()
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), true)   # the music is not heard
	Tutorial.enabled = false   # the tutorial has its own shots (tools/screenshots_round.gd)
	ObstacleSpawner.enabled = false   # the line shots need no obstacle under the line (own shots in screenshots_round.gd)
	out_dir = OS.get_cmdline_user_args()[0]
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	world = load("res://Maps/Map1.tscn").instantiate()
	world.get_node("FishCollection").save_path = TEST_SAVE
	root.add_child(world)
	body = world.get_node("Player2/CharacterBody2D")
	hook = body.get_node("Visual/PlayerHook")
	spawner = world.get_node("FishSpawner")
	await frames(240)
	await shot("1_world")
	# keep fish away from the line for the depth shots
	spawner.max_fish = 0
	for f in spawner.get_fish():
		f.queue_free()
	await frames(2)
	# line to the sand, facing right
	await row_to(560.0)
	await fish_line_down()
	await shot("2_line_floor_right")
	body.reel_in()
	# facing left over the middle
	await row_to(520.0)
	await fish_line_down()
	await shot("3_line_floor_left")
	body.reel_in()
	# over the right dome
	await row_to(980.0)
	await fish_line_down()
	await shot("4_line_dome")
	body.reel_in()
	# far left and far right
	await row_to(60.0)
	await shot("5_far_left")
	await row_to(1110.0)
	await shot("6_far_right")
	# a fish swims into the bait
	await row_to(640.0)
	spawner.max_fish = 10
	body.start_fishing()
	await frames(60)

	var bait: Vector2 = hook.hook_end.to_global(hook.FISH_ON_BAIT)
	var f = spawner.spawn(load("res://Fish/types/mackerel.tres"), Vector2(bait.x - 120, bait.y), 1)   # mackerel coming from the left
	f.lifetime = 0.0
	f._depth = bait.y
	f._target_depth = bait.y
	f._style = 0   # swim straight for the shot
	await frames(40)
	await shot("7_fish_near_bait")
	var n := 0
	while popup() == null and n < 600:
		await physics_frame
		n += 1
	await frames(30)
	await shot("8_popup_timer")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	print("done")
	MusicPlayer.quit_game(self)   # music stopped first: no "leaked at exit" warning
