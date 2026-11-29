extends CharacterBody2D

## Player in a boat. The keys are the game's actions (res://scripts/keys.gd, changed in the
## main menu's Settings; the defaults are in brackets).
## - Hold "row_left" / "row_right" (A / D, Left / Right) to row: he sits and rows (Row
##   animation). The boat can go across the whole level; the towers at the two edges
##   (TowerWalls) stop it.
## - Let go and the boat glides to a stop. Once it has stopped he stands up with his
##   fishing line in the water (PlayerIdle scene, "Idle" animation).
## - While stopped, press "fish" (F, Space) to fish (PlayerHook scene, "Hook" animation):
##   the line drops into the water. "line_down" (S, Down) lowers it (down to the sea floor),
##   "line_up" (W, Up) raises it, "fish" again reels it back in. A fish that touches the bait
##   bites.
## - When a fish bites, the Fishing action pop-up opens (FishingPopup.tscn). When it is
##   done, a notice says whether the fish was caught, then he pulls the line out of the
##   water (end of the Hook animation) and goes back to Idle.
## - Rowing before a fish bites cancels fishing. From the bite until the line is out of
##   the water the boat cannot move.
## - If the bait touches an obstacle under water (an old boot, shoe or tire), the hook gets
##   stuck: the notice "Your hook got stuck on an old tire!" (FishHUD), 2 s in which nothing can
##   be done, then he pulls the line out and stands (Idle): press "fish" to cast again.
## - Sound effects (rowing, moving the line, casting, the bite, the reel in the Fishing action):
##   its child "Sounds", res://character/boat_sounds.gd, added in _ready().

## Emitted when he starts fishing (Hook animation starts).
signal fishing_started
## Emitted when fishing is over and he is back to Idle. `caught` is false if the fish got away
## (or the hook got stuck on an obstacle).
signal fishing_finished(caught: bool)
## Emitted when the hook gets stuck on an obstacle under water.
signal fishing_snagged(obstacle: Node2D)

const FISHING_POPUP := preload("res://Fishing action/FishingPopup.tscn")
const Keys = preload("res://scripts/keys.gd")
const BoatSounds = preload("res://character/boat_sounds.gd")

enum State { ROW, IDLE, HOOK }

@export var max_speed := 80.0
@export var acceleration := 120.0   # how fast the boat picks up speed while rowing
@export var water_drag := 60.0      # how fast it slows down when not rowing
@export var bob_height := 1.0       # gentle up/down bob on the water
@export var bob_speed := 2.0
## Horizontal limits (global X) the boat can row between. Leave at ±INF for no limit.
@export var min_x := -INF
@export var max_x := INF

@onready var visual: Node2D = $Visual
# Rowing: the seated man (behind the boat) and the lower oar + hand (in front of it).
@onready var rower_clip: Control = $Visual/RowerClip
@onready var rower: AnimatedSprite2D = $Visual/RowerClip/AnimatedSprite2D
## Everything below the boat's rim that should be seen outside the boat while rowing:
## the lower oar and the hand gripping it (SteamMan_row_oar.png, cut from the Row sheet).
## Drawn in front of the boat; its frames match the Row animation frame for frame.
@onready var oar_clip: Control = $Visual/OarFront
@onready var oar_front: Sprite2D = $Visual/OarFront/Oar
# Standing and fishing: separate scenes, see PlayerIdle.gd and PlayerHook.gd.
@onready var player_idle: PlayerIdle = $Visual/PlayerIdle
@onready var player_hook: PlayerHook = $Visual/PlayerHook

var state := State.IDLE
var bob_time := 0.0
var _caught := false
var _popup: FishingPopup
var _fish_on_line: ItemData
var _hint_shown := false


## The help line shown while the line is in the water, with the keys of the Settings screen:
## "Move the line: S / Down (down), W / Up (up)        Reel in: F / Space".
static func fishing_hint() -> String:
	return "Move the line: %s (down), %s (up)        Reel in: %s" % [Keys.keys_text(&"line_down"),
		Keys.keys_text(&"line_up"), Keys.keys_text(&"fish")]


## The keys were changed (Settings in the Paused menu): show the fishing help with the new keys.
func refresh_keys() -> void:
	if _hint_shown:
		var hud := get_tree().get_first_node_in_group("fish_hud")
		if hud:
			hud.set_hint(fishing_hint())


func _ready() -> void:
	Keys.ensure()
	add_to_group("key_hints")   # refresh_keys() after the keys are changed in Settings
	rower.frame_changed.connect(_sync_oar)
	rower.animation_changed.connect(_sync_oar)
	player_hook.fish_bit.connect(_on_fish_bit)
	player_hook.finished.connect(_on_hook_finished)
	player_hook.snagged.connect(_on_snagged)
	var sounds := BoatSounds.new()
	sounds.name = "Sounds"
	add_child(sounds)
	_enter_state(State.IDLE)


## True while he sits with the oars (rowing, or the boat still gliding).
func is_rowing() -> bool:
	return state == State.ROW


## True while he is fishing (from casting the line until he is back to Idle).
func is_fishing() -> bool:
	return state == State.HOOK


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"fish"):
		if state == State.IDLE:
			start_fishing()
		elif state == State.HOOK:
			reel_in()


## Reel the line back in (stop fishing) - only before a fish has bitten.
func reel_in() -> void:
	if state == State.HOOK and not player_hook.is_busy():
		_enter_state(State.IDLE)


## Start fishing (Hook animation). Only works while the boat is stopped (Idle).
func start_fishing() -> void:
	if state == State.IDLE:
		_caught = false
		_enter_state(State.HOOK)
		fishing_started.emit()


# A fish took the bait: open the Fishing action pop-up.
func _on_fish_bit(fish: ItemData) -> void:
	if state != State.HOOK or _popup != null:
		return
	_fish_on_line = fish
	_popup = FISHING_POPUP.instantiate()
	# Pass the boat's screen X so the minigame opens on the other side of the screen.
	_popup.setup(fish, get_global_transform_with_canvas().origin.x)
	_popup.result.connect(player_hook.release)
	_popup.result.connect(_on_fish_result)
	_popup.closed.connect(_on_popup_closed)
	add_child(_popup)


# The minigame just ended: a caught fish goes into the collection (FishCollection node in
# the level), before the notice is shown so it can say how many you have.
func _on_fish_result(caught: bool) -> void:
	if not caught or _fish_on_line == null:
		return
	var collection := get_tree().get_first_node_in_group("fish_collection")
	if collection:
		collection.add_fish(_fish_on_line)


# The minigame is over and its notice has been shown: pull the line out of the water.
func _on_popup_closed(caught: bool) -> void:
	_popup = null
	_caught = caught
	player_hook.finish()


# The hook is stuck on an obstacle: tell the player. PlayerHook pulls the line out after its
# snag_time, then he is back to Idle (_on_hook_finished).
func _on_snagged(obstacle: Node2D) -> void:
	var hud := get_tree().get_first_node_in_group("fish_hud")
	if hud and hud.has_method("show_snag"):
		hud.show_snag(obstacle, player_hook.snag_time)
	fishing_snagged.emit(obstacle)


func _on_hook_finished() -> void:
	if state == State.HOOK:
		_enter_state(State.IDLE)
		fishing_finished.emit(_caught)


func _enter_state(new_state: State) -> void:
	state = new_state
	var rowing := state == State.ROW
	rower_clip.visible = rowing
	oar_clip.visible = rowing
	if rowing:
		rower.play(&"Row")
	else:
		rower.stop()
	if state == State.IDLE:
		player_idle.start()
	else:
		player_idle.stop()
	if state == State.HOOK:
		player_hook.start()
	else:
		player_hook.stop()


# Show the fishing controls at the bottom of the screen while the line is in the water.
func _update_hint() -> void:
	var want := state == State.HOOK and not player_hook.is_busy()
	if want == _hint_shown:
		return
	_hint_shown = want
	var hud := get_tree().get_first_node_in_group("fish_hud")
	if hud:
		hud.set_hint(fishing_hint() if want else "")


func _sync_oar() -> void:
	# Clamped because animation_changed fires before the frame resets to 0.
	oar_front.frame = clampi(rower.frame, 0, oar_front.hframes - 1)


func _physics_process(delta: float) -> void:
	var dir := Input.get_axis(&"row_left", &"row_right")
	# A fish is on the line (pop-up open or line coming out): stay put.
	if state == State.HOOK and player_hook.is_busy():
		dir = 0.0
	# While fishing (before a bite): "line_down" lowers the line, "line_up" raises it.
	if state == State.HOOK and not player_hook.is_busy():
		player_hook.move_line(Input.get_axis(&"line_up", &"line_down"), delta)
	_update_hint()

	if dir != 0.0:
		if state != State.ROW:
			_enter_state(State.ROW)   # sit down (and stop fishing) to row
		velocity.x = move_toward(velocity.x, dir * max_speed, acceleration * delta)
		# Face the direction we row in (flips man and boat together).
		visual.scale.x = sign(dir)
		if not rower.is_playing():
			rower.play(&"Row")
	else:
		velocity.x = move_toward(velocity.x, 0.0, water_drag * delta)
		if state == State.ROW:
			if velocity.x == 0.0:
				_enter_state(State.IDLE)   # boat has stopped: stand up
			elif rower.is_playing():
				rower.pause()              # still gliding: hold the oar still
	velocity.y = 0.0
	move_and_slide()
	if is_on_wall():
		velocity.x = 0.0   # stopped by a tower: don't keep pushing into it
	if global_position.x < min_x or global_position.x > max_x:
		global_position.x = clamp(global_position.x, min_x, max_x)
		velocity.x = 0.0

	bob_time += delta * bob_speed
	# Whole pixels only, so the man and boat always stay lined up.
	visual.position.y = round(sin(bob_time) * bob_height)
