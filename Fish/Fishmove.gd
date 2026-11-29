extends Node2D

## A fish swimming in the water, drawn with one of the fish icons
## ("1 Fisherman/fish icon/sprites", "4 Icons/..."). FishSpawner creates these.
##
## How it swims comes from its fish type (Fish/fish_data.gd): its move style (each kind of
## fish has its own, see the list in fish_data.gd), its speed and the depth it likes. It stays
## in open water: it turns away from the rocks, domes, towers and the sea floor (the Water
## node), and never goes above the surface or into the ground.
##
## Crossing (`travel`, set by FishSpawner): the fish swims across the map from one side to the
## other and leaves there (fades away at `exit_x`). It still swims in its own style, but it
## never swims the wrong way for long (BACK_LIMIT), rises over a rock or dome in its way
## instead of turning back, and a slow kind is carried along gently when it falls behind
## (MIN_CROSS_SPEED), so every fish gets across. A fish that cannot get past something leaves.
## Without `travel` (fish made by tests) it wanders and fades away after `lifetime` seconds.
## `rare`: the fish gets a gold outline (rare_outline.gdshader).
##
## PlayerHook takes a fish that touches the bait (go_to); it is then caught (caught()) or
## gets away and swims on as normal for its kind (escape()).
##
## The node's origin is the fish's mouth, so it can be put right on the bait. When it turns
## around, it turns about the middle of its body (it does not hop sideways).
##
## The first 10 styles (CRUISE .. FLUTTER) use the older code in _process(). The newer ones
## (VERTICAL .. DEEP) use _swim(): they rise and sink smoothly and tilt their nose up or down
## the way they are going.

## Emitted just before the fish is removed (caught, or faded away at the end of its life).
signal removed

const FishData = preload("res://Fish/fish_data.gd")
const Style = FishData.MoveStyle

## Which fish this is (a fish type from res://Fish/types/). Sets the icon and how it swims.
@export var fish_data: ItemData:
	set(value):
		fish_data = value
		if is_node_ready():
			_apply_data()
## Normal speed (world pixels per second). Taken from the fish type when it has one.
@export var speed: float = 24.0
## Kept for older scenes; the move style now decides when to turn.
@export var change_direction_time: float = 2.0
## Open water to stay in when the level has no Water node (parent's coordinates).
@export var swim_area := Rect2(16, 392, 1120, 210)
## How fast it moves to a new depth (pixels per second). Used by the first 10 styles.
@export var depth_speed := 12.0
## Seconds before it fades away (0 = never). FishSpawner sets it.
@export var lifetime := 0.0

## Crossing the map: 1 = from the left side to the right side, -1 = from the right to the left,
## 0 = no crossing (it wanders). Set before the fish is added (FishSpawner does it).
var travel := 0
## X (parent's coordinates) where a crossing fish leaves: once its mouth is past it, it fades.
var exit_x := 0.0
## A rare fish (`rare` on in its fish type): drawn with a gold outline. Set before the fish is added.
var rare := false

## Same pixel size as the boat and the fisherman (they are shown at 2x).
const PIXEL_SCALE := 2.0
## The icons are drawn head up-right; turned 45 degrees they swim sideways.
const SWIM_ANGLE := PI / 4.0
## Gentle up-and-down bob while swimming (pixels).
const BOB := 2.0
## Styles from this one on swim with _swim() (the fish added with the 3 maps).
const FIRST_NEW_STYLE: int = Style.VERTICAL
## Newer styles: the mouth stays this far under the surface (same as Water.depth_to_y)...
const SURFACE_GAP := 14.0
## ...and never closer than this to the surface or the ground, whatever the style asks for.
const SAFE_GAP := 5.0
## Most it is pushed up out of the ground's safety gap in one frame (pixels), so it never hops.
const CLAMP_STEP := 2.5
## FIGURE8: half the width of one figure-eight loop (pixels).
const LOOP_HALF_WIDTH := 44.0
## Crossing: on average at least this fast across the map (pixels per second). A fish that is
## behind is carried along gently (at most MAX_CARRY), never more than MAX_LAG behind.
const MIN_CROSS_SPEED := 14.0
const MAX_CARRY := 24.0
const MAX_LAG := 60.0
## Crossing: being ahead of the MIN_CROSS_SPEED pace counts only up to this (pixels), so a fast
## fish that gets stuck is noticed soon (STUCK_LIMIT), and a fish that sprints and then rests
## (STALK) can still rest without being carried.
const MAX_AHEAD := 120.0
## Crossing: most seconds it swims the wrong way before it turns back towards its side.
const BACK_LIMIT := 3.0
## Crossing: seconds it may be stuck (cannot get past rock even after rising) before it leaves.
const STUCK_LIMIT := 4.0
## Crossing: this close to its exit (pixels), something in its way means it has arrived: it
## leaves there (e.g. the rock shelf at the far wall).
const EXIT_ZONE := 80.0
## Crossing: after rising over something it does not dive back down for this long (seconds).
const CLIMB_TIME := 1.5
## Gold outline of the rare fish.
const RARE_MATERIAL := preload("res://Fish/rare_outline.tres")

var move_direction: Vector2 = Vector2.LEFT
var timer: float = 0.0
## True while the hook has this fish: it stops swimming on its own.
var hooked := false
## True once it has started to fade away.
var leaving := false

var _water: Node
var _style: int = Style.CRUISE
var _min_depth := 0.1
var _max_depth := 0.9
var _wave_height := 8.0
var _wave_speed := 3.0
var _depth := 0.0
var _target_depth := 0.0
var _bob_time := 0.0
var _wave_time := 0.0
var _speed_mul := 1.0
var _speed_target := 1.0
var _accel := 3.0
var _step := 0
var _step_left := 0.0
var _turn_block := 0.0
var _age := 0.0
var _tween: Tween

# Newer styles only (VERTICAL .. DEEP).
var _vy := 0.0                # how fast it rises (-) or sinks (+) now
var _rise_speed := 12.0       # fastest rise/sink in this step
var _rise_accel := 30.0
var _tilt := 0.0              # nose up (+) or down (-), radians
var _max_tilt := 0.0
var _tilt_rate := 1.5
var _bottom_margin := 14.0    # mouth stays this far above the ground
var _look := 4.0              # how far ahead it looks at the ground to rise in time
var _started := false         # the style's first step has been chosen
var _swimming := false        # _swim() has run since it was placed / let go
var _fleeing := false         # just got away: no random turn back towards the bait
var _last_path_y := 0.0
var _last_pos := Vector2.ZERO
var _run := 0.0               # distance swum in this step
var _run_goal := 0.0          # CHARGE: how far this charge goes
var _hold_y := 0.0            # LAPS: the one depth it keeps; CHARGE: depth before a turn
var _lap_len := 0.0           # LAPS: length of one lap
var _home := Vector2.INF      # HOME: its home spot (middle of the body)
var _loop_phase := 0.0        # FIGURE8: where it is in the loop
var _loop_dir := 1.0
var _loop_rate := 1.0
var _drift := 0.0             # FIGURE8: slow drift of the whole loop (pixels per second)
var _uturn := false           # MEANDER: turn at the start of the next step
var _frozen := false          # something in the way: no sideways move this frame
var _tilt_floor := 10.0       # sideways speed below this counts as this (less tilt when slow)

# Crossing only (travel != 0).
var _cross_from := 0.0        # X where it started crossing
var _cross_goal := 0.0        # how far across it should be by now (pixels)
var _back_time := 0.0         # seconds it has swum the wrong way
var _stuck_time := 0.0        # seconds it has not got on at all
var _climb_left := 0.0        # seconds left of "do not dive back down" after rising over rock
var _held := false            # rock just ahead: no sideways move this frame (while it rises)

@onready var sprite: Sprite2D = $Sprite2D


func _ready():
	add_to_group("swimming_fish")
	_water = get_tree().get_first_node_in_group("water")
	_apply_data()
	sprite.material = RARE_MATERIAL if rare else null
	move_direction = Vector2.LEFT if randf() > 0.5 else Vector2.RIGHT
	if travel != 0:
		move_direction = Vector2.RIGHT if travel > 0 else Vector2.LEFT
	_cross_from = position.x
	_bob_time = randf() * TAU
	_wave_time = randf() * TAU
	update_sprite_direction()
	_depth = position.y - _wave_offset()
	_target_depth = _depth
	_step = randi() % 2
	# The first step may turn the fish; it must still start exactly where it was placed.
	var start_position := position
	var start_direction := move_direction
	_next_step()
	position = start_position
	move_direction = start_direction
	update_sprite_direction()


func _process(delta: float):
	if hooked:
		return
	_age += delta
	if lifetime > 0.0 and _age > lifetime and not leaving:
		_fade_away()
	_turn_block = maxf(0.0, _turn_block - delta)
	_climb_left = maxf(0.0, _climb_left - delta)
	_step_left -= delta
	if _step_left <= 0.0 and not (leaving and travel != 0):   # leaving: no new turns
		_next_step()
	if _style >= FIRST_NEW_STYLE:
		_swim(delta)
	else:
		_speed_mul = move_toward(_speed_mul, _speed_target, _accel * delta)
		if _held:
			_speed_mul = 0.0   # crossing, rock just ahead: wait (rise) without creeping into it
		_held = false
		position.x += move_direction.x * speed * _speed_mul * delta
		_target_depth = clampf(_target_depth, _y_for(0.0), _y_for(1.0))
		if _climb_left > 0.0:
			_target_depth = minf(_target_depth, _depth)   # just rose over rock: no diving back
		_depth = move_toward(_depth, _target_depth, depth_speed * delta)
		_bob_time += delta * 1.5
		_wave_time += delta * _wave_speed
		position.y = _depth + _wave_offset()
		_keep_off_ground()
		_stay_in_water()
	if travel != 0:
		_cross(delta)


# Older styles: keep the mouth and the tail out of the ground under the body (rock steps, domes,
# the sea floor) and under the surface, like the newer styles do. A small push is spread over a
# few frames (CLAMP_STEP) so it does not hop; a fish deep in the ground is moved out at once.
func _keep_off_ground():
	var tail := _tail_point() - position
	var top := _surface_y() + SAFE_GAP + maxf(0.0, -tail.y)
	var bottom := maxf(top, _floor_under_body(0.0) - SAFE_GAP - maxf(0.0, tail.y))
	var y := position.y
	# A fish still fading in (it just came in at a side) eases into its safe band, like the newer
	# styles do: it is almost invisible meanwhile (fish.tscn's normal alpha is 0.9).
	var just_born := _age < 0.6 and modulate.a < 0.6
	if just_born and (y > bottom or y < top):
		y = move_toward(y, clampf(y, top, bottom), CLAMP_STEP)
	elif y > bottom:
		y = move_toward(y, bottom, CLAMP_STEP) if y - bottom <= SAFE_GAP - 1.0 + CLAMP_STEP else bottom
	elif y < top:
		y = top
	if y != position.y:
		var shift := y - position.y
		position.y = y
		_depth += shift
		_target_depth = clampf(_target_depth, top, bottom)


func turn_around():
	move_direction = -move_direction
	update_sprite_direction(true)
	_turn_block = 0.4


## Face `move_direction` (turned sideways). With keep_body_in_place the fish turns about the
## middle of its body instead of about its mouth, so it does not hop sideways.
func update_sprite_direction(keep_body_in_place := false):
	var before := _body_centre()
	var facing := 1.0 if move_direction.x > 0.0 else -1.0
	scale = Vector2(PIXEL_SCALE * facing, PIXEL_SCALE)
	rotation = (SWIM_ANGLE - _tilt) * facing
	if keep_body_in_place:
		position += before - _body_centre()


## Middle of the fish's body in world coordinates (used to see if it touches the bait).
func body_centre_global() -> Vector2:
	var parent := get_parent() as Node2D
	return parent.to_global(_body_centre()) if parent else _body_centre()


## The hook takes the fish: its mouth goes to `target` (world position of the bait) facing
## `facing` (1 = right, -1 = left), tilting up. Returns the tween; wait for its `finished`.
func go_to(target: Vector2, facing: float, time: float) -> Tween:
	hooked = true
	_kill_tween()
	move_direction = Vector2.RIGHT if facing > 0.0 else Vector2.LEFT
	update_sprite_direction(true)
	_tween = create_tween().set_parallel()
	_tween.tween_property(self, "global_position", target, time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "rotation", 0.0, time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return _tween


## The fish got away: it turns towards `away` (1 = right, -1 = left) and swims on as normal
## for its type, back to the depth it likes.
func escape(away: float):
	if travel != 0:
		away = travel   # crossing: on towards its side of the map
	_back_to_swimming(Vector2.RIGHT if away > 0.0 else Vector2.LEFT)
	if _style < FIRST_NEW_STYLE:
		_target_depth = _pick_depth()
	# Give it time to swim on before it may fade away.
	if lifetime > 0.0:
		lifetime = maxf(lifetime, _age + randf_range(10.0, 20.0))


## Fishing was stopped before the fish was caught: it goes back to swimming the way it faced.
func release():
	_back_to_swimming(Vector2.RIGHT if scale.x > 0.0 else Vector2.LEFT)


## The fish was caught: remove it.
func caught():
	_kill_tween()
	hooked = true
	removed.emit()
	queue_free()


func _apply_data():
	sprite.texture = fish_data.icon if fish_data else null
	_style = int(_data("move_style", Style.CRUISE))
	speed = float(_data("swim_speed", speed))
	_min_depth = float(_data("min_depth", 0.1))
	_max_depth = float(_data("max_depth", 0.9))
	_wave_height = float(_data("wave_height", 8.0))
	_wave_speed = float(_data("wave_speed", 3.0))
	_setup_style()


func _data(property: String, fallback: Variant) -> Variant:
	if fish_data == null:
		return fallback
	var value: Variant = fish_data.get(property)
	return fallback if value == null else value


# Pick what to do next, depending on how this kind of fish swims.
func _next_step():
	if _style >= FIRST_NEW_STYLE:
		_next_step_new()
		return
	_step = (_step + 1) % 2
	if _style == Style.CRUISE:        # long straight runs
		_set_speed(1.0, 2.0, randf_range(3.0, 6.0))
		if randf() < 0.2: turn_around()
		if randf() < 0.5: _target_depth = _pick_depth()
	elif _style == Style.DART:        # burst, then glide almost to a stop
		if _step == 0:
			_set_speed(2.6, 12.0, 0.35)
		else:
			_set_speed(0.12, 2.5, randf_range(0.8, 1.6))
			if randf() < 0.35: turn_around()
			if randf() < 0.4: _target_depth = _pick_depth()
	elif _style == Style.WAVE:        # steady, waving up and down (see _wave_offset)
		_set_speed(1.0, 2.0, randf_range(4.0, 7.0))
		if randf() < 0.25: turn_around()
		if randf() < 0.4: _target_depth = _pick_depth()
	elif _style == Style.AMBUSH:      # wait almost still, then dash
		if _step == 0:
			_set_speed(0.0, 4.0, randf_range(1.5, 4.0))
			if randf() < 0.4: turn_around()
		else:
			_set_speed(4.5, 20.0, 0.45)
			if randf() < 0.3: _target_depth = _pick_depth()
	elif _style == Style.BOTTOM:      # walk slowly along the floor, stop to feed
		if _step == 0:
			_set_speed(1.0, 1.5, randf_range(2.0, 4.0))
			_target_depth = _pick_depth()
		else:
			_set_speed(0.0, 3.0, randf_range(1.0, 2.0))
			_target_depth += 4.0   # dips down to feed
			if randf() < 0.3: turn_around()
	elif _style == Style.ZIGZAG:      # twitchy: turns and changes depth often
		_set_speed(1.0, 4.0, randf_range(0.5, 1.0))
		if randf() < 0.3: turn_around()
		var zig := 12.0 if _step == 0 else -12.0
		_target_depth = clampf(_depth + zig, _y_for(_min_depth), _y_for(_max_depth))
	elif _style == Style.PATROL:      # short swim, pause, turn back
		if _step == 0:
			_set_speed(1.0, 4.0, randf_range(1.0, 2.0))
		else:
			_set_speed(0.1, 6.0, randf_range(0.4, 0.8))
			if randf() < 0.5: turn_around()
	elif _style == Style.ROOT:        # hang nose-down over the floor, then shuffle on
		if _step == 0:
			_set_speed(0.0, 2.0, randf_range(2.0, 4.0))   # long still spell (bobs slowly, see _wave_offset)
			_target_depth = _pick_depth()
		else:
			_set_speed(0.7, 3.0, randf_range(0.5, 0.8))   # short shuffle
			if randf() < 0.25: turn_around()
	elif _style == Style.GLIDE:       # glide far one way, then far back
		_set_speed(1.0, 1.0, randf_range(220.0, 340.0) / maxf(speed, 1.0))
		if _step == 0: turn_around()
		_target_depth = _pick_depth()
	elif _style == Style.FLUTTER:     # quick hop, stop, often flick back
		if _step == 0:
			_set_speed(1.8, 14.0, 0.25)
		else:
			_set_speed(0.15, 10.0, randf_range(0.25, 0.45))
			if randf() < 0.4: turn_around()
			if randf() < 0.3: _target_depth = _pick_depth()
	else:
		_set_speed(1.0, 2.0, 3.0)

func _set_speed(target: float, accel: float, duration: float):
	_speed_target = target
	_accel = accel
	_step_left = duration


func _wave_offset() -> float:
	if _style >= FIRST_NEW_STYLE:
		return _new_wave_offset()
	if _style == Style.WAVE or _style == Style.GLIDE or _style == Style.FLUTTER or _style == Style.ROOT:
		return sin(_wave_time) * _wave_height
	return sin(_bob_time) * BOB


# World Y for a depth (0 = just under the surface, 1 = just above the floor) where it is now.
func _y_for(depth: float) -> float:
	var parent := get_parent() as Node2D
	var x := parent.to_global(position).x if parent else position.x
	if _water:
		var y_global: float = _water.depth_to_y(x, depth)
		return parent.to_local(Vector2(x, y_global)).y if parent else y_global
	return lerpf(swim_area.position.y, swim_area.end.y, depth)


func _pick_depth() -> float:
	return _y_for(randf_range(_min_depth, _max_depth))


func _is_water(p_local: Vector2) -> bool:
	var parent := get_parent() as Node2D
	if _water:
		return _water.is_water(parent.to_global(p_local) if parent else p_local)
	return swim_area.has_point(p_local)


# Turn away from rocks, domes, towers, the floor and the map edges before swimming into them.
func _stay_in_water():
	var ahead := position + Vector2(move_direction.x * 8.0, 0.0)
	var blocked := not _is_water(ahead) or not _is_water(Vector2(ahead.x, ahead.y + 8.0))
	if _turn_block > 0.0:
		if blocked:
			_speed_mul = 0.0   # just turned and still facing ground: wait, never swim into it
		return
	if blocked:
		if travel != 0 and (leaving or _facing() == travel):
			_speed_mul = 0.0   # crossing: rise over it (leaving: just wait while it fades)
			_held = true
			if not leaving:
				_climb_over()
			return
		turn_around()
		return
	# Tail touching the ground (e.g. swimming over a rock step): rise a little, keep going.
	# (Turning here would point the fish into the obstacle.)
	var tail := _body_centre() * 2.0 - position
	var tail_in_ground := not _is_water(tail)
	var open_above_tail := _is_water(tail + Vector2(0.0, -6.0))
	if tail_in_ground and open_above_tail:
		_target_depth -= 6.0
		_depth -= 0.5


func _fade_away():
	leaving = true
	_kill_tween()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 0.0, 1.2)
	_tween.tween_callback(_on_faded)


func _on_faded():
	removed.emit()
	queue_free()


func _back_to_swimming(direction: Vector2):
	_kill_tween()
	hooked = false
	show()
	_tilt = 0.0
	_vy = 0.0
	move_direction = direction
	update_sprite_direction(true)
	# Carry on swimming from exactly where it is now (no jump), at its own pace.
	_depth = position.y - _wave_offset()
	_target_depth = _depth
	_speed_mul = 1.0
	_step = 1
	# Crossing: carry on from here at its own pace (not carried to catch up the time on the hook).
	_cross_goal = (position.x - _cross_from) * travel
	_back_time = 0.0
	_stuck_time = 0.0
	if _style >= FIRST_NEW_STYLE:
		_step = -1          # start with the style's first (moving) step
		_fleeing = true     # and do not turn back towards the bait at once
		_uturn = false
		_swimming = false
		if _home != Vector2.INF and _home.distance_to(_body_centre()) > 60.0:
			_home = _find_home()   # taken far from home: this is home now
		if _lap_len > 0.0:     # LAPS: swim its laps at this depth now (if it likes it)
			_hold_y = clampf(_depth, _y_new(_min_depth), _y_new(_max_depth))
	_next_step()


# Middle of the fish's body in the parent's coordinates.
func _body_centre() -> Vector2:
	if sprite == null or sprite.texture == null:
		return position
	return transform * (sprite.offset + sprite.texture.get_size() / 2.0)


func _kill_tween():
	if _tween:
		_tween.kill()
		_tween = null


# ---------------------------------------------------------------------------------------------
# Newer styles (VERTICAL .. DEEP)
# ---------------------------------------------------------------------------------------------

# Fixed settings of the newer styles: how far it tilts its nose, how close to the ground
# it may swim and how far ahead it looks at the ground.
func _setup_style():
	_max_tilt = 0.0
	_tilt_rate = 1.5
	_tilt_floor = 10.0
	_bottom_margin = 14.0
	_look = 4.0
	_loop_rate = 1.5 * speed / LOOP_HALF_WIDTH
	if _style == Style.FIGURE8 and not _started:
		_loop_phase = randf() * TAU   # not every butterfly fish at the same point of its loop
	if _style == Style.VERTICAL:
		_max_tilt = 0.7
		_tilt_floor = 4.0   # slow sideways, so it tilts a lot: almost upright
	elif _style == Style.CHARGE:
		_max_tilt = 0.25
	elif _style == Style.LEAP:
		_max_tilt = 0.55
		_tilt_rate = 3.0
	elif _style == Style.HOME:
		_max_tilt = 0.15
	elif _style == Style.FIGURE8:
		_max_tilt = 0.35
	elif _style == Style.LURK:
		_max_tilt = 0.35
		_tilt_rate = 2.5
		_tilt_floor = 20.0
		_look = 8.0
	elif _style == Style.STALK:
		_max_tilt = 0.1
	elif _style == Style.CRAWL:
		_max_tilt = 0.35
		_bottom_margin = 9.0
		_look = 20.0
	elif _style == Style.MEANDER:
		_max_tilt = 0.3
	elif _style == Style.UPSTREAM:
		_max_tilt = 0.15
	elif _style == Style.JUMP:
		_max_tilt = 0.55
		_tilt_rate = 3.0
	elif _style == Style.DEEP:
		_max_tilt = 0.2
		_bottom_margin = 11.0
		_look = 16.0


# Pick what to do next (newer styles). Step 0 is always a moving step: a fish that just got
# away starts with it.
func _next_step_new():
	_run = 0.0
	if not _started:
		_started = true
		if _style == Style.LAPS or _style == Style.DEEP:
			_step = -1
	var may_turn := not _fleeing
	_fleeing = false
	if _style == Style.VERTICAL:      # rise or sink a long way, then hang there
		_step = (_step + 1) % 2
		if _step == 0:
			_set_speed(0.25, 0.5, 20.0)   # ends when it gets there (see _steer)
			_rise(9.0, 6.0)
			var r := _depth_range()
			var top := lerpf(r.x, r.y, _min_depth)
			var bottom := lerpf(r.x, r.y, _max_depth)
			var going_up := _depth > (top + bottom) / 2.0
			_target_depth = (top if going_up else bottom) + randf_range(-6.0, 6.0)
		else:
			_set_speed(0.04, 0.5, randf_range(1.5, 3.0))
			if may_turn and randf() < 0.5: _try_turn()
	elif _style == Style.CHARGE:      # very fast charge across the water, then a slow wide turn
		_step = (_step + 1) % 3
		if _step == 0:    # charge (ends near a wall or after _run_goal, see _steer)
			_set_speed(2.2, 1.4, 20.0)
			_run_goal = randf_range(500.0, 900.0)
			_rise(10.0, 20.0)
			if randf() < 0.3: _target_depth = _pick_new()
		elif _step == 1:  # brake and curve down (or up) into a wide turn
			_set_speed(0.3, 2.2, 1.0)
			_rise(30.0, 40.0)
			_hold_y = _depth
			var r := _depth_range()
			_target_depth = _depth + (40.0 if _depth + 40.0 < r.y else -40.0)
		else:             # turn at the bottom of the curve and come back up
			_try_turn()
			_set_speed(0.8, 1.0, 1.2)
			_rise(30.0, 40.0)
			_target_depth = _hold_y
	elif _style == Style.LEAP:        # fast near the surface, sharp quick rises and dives
		_step = (_step + 1) % 3
		if _step == 0:    # dive
			_set_speed(1.1, 3.0, randf_range(0.7, 1.1))
			_rise(70.0, 260.0)
			_target_depth = _y_new(randf_range(maxf(_min_depth, _max_depth - 0.1), _max_depth))
		elif _step == 1:  # shoot back up to just under the surface
			_set_speed(1.5, 4.0, randf_range(0.6, 0.9))
			_rise(80.0, 300.0)
			_target_depth = _y_new(0.0)
		else:             # race along just under the surface
			_set_speed(1.2, 2.0, randf_range(1.0, 2.5))
			_rise(20.0, 60.0)
			_target_depth = _y_new(randf_range(0.0, 0.1))
			if may_turn and randf() < 0.2: _try_turn()
	elif _style == Style.LAPS:        # fast laps at one depth, turning at the end of each run
		_rise(12.0, 30.0)
		if _step == 0:    # lap done: slow down for the turn
			_step = 1
			_set_speed(0.3, 3.0, 0.5)
		else:             # turn (not at the very start) and swim the next lap
			if _step == 1: _try_turn()
			if _lap_len <= 0.0:   # first lap: keep the depth it starts at (if it likes it)
				_lap_len = randf_range(340.0, 460.0)
				_hold_y = clampf(_depth, _y_new(_min_depth), _y_new(_max_depth))
			_step = 0
			_set_speed(1.0, 1.2, 60.0)   # ends after one lap (see _steer)
	elif _style == Style.DRIFT:       # floats near the surface, drifting slowly, often stops
		_step = (_step + 1) % 2
		_rise(3.0, 2.0)
		if _step == 0:
			_set_speed(0.7, 0.35, randf_range(3.0, 6.0))
			if randf() < 0.4: _target_depth = _pick_new()
		else:
			_set_speed(0.0, 0.35, randf_range(2.0, 4.5))
			if may_turn and randf() < 0.3: _try_turn()
	elif _style == Style.HOME:        # short darts out from its home spot and back
		if _home == Vector2.INF:
			_home = _find_home()
		_step = (_step + 1) % 4
		_rise(14.0, 40.0)
		if _step == 0:    # dart out
			if may_turn and randf() < 0.5: _try_turn()
			_set_speed(2.0, 16.0, randf_range(0.3, 0.45))
			_target_depth = _home.y + randf_range(-10.0, 10.0)
		elif _step == 1:  # look around
			_set_speed(0.1, 10.0, randf_range(0.3, 0.7))
		elif _step == 2:  # dart back home (ends there, see _steer)
			if (_home.x - _body_centre().x) * move_direction.x < 0.0:
				_try_turn()
			_set_speed(1.6, 12.0, 1.5)
			_target_depth = _home.y
		else:             # rest at home
			_set_speed(0.05, 8.0, randf_range(0.6, 1.5))
			if may_turn and randf() < 0.4: _try_turn()
	elif _style == Style.HOVER:       # almost still, slowly turning around, tiny drifts
		_step = (_step + 1) % 2
		_rise(2.0, 2.0)
		if _step == 0:    # turn and drift a tiny bit
			if may_turn and randf() < 0.75: _try_turn()
			_set_speed(0.45, 0.6, randf_range(1.2, 2.2))
			if randf() < 0.3: _target_depth = _depth + randf_range(-6.0, 6.0)
		else:
			_set_speed(0.0, 0.6, randf_range(2.0, 4.0))
	elif _style == Style.FIGURE8:     # figure-eight loops (moved along in _steer)
		_step = (_step + 1) % 2
		_step_left = randf_range(6.0, 12.0)
		_rise(5.0, 10.0)
		if randf() < 0.4: _target_depth = _pick_new()
		var drift := randf_range(2.0, 5.0)
		_drift = drift if (_drift >= 0.0) == (randf() < 0.7) else -drift
		if travel != 0:
			_drift = drift * travel   # crossing: the loops drift towards its side
	elif _style == Style.LURK:        # sits low, very slow, sometimes a short lunge upwards
		_step = (_step + 1) % 3
		if _step == 0 and may_turn and randf() < 0.45:
			_step = 2   # not this time: keep sitting
		if _step == 0:    # lunge
			if may_turn and randf() < 0.4: _try_turn()
			_set_speed(4.0, 18.0, 0.45)
			_rise(45.0, 160.0)
			_target_depth = _depth - randf_range(16.0, 26.0)
		elif _step == 1:  # settle back down
			_set_speed(0.2, 2.5, randf_range(1.5, 2.5))
			_rise(14.0, 30.0)
			_target_depth = _y_new(randf_range(maxf(_min_depth, 0.85), _max_depth))
		else:             # sit low, barely moving
			_set_speed(0.06, 1.0, randf_range(2.5, 5.0))
			_rise(8.0, 12.0)
			if _target_depth < _y_new(0.8):
				_target_depth = _y_new(randf_range(maxf(_min_depth, 0.85), _max_depth))
			if may_turn and randf() < 0.2: _try_turn()
	elif _style == Style.STALK:       # sprint, glide to a stop, then hold still a long time
		_step = (_step + 1) % 3
		if _step == 0:    # long fast sprint (turns first if there is no room)
			if not _clear_ahead(160.0) or (may_turn and randf() < 0.2): _try_turn()
			_set_speed(1.9, 3.0, randf_range(1.6, 2.4))
			_rise(12.0, 20.0)
			_target_depth = clampf(_pick_new(), _depth - 25.0, _depth + 25.0)
		elif _step == 1:  # glide to a stop
			_set_speed(0.0, 1.3, 1.4)
		else:             # hold perfectly still
			_set_speed(0.0, 2.0, randf_range(5.0, 9.0))
			_rise(3.0, 4.0)
	elif _style == Style.CRAWL:       # creeps along the floor (see _steer) with short stops
		_step = (_step + 1) % 2
		_rise(30.0, 80.0)
		if _step == 0:
			_set_speed(1.0, 5.0, randf_range(0.5, 1.0))
		else:
			if randf() < 0.2:
				_set_speed(0.0, 6.0, randf_range(1.5, 3.0))   # feels about with its whiskers
			else:
				_set_speed(0.0, 6.0, randf_range(0.25, 0.5))
			if may_turn and randf() < 0.15: _try_turn()
	elif _style == Style.MEANDER:     # slow smooth S-curves, speed and depth change gently
		_step = (_step + 1) % 3
		_rise(6.0, 6.0)
		if _step < 2:
			if _uturn: _try_turn()
			_uturn = false
			_set_speed(randf_range(0.5, 1.3), 0.35, randf_range(2.5, 4.0))
			_target_depth = _pick_new()
		else:             # slow down for a gentle U-turn
			_set_speed(0.25, 0.5, 1.5)
			_uturn = may_turn and randf() < 0.8
	elif _style == Style.UPSTREAM:    # faces the current: drifts back, then swims forward in bursts
		_step = (_step + 1) % 2
		_rise(8.0, 12.0)
		if _step == 0:    # burst forward
			if may_turn and randf() < 0.05:
				_speed_mul = 0.0
				_try_turn()
			_set_speed(1.7, 6.0, randf_range(0.5, 0.8))
			if randf() < 0.2: _target_depth = _depth + randf_range(-10.0, 10.0)
		else:             # the current pushes it back, tail first
			_set_speed(-0.5, 4.0, randf_range(2.0, 3.0))
	elif _style == Style.JUMP:        # rises fast to just under the surface, then sinks back
		_step = (_step + 1) % 4
		if _step == 0:    # swim about down at its depth
			_set_speed(0.8, 2.0, randf_range(4.0, 7.0))
			_rise(12.0, 20.0)
			_target_depth = _y_new(randf_range(_min_depth, _max_depth))
			if may_turn and randf() < 0.25: _try_turn()
		elif _step == 1:  # rush up (ends at the top, see _steer)
			_set_speed(1.8, 6.0, 1.6)
			_rise(75.0, 220.0)
			_target_depth = _y_new(0.0)
		elif _step == 2:  # snap at the surface
			_set_speed(0.5, 6.0, 0.3)
		else:             # sink back down
			_set_speed(0.7, 2.0, randf_range(2.0, 3.0))
			_rise(40.0, 50.0)
			_target_depth = _y_new(randf_range(_min_depth, _max_depth))
	elif _style == Style.DEEP:        # very long, slow, straight runs along the very bottom
		_rise(20.0, 40.0)
		if _step == 0:    # wall ahead: slow down for the turn
			_step = 1
			_set_speed(0.25, 1.2, 1.2)
		else:
			if _step == 1: _try_turn()
			_step = 0
			_set_speed(1.0, 0.5, 600.0)   # ends only near a wall (see _steer)
	else:
		_set_speed(1.0, 2.0, 3.0)


# Every frame (newer styles): the parts of a style that follow the fish as it swims.
func _steer(delta: float):
	if _style == Style.FIGURE8:
		if travel != 0:
			_drift = absf(_drift) * travel   # crossing: the loops always drift towards its side
		if _frozen:
			_frozen = false
			_speed_mul = 0.0
			_speed_target = 0.0
			return
		_loop_phase += _loop_dir * _loop_rate * delta
		var vx := _loop_dir * LOOP_HALF_WIDTH * _loop_rate * cos(_loop_phase) + _drift
		var facing := 1.0 if move_direction.x > 0.0 else -1.0
		if not _swimming and vx * facing < 0.0:
			# Just placed or let go: run the loop the way it faces.
			_loop_dir = -_loop_dir
			_drift = -_drift
			vx = -vx
		if absf(vx) > 0.5 and vx * facing < 0.0:
			if _can_turn():
				_flip()
			else:   # no room to turn here: run the loop the other way instead
				_loop_dir = -_loop_dir
				_drift = -_drift
				vx = -vx
		_speed_mul = absf(vx) / maxf(speed, 1.0)
		_speed_target = _speed_mul
	elif _style == Style.VERTICAL:
		if _step == 0 and absf(_depth - _target_depth) < 2.0:
			_step_left = 0.0
	elif _style == Style.CHARGE:
		if _step == 0 and (_run >= _run_goal or not _clear_ahead(110.0)):
			_step_left = 0.0
	elif _style == Style.LAPS:
		_target_depth = _hold_y
		if _step == 0 and (_run >= _lap_len or not _clear_ahead(50.0)):
			_step_left = 0.0
	elif _style == Style.HOME:
		if _swimming and position.distance_to(_last_pos) > 40.0:
			_home = _find_home()   # moved somewhere else (not by swimming): live here now
		if _step == 2 and (_home.x - _body_centre().x) * move_direction.x <= 2.0:
			_step_left = 0.0
	elif _style == Style.STALK:
		if _step == 0 and not _clear_ahead(70.0):
			_step_left = 0.0
	elif _style == Style.CRAWL:
		_target_depth = INF   # as low as it may go: on the floor
	elif _style == Style.DEEP:
		_target_depth = INF
		if _step == 0 and not _clear_ahead(40.0):
			_step_left = 0.0
	elif _style == Style.JUMP:
		if _step == 1 and _depth <= _y_new(0.0) + 3.0:
			_step_left = 0.0


# Move one frame (newer styles): sideways at its speed, up/down smoothly towards
# _target_depth, nose tilted the way it goes, always in open water.
func _swim(delta: float):
	var x0 := position.x
	var held := _frozen and travel != 0   # crossing, rock just ahead: no creeping into it
	_steer(delta)
	if _climb_left > 0.0 and _style != Style.CRAWL and _style != Style.DEEP:
		_target_depth = minf(_target_depth, _depth)   # just rose over rock: no diving back
	_frozen = false
	_speed_mul = move_toward(_speed_mul, _speed_target, _accel * delta)
	if held:
		_speed_mul = 0.0
	position.x += move_direction.x * speed * _speed_mul * delta
	_run += absf(position.x - x0)
	var r := _depth_range()
	_target_depth = clampf(_target_depth, r.x, r.y)
	var want := clampf((_target_depth - _depth) * 3.0, -_rise_speed, _rise_speed)
	_vy = move_toward(_vy, want, _rise_accel * delta)
	_depth += _vy * delta
	_bob_time += delta * 1.5
	_wave_time += delta * _wave_speed
	var offset := _wave_offset()
	# Nose up when rising, down when sinking (follows the path, not the small bob).
	var path_y := _depth + (offset if _wave_amp() > BOB else 0.0)
	if not _swimming:
		_last_path_y = path_y
		_last_pos = position
	var vy_path := (path_y - _last_path_y) / maxf(delta, 0.001)
	_last_path_y = path_y
	_update_tilt(delta, speed * _speed_mul, vy_path)
	# Never above the surface or in the ground, whatever the style asks for: keep the mouth
	# and the tail between the surface and the highest ground under the body.
	var tail := _tail_point() - position
	var safe_top := _surface_y() + SAFE_GAP + maxf(0.0, -tail.y)
	var safe_bottom := maxf(safe_top, _floor_under_body(0.0) - SAFE_GAP - maxf(0.0, tail.y))
	var y := _depth + offset
	if y < safe_top or y > safe_bottom:
		var safe_y := clampf(y, safe_top, safe_bottom)
		# A little too low (e.g. climbing a rock step, or tilting the tail down): ease back up
		# a few pixels a frame instead of hopping. SAFE_GAP keeps it in the water meanwhile.
		# A fish that is still fading in at the side (spawner) also eases into its safe band
		# instead of jumping on its first frame (it is almost invisible meanwhile).
		var just_born := _age < 0.6 and modulate.a < 0.6   # (fish.tscn's normal alpha is 0.9)
		var crawler := _style == Style.CRAWL or _style == Style.DEEP   # they climb rock steps
		if just_born or (crawler and y > safe_bottom and y - safe_bottom <= SAFE_GAP - 1.0 + CLAMP_STEP):
			safe_y = move_toward(y, safe_y, CLAMP_STEP)
		y = safe_y
		_depth = y - offset
		_vy = 0.0
		_tilt = move_toward(_tilt, 0.0, 3.0 * delta)   # level out
		_apply_rotation()
	position.y = y
	_keep_in_water()
	_swimming = true
	_last_pos = position


func _rise(top_speed: float, accel: float):
	_rise_speed = top_speed
	_rise_accel = maxf(accel, absf(_vy) * 2.5)   # always able to stop a fast rise or dive


func _new_wave_offset() -> float:
	if _style == Style.FIGURE8:
		return sin(2.0 * _loop_phase) * _wave_height   # two ups and downs per loop
	if _style == Style.DRIFT or _style == Style.HOVER or _style == Style.MEANDER:
		return sin(_wave_time) * _wave_height
	if _style == Style.STALK or _style == Style.CRAWL or _style == Style.DEEP:
		return 0.0
	if _style == Style.LURK:
		return sin(_bob_time) * BOB * 0.5
	return sin(_bob_time) * BOB


# Largest up/down offset of _new_wave_offset().
func _wave_amp() -> float:
	if _style == Style.FIGURE8 or _style == Style.DRIFT or _style == Style.HOVER \
			or _style == Style.MEANDER:
		return absf(_wave_height)
	if _style == Style.STALK or _style == Style.CRAWL or _style == Style.DEEP:
		return 0.0
	return BOB


# Lowest and highest _depth it may aim for here (parent's coordinates): under the surface,
# above the ground under its body, with room for its up-and-down wave.
func _depth_range() -> Vector2:
	var amp := _wave_amp()
	var lo := _surface_y() + SURFACE_GAP + amp
	var hi := _floor_under_body(_look) - _bottom_margin - amp
	return Vector2(lo, maxf(lo, hi))


# _depth for a depth between 0 (just under the surface) and 1 (just above the ground).
func _y_new(depth: float) -> float:
	var r := _depth_range()
	return lerpf(r.x, r.y, clampf(depth, 0.0, 1.0))


func _pick_new() -> float:
	return _y_new(randf_range(_min_depth, _max_depth))


# Y of the water surface (parent's coordinates).
func _surface_y() -> float:
	if _water == null:
		return swim_area.position.y - SURFACE_GAP
	var parent := get_parent() as Node2D
	var surface: float = _water.surface_y
	if parent:
		return parent.to_local(Vector2(parent.to_global(position).x, surface)).y
	return surface


# Highest ground (smallest Y, parent's coordinates) under the body, from the tail to
# `ahead` pixels in front of the mouth.
func _floor_under_body(ahead: float) -> float:
	if _water == null:
		return swim_area.end.y + SAFE_GAP
	var tail_x := _tail_point().x
	var a := minf(tail_x, position.x) - 2.0
	var b := maxf(tail_x, position.x) + 2.0
	if move_direction.x > 0.0:
		b += ahead
	else:
		a -= ahead
	var parent := get_parent() as Node2D
	if parent == null:
		var y: float = _water.floor_y_between(a, b)
		return y
	var ga := parent.to_global(Vector2(a, position.y))
	var gb := parent.to_global(Vector2(b, position.y))
	var gy: float = _water.floor_y_between(ga.x, gb.x)
	return parent.to_local(Vector2(ga.x, gy)).y


# End of the tail (parent's coordinates): the body's middle mirrored from the mouth.
func _tail_point() -> Vector2:
	return _body_centre() * 2.0 - position


# Open water `dist` pixels ahead (and halfway there) at the mouth's height.
func _clear_ahead(dist: float) -> bool:
	if travel != 0 and not leaving and _facing() == travel:
		return true   # crossing: it rises over anything in its way (see _keep_in_water)
	var floor_fish := _style == Style.CRAWL or _style == Style.DEEP
	for part in 2:
		var p := position + Vector2(move_direction.x * dist * (0.5 + 0.5 * part), 0.0)
		if not _is_water(p) or (not floor_fish and not _is_water(p + Vector2(0.0, 8.0))):
			return false
	return true


# Something in the way 8 pixels from `from` in direction `dir` (1 = right, -1 = left).
func _blocked(from: Vector2, dir: float) -> bool:
	var ahead := from + Vector2(dir * 8.0, 0.0)
	if not _is_water(ahead):
		return true
	var floor_fish := _style == Style.CRAWL or _style == Style.DEEP
	return not floor_fish and not _is_water(ahead + Vector2(0.0, 8.0))


# Turn (or stop) before swimming into rocks, domes, towers, the floor or the map edges.
func _keep_in_water():
	var facing := 1.0 if move_direction.x > 0.0 else -1.0
	if _speed_mul < -0.02:
		# Drifting back tail first (UPSTREAM): something behind it -> swim forward again.
		if _blocked(_tail_point(), -facing):
			_speed_mul = 0.0
			if _blocked(position, facing):
				_halt()
			else:
				_step = 1          # next step: the forward burst
				_step_left = 0.0
			return
	elif _blocked(position, facing):
		if travel != 0 and (leaving or int(facing) == travel):
			_halt()   # crossing: rise over it (leaving: just wait while it fades)
			if not leaving:
				_climb_over()
		elif _style == Style.UPSTREAM and not _blocked(_tail_point(), -facing):
			_speed_mul = 0.0       # stop; the current takes it back (it does not turn)
			if _step == 0:
				_step_left = 0.0
		elif _turn_block > 0.0 or not _can_turn():
			_halt()   # just turned (or no room to turn): wait, never swim into it
		elif _style == Style.FIGURE8:
			_loop_dir = -_loop_dir   # run the loop backwards: the same path, the other way
			_drift = -_drift
			turn_around()
		else:
			turn_around()
		return
	var tail := _tail_point()
	if not _is_water(tail) and _is_water(tail + Vector2(0.0, -6.0)):
		_target_depth -= 6.0
		_depth -= 0.5


# Stop moving sideways this frame.
func _halt():
	_speed_mul = 0.0
	_frozen = true


# Room to turn around: turning about the middle of the body puts the mouth where the tail
# end is now (about 25 px back), and it then swims that way.
func _can_turn() -> bool:
	var facing := 1.0 if move_direction.x > 0.0 else -1.0
	var new_mouth := Vector2(_tail_point().x, position.y)
	return _is_water(new_mouth) and not _blocked(new_mouth, -facing)


# Turn around (a turn the style wants), but only where there is room for it.
func _try_turn():
	if _can_turn():
		turn_around()


# Turn around without the short pause in wall checks (FIGURE8 at the end of each loop).
func _flip():
	move_direction = -move_direction
	update_sprite_direction(true)


func _update_tilt(delta: float, vx: float, vy: float):
	if _max_tilt <= 0.0 and _tilt == 0.0:
		return
	var want := 0.0
	if _max_tilt > 0.0:
		want = clampf(atan2(-vy, maxf(absf(vx), _tilt_floor)), -_max_tilt, _max_tilt)
	_tilt = move_toward(_tilt, want, _tilt_rate * delta)
	_apply_rotation()


func _apply_rotation():
	rotation = (SWIM_ANGLE - _tilt) * (1.0 if scale.x > 0.0 else -1.0)


# Home spot (HOME): the middle of its body now; moved into the open water when it is close
# to a wall on one side (e.g. it just came in at the side of the map).
func _find_home() -> Vector2:
	var spot := _body_centre()
	var open_left := _is_water(position + Vector2(-90.0, 0.0))
	var open_right := _is_water(position + Vector2(90.0, 0.0))
	if open_left != open_right:
		spot.x += 70.0 if open_right else -70.0
	return spot


# ---------------------------------------------------------------------------------------------
# Crossing the map (travel != 0, set by FishSpawner)
# ---------------------------------------------------------------------------------------------

# 1 when it faces right, -1 when it faces left.
func _facing() -> int:
	return 1 if move_direction.x > 0.0 else -1


# Every frame while crossing: on towards its side of the map, and leave once it is there.
func _cross(delta: float) -> void:
	if leaving:
		return
	var to_exit := (exit_x - position.x) * travel
	var front := position if _facing() == travel else _tail_point()
	if to_exit <= 0.0 or (to_exit < EXIT_ZONE and _blocked(front, travel)):
		_fade_away()   # out at the other side of the map
		return
	# It may swim the wrong way for a moment (its style), but not for long. FIGURE8 swims its
	# loops both ways; its loops drift across instead.
	if _facing() != travel and _style != Style.FIGURE8:
		_back_time += delta
		if _back_time > BACK_LIMIT:
			if _style < FIRST_NEW_STYLE or _can_turn():
				turn_around()
				_back_time = 0.0
			else:
				_climb_over()   # no room to turn here: rise until there is
	else:
		_back_time = 0.0
	# A slow kind that falls behind is carried along gently (like a slow current), so it gets
	# across too. A fast kind is always ahead and is never carried.
	var done := (position.x - _cross_from) * travel
	_cross_goal = clampf(_cross_goal + MIN_CROSS_SPEED * delta, done - MAX_AHEAD, done + MAX_LAG)
	var lag := _cross_goal - done
	if lag > 0.0:
		var step := minf(lag * 0.4, MAX_CARRY) * delta
		if _blocked(front, travel):
			_climb_over()
		else:
			position.x += travel * step
			if _home != Vector2.INF:
				_home.x += travel * step   # HOME: its home spot moves along with it
	# Not getting on at all (something in the way even just under the surface): leave.
	if lag >= MAX_LAG - 1.0:
		_stuck_time += delta
		if _stuck_time > STUCK_LIMIT:
			_fade_away()
	else:
		_stuck_time = 0.0


# Crossing: something is in the way (rock, a dome): rise over it instead of turning back.
func _climb_over() -> void:
	_climb_left = CLIMB_TIME
	if _style == Style.CRAWL or _style == Style.DEEP:
		return   # they follow the ground up by themselves (see _depth_range)
	_target_depth = minf(_target_depth, _depth - 10.0)
	if _style >= FIRST_NEW_STYLE:
		_rise(maxf(_rise_speed, 20.0), maxf(_rise_accel, 60.0))
		if _lap_len > 0.0:
			_hold_y = minf(_hold_y, _depth - 10.0)   # LAPS: its laps go over it now
