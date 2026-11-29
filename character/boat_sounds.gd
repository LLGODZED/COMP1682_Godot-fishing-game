extends Node

## The sound effects of the player's boat (since 2026-11-24, the owner's sounds, cut and edited by
## res://tools/make_sfx.gd into res://Sounds/SFX/):
## - rowing (row_left / row_right, A / D): a water splash each time the oar goes into the water
##   (frame STROKE_FRAME of the Row animation: every 0.8 s), one of 4 splashes (never the same
##   twice in a row), a little higher or lower each time; none while the boat only glides,
## - moving the line (line_up / line_down, W / S): the spinning reel, looping while the line
##   really moves (not at the top or the bottom, not while it drops in by itself),
## - dropping the line (fish, F / Space: PlayerRow.fishing_started): the rod whoosh,
## - a fish bites (it takes the bait and he is yanked, just before the Fishing action opens): the
##   catch sound,
## - the Fishing action: the fishing reel, looping only while you pull (hold the pull keys, Space /
##   Up, or the left mouse button) and the game is not over yet,
## - a caught fish comes out of the water: when the notice "You caught a ...!" closes, he pulls the
##   line out (PlayerHook.finish(): the line and the fish leave the water) and the fish splash
##   plays (the owner's choice, 2026-11-24; first it played when the Fishing action was won). Not
##   when the fish got away, nor when the hook was stuck on an obstacle.
## The loops fade in and out quickly (no click). Everything plays on the "SFX" audio bus, whose
## volume is Settings > Audio > Sound effects (SFX) (res://scripts/audio_settings.gd; also in the
## Paused menu, heard at once). The sounds pause with the game (Paused, the Collection screen).
## With no sound device (Godot's "Dummy" audio driver: the tests) nothing is started, but
## `played` and is_on() act the same.
## res://character/PlayerRow.gd adds it as its child "Sounds" (so it is in every map).

const AudioSettings = preload("res://scripts/audio_settings.gd")
const MusicPlayer = preload("res://scripts/music_player.gd")

const SPLASHES: Array[AudioStream] = [preload("res://Sounds/SFX/row_1.wav"), preload("res://Sounds/SFX/row_2.wav"),
	preload("res://Sounds/SFX/row_3.wav"), preload("res://Sounds/SFX/row_4.wav")]
const STREAMS := {
	"line": preload("res://Sounds/SFX/line_loop.wav"),
	"cast": preload("res://Sounds/SFX/cast.wav"),
	"bite": preload("res://Sounds/SFX/bite.wav"),
	"reel": preload("res://Sounds/SFX/reel_loop.wav"),
	"fish_out": preload("res://Sounds/SFX/fish_out.wav"),
}
## How loud each sound plays, in dB (0 = as loud as its file). Change these to balance them.
const VOLUME_DB := {"row": -3.0, "line": -8.0, "cast": 0.0, "bite": 0.0, "reel": -6.0, "fish_out": 0.0}
## The loops (they play while something goes on); the others play once.
const LOOPS := ["line", "reel"]
## Frame of the Row animation where the oar blade goes into the water (frames 0 and 1 have the
## blade lowest, 2 and 3 lift it).
const STROKE_FRAME := 0
## A splash is never played twice within this many seconds.
const SPLASH_GAP := 0.3
## Each splash is played this much higher or lower (pitch, 1 = as it is), at random.
const SPLASH_PITCH := 0.06
## Seconds a loop takes to fade in when it starts, and to fade out when it stops.
const FADE_IN := 0.04
const FADE_OUT := 0.12
## The line must move at least this much (boat pixels) in one physics frame to count as moving
## (line_speed 40 px/s = 0.67 px a frame).
const LINE_MOVE := 0.25
## ...and still have this much room (boat pixels) before the top / bottom it moves to. When the
## bait rests on the sea floor, the boat's 1-pixel bob moves the bottom 1 px and the held line
## follows it (0.67 + 0.33 px): that is not the player moving the line, so it makes no sound.
const LIMIT_ROOM := 1.5

## How many times each sound has started: {"row": n, "line": n, "cast": n, "bite": n, "reel": n,
## "fish_out": n} (also with no sound device; the tests read it).
var played := {"row": 0, "line": 0, "cast": 0, "bite": 0, "reel": 0, "fish_out": 0}

var _boat: CharacterBody2D       # PlayerRow.gd
var _players := {}               # "row", "line", ... -> AudioStreamPlayer
var _on := {"line": false, "reel": false}
var _gain := {"line": 0.0, "reel": 0.0}
var _last_splash := -1
var _splash_wait := 0.0
var _was_rowing := false
var _stroke_done := false        # this oar stroke has splashed (the oar is still in the water)
var _last_depth := 0.0
var _was_biting := false
var _popup: Node                 # the Fishing action pop-up we listen to (its "closed")
var _stopped := false


func _enter_tree() -> void:
	add_to_group("sfx_players")   # MusicPlayer.quit_game() calls stop() before the game quits


func _ready() -> void:
	_boat = get_parent() as CharacterBody2D
	AudioSettings.ensure()
	AudioSettings.sfx_bus_index()
	for id in VOLUME_DB:
		var p := AudioStreamPlayer.new()
		p.name = String(id).to_pascal_case()   # Row, Line, Cast, Bite, Reel, FishOut
		p.bus = AudioSettings.SFX_BUS
		p.volume_db = VOLUME_DB[id]
		p.stream = STREAMS.get(id, SPLASHES[0])
		add_child(p)
		_players[id] = p
	_boat.rower.frame_changed.connect(_on_rower_frame)
	_boat.fishing_started.connect(_play.bind("cast"))
	_last_depth = _boat.player_hook.bait_depth()


## The AudioStreamPlayer of a sound ("row", "line", "cast", "bite", "reel").
func player(id: String) -> AudioStreamPlayer:
	return _players.get(id)


## True while a loop ("line", "reel") is on.
func is_on(id: String) -> bool:
	return _on.get(id, false)


## Stop every sound for good (the game is quitting).
func stop() -> void:
	_stopped = true
	for id in _players:
		(_players[id] as AudioStreamPlayer).stop()
	for id in _on:
		_on[id] = false
		_gain[id] = 0.0


func _notification(what: int) -> void:
	# The sounds wait while the game is paused, and go on where they were. (Godot does this too
	# for a player that stops with the game; stream_paused only works while a sound plays.)
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_UNPAUSED:
		for id in _players:
			(_players[id] as AudioStreamPlayer).stream_paused = what == NOTIFICATION_PAUSED


func _physics_process(delta: float) -> void:
	if _stopped:
		return
	_splash_wait = maxf(0.0, _splash_wait - delta)
	var hook: PlayerHook = _boat.player_hook
	var fishing: bool = _boat.is_fishing()

	# Rowing starts on the stroke frame: that first splash has no frame change. (Rowing again
	# while the boat still glides goes on from the frame it stopped at: no second splash if the
	# oar is still in the water from the last one.)
	if not _boat.is_rowing():
		_stroke_done = false
	var rowing: bool = _boat.is_rowing() and _boat.rower.is_playing() and _boat.rower.animation == &"Row"
	if rowing and not _was_rowing and _boat.rower.frame == STROKE_FRAME:
		_stroke_splash()
	_was_rowing = rowing

	# The line moves when the player moves it (the drop after casting is not counted, nor the bait
	# following the top / bottom when the boat bobs).
	var depth := hook.bait_depth()
	var axis := Input.get_axis(&"line_up", &"line_down")
	var moved := (depth - _last_depth) * signf(axis)
	_last_depth = depth
	var line_on := fishing and hook.phase == PlayerHook.Phase.WAITING and axis != 0.0 and moved >= LINE_MOVE
	if line_on:
		var room: float = hook.max_bait_depth() - depth if axis > 0.0 else depth - hook.min_bait_depth()
		line_on = room >= LIMIT_ROOM
	_set_loop("line", line_on, delta)

	# A fish bites: the moment it takes the bait.
	var biting := fishing and hook.phase == PlayerHook.Phase.BITE
	if biting and not _was_biting:
		_play("bite")
	_was_biting = biting

	# The Fishing action: the reel while pulling; when its notice closes, a caught fish comes out.
	var popup := get_tree().get_first_node_in_group("fishing_popup")
	if popup and popup != _popup and popup.has_signal("closed"):
		_popup = popup
		popup.closed.connect(_on_popup_closed)
	var pulling := false
	if popup and popup.is_inside_tree() and popup.get("minigame") and popup.game.visible and not popup.minigame.is_finished:
		pulling = Input.is_action_pressed(&"pull") or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	_set_loop("reel", pulling, delta)


# The "You caught a ...!" / "The fish got away..." notice has closed (FishingPopup.closed): now
# PlayerRow lets PlayerHook pull the line out of the water (finish()); a caught fish comes with it.
func _on_popup_closed(caught: bool) -> void:
	if caught:
		_play("fish_out")


func _on_rower_frame() -> void:
	if _boat.rower.frame != STROKE_FRAME:
		_stroke_done = false   # the oar is out of the water: the next stroke may splash
	elif _boat.rower.animation == &"Row" and _boat.rower.is_playing():
		_stroke_splash()


# One splash per stroke: the oar goes into the water.
func _stroke_splash() -> void:
	if _stroke_done:
		return
	_stroke_done = true
	_splash()


func _splash() -> void:
	if _stopped or _splash_wait > 0.0:
		return
	_splash_wait = SPLASH_GAP
	var i := randi() % SPLASHES.size()
	if i == _last_splash:
		i = (i + 1) % SPLASHES.size()
	_last_splash = i
	var p: AudioStreamPlayer = _players["row"]
	p.stream = SPLASHES[i]
	p.pitch_scale = 1.0 + randf_range(-SPLASH_PITCH, SPLASH_PITCH)
	_play("row")


func _play(id: String) -> void:
	if _stopped:
		return
	played[id] += 1
	if MusicPlayer.has_sound_device():
		(_players[id] as AudioStreamPlayer).play()


# Turn a loop on or off; its volume follows quickly (FADE_IN / FADE_OUT), then it stops.
func _set_loop(id: String, on: bool, delta: float) -> void:
	var p: AudioStreamPlayer = _players[id]
	if on and not _on[id]:
		played[id] += 1
		if MusicPlayer.has_sound_device() and not p.playing:
			_gain[id] = 0.0
			p.play()
	_on[id] = on
	if on:
		_gain[id] = minf(1.0, _gain[id] + delta / FADE_IN)
	else:
		_gain[id] = maxf(0.0, _gain[id] - delta / FADE_OUT)
		if _gain[id] <= 0.0 and p.playing:
			p.stop()
	p.volume_db = VOLUME_DB[id] + linear_to_db(maxf(_gain[id], 0.0001))
