class_name PlayerHook
extends Node2D

## The man standing in the boat, fishing ("Hook" animation, SteamMan_hook.png).
##
## How it plays (PlayerRow.gd drives it):
##  1. start(): he holds the rod out (Hook frame 0) and the line drops into the water.
##     The player moves it down/up with move_line() - all the way to the sea floor, but never
##     through the sand, the domes, the towers or the rocks (the level's Water node).
##  2. When a swimming fish touches the bait it bites: its mouth goes onto the bait, he is
##     yanked (Hook frame 1) and `fish_bit` is emitted -> PlayerRow opens the Fishing action.
##     (If the level has no swimming fish at all, a random fish fades in after a short wait.)
##  3. While the pop-up is open the fish struggles on the hook and he pulls back.
##  4. release(caught): the minigame is over. A caught fish stays on the hook; a fish that
##     got away swims off and carries on as normal for its kind.
##  5. finish(): he pulls the line out of the water (Hook frames 2, 3, 5), holds it up,
##     casts it back in (frames 3, 2), then `finished` is emitted and Idle takes over.
##     Frame 4 of SteamMan_hook.png is skipped: it has no rod or arm, so the rod would blink.
##  An obstacle (old boot, shoe or tire, res://Obstacles/obstacle.gd) touching the bait while it
##  waits for a bite (also while it drops in or is moved): the hook gets stuck (SNAGGED,
##  `snagged` is emitted -> PlayerRow shows the notice). The line tugs for `snag_time` (2 s), no
##  fish can bite and the boat cannot move, then finish() pulls the line out and he goes back to
##  Idle: the player has to cast again. The obstacle stays where it is.
##
## Drawing order: this scene must be ABOVE the Boat node in the scene tree, so Body and
## the underwater line/fish are drawn behind the boat. Front has z_index 1 so it is drawn
## after the boat: it holds the part of the line and hook that hangs over the side of the
## boat (SteamMan_hook_front.png), so they go over the hull instead of behind it.

## A fish has bitten (a fish type from res://Fish/types/). PlayerRow opens the pop-up.
signal fish_bit(fish: ItemData)
## The end of the Hook animation has played (line out of the water and cast back).
signal finished
## The hook got stuck on an obstacle under water (an old boot, shoe or tire).
signal snagged(obstacle: Node2D)

const Maps = preload("res://Maps/maps.gd")

## Boat-local X of the fishing line: column 43 of the 48 px Hook/Idle frames, with Body at (5, -16).
const LINE_X := 24.5
## Boat-local Y just below the last line pixel of the sprite (frame row 47). The water line is at about +2.
const LINE_TOP := 8.0
## Shallowest the bait can be (boat-local Y): just under the water.
const MIN_DEPTH := 14.0
## Over a rock shelf just under the surface (Map 2's edges) the bait may hang shallower than
## MIN_DEPTH (but never shallower than this), so it rests above the rock instead of inside it.
const SHALLOW_LIMIT := 10.0
## Deepest the bait can be when the level has no Water node (boat-local Y).
const FALLBACK_MAX_DEPTH := 110.0
## The red bait hangs this far below the end of the line (boat-local pixels).
const BAIT_HEIGHT := 8.0
## Where the fade-in fish starts (relative to the bait), mirrored for the side it comes from.
const FISH_START := Vector2(46.0, 30.0)
## Fish mouth position on the bait.
const FISH_ON_BAIT := Vector2(1.0, 3.0)
## End of the Hook animation: pull out (2, 3, 5), then cast back in (3, 2). Frame 4 is skipped.
const PULL_OUT_FRAMES := [2, 3, 5]
const CAST_BACK_FRAMES := [3, 2]

## Depth the line drops to when fishing starts (boat-local Y; the player is shown at 2x).
@export var start_depth := 46.0
## Seconds the line takes to drop to start_depth.
@export var drop_time := 0.8
## How fast the player moves the line up and down (boat-local pixels per second).
@export var line_speed := 40.0
## A fish bites when the bait is this close to the middle of its body (world pixels, x and y).
@export var bite_reach := Vector2(16.0, 10.0)
## Seconds the fish takes to grab the bait once it touches it.
@export var grab_time := 0.25
## No swimming fish in the level: seconds (random between these) before a fade-in fish bites.
@export var min_wait := 2.0
@export var max_wait := 5.0
## Seconds the fade-in fish takes to swim up to the bait.
@export var swim_time := 1.6
## Seconds per frame when pulling the line out (same as the 5 fps animation).
@export var pull_frame_time := 0.2
## Seconds he holds the line up before casting it back in.
@export var hold_time := 0.4
## Seconds per frame when casting back in.
@export var cast_frame_time := 0.12
## Seconds the hook stays stuck on an obstacle before he pulls the line out.
@export var snag_time := 2.0

enum Phase { NONE, WAITING, APPROACH, BITE, REELING, RESULT, FINISHING, SNAGGED }
var phase := Phase.NONE
## The fish on the line (fish type), set when one bites.
var fish_data: ItemData
## The obstacle the hook is stuck on (null when it is not stuck).
var snag: Node2D

@onready var body: AnimatedSprite2D = $Body
@onready var front: Sprite2D = $Front
@onready var underwater: Node2D = $Underwater
@onready var line: Line2D = $Underwater/Line
@onready var hook_end: Node2D = $Underwater/HookEnd
@onready var fish_pivot: Node2D = $Underwater/HookEnd/FishPivot
@onready var fish: Sprite2D = $Underwater/HookEnd/FishPivot/Fish
@onready var wait_timer: Timer = $WaitTimer

var _tween: Tween
var _drop_tween: Tween
var _fish_side := 1.0
## The swimming fish that took the bait (null when the fade-in fish is used).
var _real_fish: Node2D
var _real_facing := 1.0
var _landed := false


func _enter_tree() -> void:
	add_to_group("fishing_hook")   # FishSpawner keeps new fish away from the line


func _ready() -> void:
	body.frame_changed.connect(_sync_front)
	wait_timer.timeout.connect(_on_wait_timeout)
	underwater.hide()
	_sync_front()


## Start fishing: rod out, and the line drops into the water.
func start() -> void:
	_reset()
	show()
	phase = Phase.WAITING
	hook_end.position = Vector2(floorf(LINE_X), MIN_DEPTH)
	hook_end.position.y = min_bait_depth()
	underwater.show()
	_update_line()
	_drop_tween = create_tween()
	_drop_tween.tween_property(hook_end, "position:y", clampf(start_depth, min_bait_depth(), max_bait_depth()), drop_time) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# Only a scene with no fish at all (e.g. PlayerRow.tscn run on its own) gets the fade-in
	# fish. In a level with a FishSpawner only a real fish touching the bait can bite.
	if get_tree().get_first_node_in_group("fish_spawner") == null \
			and get_tree().get_nodes_in_group("swimming_fish").is_empty():
		wait_timer.start(randf_range(min_wait, max_wait))


## Move the line: `direction` 1 = deeper, -1 = up. Only while waiting for a bite.
func move_line(direction: float, delta: float) -> void:
	if phase != Phase.WAITING or direction == 0.0:
		return
	if _drop_tween:
		_drop_tween.kill()   # the player takes over from the drop
		_drop_tween = null
	hook_end.position.y = clampf(hook_end.position.y + direction * line_speed * delta, min_bait_depth(), max_bait_depth())


## Deepest the end of the line can go here (boat-local Y): the bait rests just above the
## sand, a dome, a tower or a rock, whatever is under it.
func max_bait_depth() -> float:
	var water := get_tree().get_first_node_in_group("water")
	if water == null or not is_inside_tree():
		return FALLBACK_MAX_DEPTH
	# Highest ground under the bait's own width (the red bait is 5 boat px wide, drawn from
	# x-1 to x+4), so its edge never sinks into a rock or dome next to it.
	var ground_local := _ground_local_under(hook_end.position.x - 1.0, hook_end.position.x + 4.0, water)
	return maxf(SHALLOW_LIMIT, ground_local - BAIT_HEIGHT - 1.0)


## Shallowest the end of the line can be here: MIN_DEPTH, or less over a shallow rock shelf.
func min_bait_depth() -> float:
	return minf(MIN_DEPTH, max_bait_depth())


# Highest ground (as a boat-local Y) under boat-local X from_x..to_x.
func _ground_local_under(from_x: float, to_x: float, water: Node) -> float:
	var a := underwater.to_global(Vector2(from_x, 0.0))
	var b := underwater.to_global(Vector2(to_x, 0.0))
	var ground: float = water.floor_y_between(a.x, b.x)
	return underwater.to_local(Vector2(a.x, ground)).y


# Deepest the end of the line can be with a fish hanging on it: the fish's body reaches
# 16 boat px below the line end and about 12 px to either side, and must not be in the ground.
func _deepest_with_fish() -> float:
	var water := get_tree().get_first_node_in_group("water")
	if water == null:
		return INF
	return _ground_local_under(hook_end.position.x - 13.0, hook_end.position.x + 13.0, water) - 17.0


## How deep the bait is now (boat-local Y).
func bait_depth() -> float:
	return hook_end.position.y


## The minigame is over (called as soon as its notice appears).
## Caught: the fish stays on the hook. Not caught: it swims away as normal.
func release(caught: bool) -> void:
	if phase != Phase.BITE and phase != Phase.REELING:
		return
	_kill_tween()
	phase = Phase.RESULT
	hook_end.position.x = floorf(LINE_X)
	_landed = caught
	if caught:
		body.frame = 1   # line tight, fish on the hook
		return
	body.frame = 0       # line slack
	if is_instance_valid(_real_fish):
		# The swimming fish takes over again and swims on, as normal for its kind.
		fish.hide()
		_real_fish.global_position = fish_pivot.global_position
		_real_fish.escape(_real_facing)
		_real_fish = null
		return
	fish_pivot.scale.x = _fish_side   # turn around and swim back the way it came
	_tween = create_tween().set_parallel()
	_tween.tween_property(fish_pivot, "position", Vector2(_fish_side * FISH_START.x, FISH_START.y), swim_time * 0.6) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tween.tween_property(fish, "modulate:a", 0.0, swim_time * 0.6)
	_tween.chain().tween_callback(fish.hide)


## Pull the line out of the water and cast it back in (end of the Hook animation).
## Emits `finished` at the end.
func finish() -> void:
	if phase == Phase.NONE or phase == Phase.FINISHING:
		return
	_kill_tween()
	wait_timer.stop()
	phase = Phase.FINISHING
	underwater.hide()
	if is_instance_valid(_real_fish):
		if _landed:
			_real_fish.caught()       # it is out of the water now
		else:
			_real_fish.release()
	_real_fish = null
	_tween = create_tween()
	for f in PULL_OUT_FRAMES:
		_tween.tween_callback(func(): body.frame = f)
		_tween.tween_interval(pull_frame_time)
	_tween.tween_interval(hold_time)
	for f in CAST_BACK_FRAMES:
		_tween.tween_callback(func(): body.frame = f)
		_tween.tween_interval(cast_frame_time)
	_tween.tween_callback(_on_finish_done)


## Cancel fishing at once (reel in, or the player rows away before a fish bites) and hide.
func stop() -> void:
	_reset()
	hide()


## True from the bite (or the hook getting stuck) until the line is back: the boat must not
## move then, and the line cannot be reeled in.
func is_busy() -> bool:
	return phase == Phase.APPROACH or phase == Phase.BITE or phase == Phase.REELING \
		or phase == Phase.RESULT or phase == Phase.FINISHING or phase == Phase.SNAGGED


## True while the hook is stuck on an obstacle.
func is_snagged() -> bool:
	return phase == Phase.SNAGGED


## The red bait under the end of the line, on the screen (world pixels): boat-local x-1..x+4,
## y..y+BAIT_HEIGHT from the end of the line.
func bait_rect() -> Rect2:
	var a := underwater.to_global(hook_end.position + Vector2(-1.0, 0.0))
	var b := underwater.to_global(hook_end.position + Vector2(4.0, BAIT_HEIGHT))
	return Rect2(Vector2(minf(a.x, b.x), minf(a.y, b.y)), (b - a).abs())


func _process(_delta: float) -> void:
	if not underwater.visible:
		return
	if phase == Phase.WAITING:
		# The boat bobs: never let the bait sink into the ground.
		var deepest := max_bait_depth()
		if hook_end.position.y > deepest:
			hook_end.position.y = deepest
		_check_for_obstacles()
		if phase == Phase.WAITING:
			_check_for_fish()
	elif fish.visible and (phase == Phase.BITE or phase == Phase.REELING or phase == Phase.RESULT):
		# A fish is hanging on the line: keep its whole body out of the ground as the boat bobs.
		var deepest_fish := _deepest_with_fish()
		if hook_end.position.y > deepest_fish:
			hook_end.position.y = deepest_fish
	_update_line()


func _reset() -> void:
	_kill_tween()
	if _drop_tween:
		_drop_tween.kill()
		_drop_tween = null
	wait_timer.stop()
	phase = Phase.NONE
	if is_instance_valid(_real_fish):
		_real_fish.release()   # a fish grabbing the bait goes back to swimming
	_real_fish = null
	_landed = false
	snag = null
	underwater.hide()
	hook_end.position = Vector2(floorf(LINE_X), MIN_DEPTH)
	fish.hide()
	fish.material = null
	fish.modulate.a = 1.0
	body.stop()
	body.animation = &"Hook"
	body.frame = 0
	_sync_front()


func _update_line() -> void:
	line.set_point_position(0, Vector2(LINE_X, LINE_TOP))
	line.set_point_position(1, hook_end.position + Vector2(0.5, 0.0))


# The bait touches an obstacle (old boot, shoe or tire): the hook gets stuck.
func _check_for_obstacles() -> void:
	var bait := bait_rect()
	for o in get_tree().get_nodes_in_group("obstacles"):
		if o.is_queued_for_deletion() or not o.is_visible_in_tree():
			continue
		if o.touches(bait):
			_snag(o)
			return


# Stuck: the line tugs (he pulls, it does not come) for snag_time, then he pulls it out.
func _snag(obstacle: Node2D) -> void:
	if _drop_tween:
		_drop_tween.kill()
		_drop_tween = null
	wait_timer.stop()
	phase = Phase.SNAGGED
	snag = obstacle
	_kill_tween()
	var x := hook_end.position.x
	var tugs := maxi(1, roundi(snag_time / 0.5))
	_tween = create_tween()
	for i in tugs:
		_tween.tween_callback(func(): body.frame = 1)
		_tween.tween_property(hook_end, "position:x", x + 1.0, 0.1)
		_tween.tween_property(hook_end, "position:x", x - 1.0, 0.2)
		_tween.tween_property(hook_end, "position:x", x, 0.1)
		_tween.tween_callback(func(): body.frame = 0)
		_tween.tween_interval(maxf(snag_time / tugs - 0.4, 0.0))
	_tween.tween_callback(_end_snag)
	snagged.emit(obstacle)


# Stuck long enough: he pulls the line out (the end of the Hook animation) and goes back to
# Idle - the player casts again. (Deferred: finish() replaces the tween that calls this.)
func _end_snag() -> void:
	if phase == Phase.SNAGGED:
		finish.call_deferred()


# A swimming fish whose body touches the bait bites.
func _check_for_fish() -> void:
	var bait := hook_end.to_global(FISH_ON_BAIT)
	for f in get_tree().get_nodes_in_group("swimming_fish"):
		if f.hooked or f.leaving or f.is_queued_for_deletion() or not f.is_visible_in_tree() \
				or f.modulate.a < 0.85:
			continue   # on a hook, fading away, or still fading in
		var centre: Vector2 = f.body_centre_global()
		var mouth: Vector2 = f.global_position
		var touches_body := absf(centre.x - bait.x) < bite_reach.x and absf(centre.y - bait.y) < bite_reach.y
		var touches_mouth := mouth.distance_to(bait) < bite_reach.y
		if touches_body or touches_mouth:
			_swimming_fish_bites(f)
			return


# The fish grabs the bait: its mouth goes onto it, facing the way it was swimming.
func _swimming_fish_bites(swimmer: Node2D) -> void:
	if _drop_tween:
		_drop_tween.kill()
		_drop_tween = null
	wait_timer.stop()
	phase = Phase.APPROACH
	_real_fish = swimmer
	fish_data = swimmer.fish_data
	_real_facing = 1.0 if swimmer.scale.x > 0.0 else -1.0
	# Near the bottom, lift the line a little so the fish hangs clear of the ground.
	var line_end := minf(hook_end.position.y, _deepest_with_fish())
	if line_end < hook_end.position.y - 0.01:
		_drop_tween = create_tween()
		_drop_tween.tween_property(hook_end, "position:y", line_end, grab_time) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	var target := underwater.to_global(Vector2(hook_end.position.x, line_end) + FISH_ON_BAIT)
	swimmer.go_to(target, _real_facing, grab_time).finished.connect(_on_swimming_fish_arrived)


# It has the bait: swap it for the fish drawn on the hook (same place, same look),
# so it moves with the line from now on.
func _on_swimming_fish_arrived() -> void:
	if phase != Phase.APPROACH or not is_instance_valid(_real_fish):
		return
	var flipped := global_transform.x.x < 0.0   # Visual is mirrored when facing left
	fish.texture = fish_data.icon
	fish.material = _real_fish.get_node("Sprite2D").material   # a rare fish keeps its outline
	fish_pivot.scale.x = -_real_facing if flipped else _real_facing
	# Start exactly where the swimming fish is (the boat bobs, so the bait may have moved
	# a pixel); _bite() then eases it onto the bait.
	fish_pivot.global_position = _real_fish.global_position
	fish.modulate.a = 1.0
	fish.show()
	_real_fish.hide()
	_bite()


# No swimming fish in the level: a random fish fades in below the bait and swims up to it.
func _on_wait_timeout() -> void:
	if phase != Phase.WAITING:
		return
	phase = Phase.APPROACH
	fish_data = Maps.current(get_tree()).fish_types.pick_random()
	fish.texture = fish_data.icon
	fish.material = null
	_fish_side = -1.0 if randf() < 0.5 else 1.0
	fish_pivot.position = Vector2(_fish_side * FISH_START.x, FISH_START.y)
	fish_pivot.scale.x = -_fish_side   # the icons face up-right: mirror when swimming left
	fish.modulate.a = 0.0
	fish.show()
	_kill_tween()
	_tween = create_tween()
	_tween.tween_property(fish_pivot, "position", FISH_ON_BAIT, swim_time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_property(fish, "modulate:a", 1.0, swim_time * 0.3)
	_tween.tween_callback(_bite)


# The fish takes the bait: he is yanked twice, then the pop-up opens.
func _bite() -> void:
	phase = Phase.BITE
	_kill_tween()
	_tween = create_tween()
	_tween.tween_property(fish_pivot, "position", FISH_ON_BAIT, 0.1)
	for f in [1, 0, 1]:
		_tween.tween_callback(func(): body.frame = f)
		_tween.tween_interval(0.12)
	_tween.tween_callback(_start_reeling)


func _start_reeling() -> void:
	phase = Phase.REELING
	fish_bit.emit(fish_data)
	# The fish struggles on the hook and he pulls back, until release()/finish().
	_kill_tween()
	var x := hook_end.position.x
	_tween = create_tween().set_loops()
	_tween.tween_callback(func(): body.frame = 1)
	_tween.tween_property(hook_end, "position:x", x + 1.0, 0.1)
	_tween.tween_property(hook_end, "position:x", x - 1.0, 0.2)
	_tween.tween_property(hook_end, "position:x", x, 0.1)
	_tween.tween_callback(func(): body.frame = 0)
	_tween.tween_interval(0.15)


func _on_finish_done() -> void:
	_tween = null
	phase = Phase.NONE
	snag = null
	finished.emit()


func _kill_tween() -> void:
	if _tween:
		_tween.kill()
		_tween = null


# Keep the line/hook in front of the boat on the same frame as the body.
func _sync_front() -> void:
	front.frame = clampi(body.frame, 0, front.hframes - 1)
