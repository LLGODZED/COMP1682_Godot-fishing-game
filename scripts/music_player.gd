extends AudioStreamPlayer

## Background music. It starts by itself and plays again and again (loops) until:
## - the scene is left (the main menu when a map is chosen, a map on Return to Title Screen,
##   Quit, Try Again or Go to Map N), or
## - the map is finished (the catch that completes it: FishCollection.map_completed): then it
##   fades out.
## It keeps playing while the game is paused (Paused, the Collection screen, Time's Up).
## With no sound device (Godot's "Dummy" audio driver: headless runs, the tests) it does not
## start the stream - nothing could be heard, and a stream still playing when such a run quits
## is reported as leaked - but it acts the same (is_music_on(), the loop, the fade-out).
## Its volume is the master volume (the Master bus) x its own music volume from
## Settings > Audio (res://scripts/audio_settings.gd): `track` "menu" for the main menu, or the
## map's id ("map1"...).
##
## Put one in main.tscn (track "menu", stream = the menu music) and one in every map scene
## (instance res://Sounds/MusicPlayer.tscn, track empty): a map's music is its map setting
## `music` (res://Maps/mapN.tres), so it can be changed in the Inspector.
## Other nodes find them with:  get_tree().get_nodes_in_group("music_players")

const AudioSettings = preload("res://scripts/audio_settings.gd")
const Maps = preload("res://Maps/maps.gd")

## "menu", or a map id ("map1"...). Empty: the map being played (its id and its `music`).
@export var track := ""
## Seconds the music fades out when the map is finished.
@export var fade_out_time := 1.5

var _stopped := false
var _on := false          # the music is on (also with no sound device)
var _fade: Tween


static var _quitting := false


func _enter_tree() -> void:
	add_to_group("music_players")
	# Closing the window quits through quit_game() (music stopped first), not at once.
	get_tree().auto_accept_quit = false


func _exit_tree() -> void:
	# The next scene may have no music: then the window's close button quits at once again.
	var others := get_tree().get_nodes_in_group("music_players").filter(func(p): return p != self)
	if others.is_empty():
		get_tree().auto_accept_quit = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_game(get_tree())


## Quit the game, but stop the music first and give the sound server a moment to let it go:
## a song still playing when the game closes is reported in the Output as "ObjectDB instances
## were leaked at exit" (seen with the real WASAPI driver, 2026-11-23). The sound effects (group
## "sfx_players": res://character/boat_sounds.gd and the Settings screen's SFX sound) are stopped
## too. The window's close button (NOTIFICATION_WM_CLOSE_REQUEST, with auto_accept_quit off while
## a music player is in the scene) and the main menu's Quit button use it.
static func quit_game(tree: SceneTree) -> void:
	if _quitting:
		return
	_quitting = true
	for p in tree.get_nodes_in_group("music_players"):
		p._stopped = true
		p._on = false
		p.stop()
	for p in tree.get_nodes_in_group("sfx_players"):
		if p.has_method("stop"):
			p.stop()
	if has_sound_device():
		await tree.create_timer(0.2, true, false, true).timeout   # also while paused
	tree.quit()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # also while the game is paused
	if track == "":
		var m: Resource = Maps.current(get_tree())
		track = m.map_id
		if stream == null:
			stream = m.get("music")
	AudioSettings.ensure()
	refresh_volume()
	_make_loop()
	finished.connect(_on_finished)
	if track != AudioSettings.MENU_TRACK:
		var collection := get_tree().get_first_node_in_group("fish_collection")
		if collection and collection.has_signal("map_completed"):
			collection.map_completed.connect(_on_map_completed)
	start_music()


## Start (or restart) the music from the beginning.
func start_music() -> void:
	if _stopped or stream == null:
		return
	_on = true
	if has_sound_device():
		play()


## False with Godot's "Dummy" audio driver (no sound can be heard: headless runs, the tests).
static func has_sound_device() -> bool:
	return AudioServer.get_driver_name() != "Dummy"


## Set the volume from Settings > Audio (called again when the settings change).
func refresh_volume() -> void:
	if _stopped:
		return
	var v := AudioSettings.music_volume(track)
	volume_db = linear_to_db(v) if v > 0.0 else -80.0


## True while the music plays (not after the map was finished).
func is_music_on() -> bool:
	return _on and not _stopped


## Fade the music out and stop it for good (the map is finished).
func stop_music() -> void:
	if _stopped:
		return
	_stopped = true
	if _fade:
		_fade.kill()
	_fade = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_fade.tween_property(self, "volume_db", -60.0, maxf(fade_out_time, 0.01))
	_fade.tween_callback(_end)


func _end() -> void:
	_on = false
	stop()


func _make_loop() -> void:
	# MP3 and Ogg streams can loop by themselves (no gap); "finished" restarts any other kind.
	if stream and "loop" in stream:
		stream.set("loop", true)


func _on_finished() -> void:
	start_music()   # play again from the start (streams that cannot loop by themselves)


func _on_map_completed(_map_id: String) -> void:
	stop_music()
