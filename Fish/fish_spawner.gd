extends Node2D

## Adds swimming fish (Fish/fish.tscn) to the water during a round.
## - Only the kinds of fish that live in this map (res://Maps/mapN.tres, found through the
##   MapInfo node) appear here. The map starts with `start_fish` fish (0 = no fish).
## - When the fish come (the map's settings):
##   - every normal kind comes in once every `normal_interval` seconds (60 = every minute);
##     in the first minute they come one after another, not all at once;
##   - the rare kinds (`rare` on in their fish type, 5 per map) come only from
##     `rare_start_time` (180 s = after 3:00), then every rare kind once every
##     `rare_interval` seconds (30), also one after another.
##   The round time only counts while the game runs (not while paused) and not while the
##   spawner is held (`hold()`: the Map 1 tutorial holds it until the tutorial is over).
## - At most `max_fish` fish swim at once: a fish that is due while the water is full waits,
##   and comes in as soon as there is room (the one that has waited longest first).
## - New fish always come in at the left or the right side of the map (they fade in there) and
##   swim across to the other side, where they leave (fade away). See Fishmove.gd `travel`.
## - Fish only appear where the fishing line can reach them: between the walls that stop the
##   boat (the TowerWalls shapes), and never within LINE_GAP (left/right) of a fishing line
##   that is in the water: if the line is near one side, the fish comes in at the other side
##   (if both sides are near a line, it tries again a moment later).
## - Rare fish get a gold outline, and when one comes in at a side `rare_fish_appeared` is
##   emitted (FishHUD shows "Rare fish spawn").
## - A crossing fish that is still in the water after `max_crossing_time` seconds fades away
##   (it got stuck somewhere); caught fish are removed too.
## Fish stay in open water using the level's Water node (no fish inside rocks or domes).
##
## Put this node in the level ABOVE the player in the scene tree, so the fishing line and
## bait are drawn in front of the fish.

## A rare fish has just come in at a side.
signal rare_fish_appeared(kind: ItemData, from_left: bool)

const FishTypes = preload("res://Fish/fish_types.gd")
const Maps = preload("res://Maps/maps.gd")
const FISH_SCENE := preload("res://Fish/fish.tscn")

## Take the kinds of fish, max_fish, start_fish and the times below from the map's settings
## (res://Maps/mapN.tres). Turn off to use the values below instead (with every kind of fish).
@export var use_map_settings := true
## Most fish swimming at once.
@export var max_fish := 15
## Fish already swimming when the level starts.
@export var start_fish := 0
## Every normal kind comes in once every this many seconds.
@export var normal_interval := 60.0
## Rare kinds come only after this many seconds of the round...
@export var rare_start_time := 180.0
## ...then every rare kind once every this many seconds.
@export var rare_interval := 30.0
## Seconds of the round before the first fish comes in.
@export var first_fish_time := 1.0
## A crossing fish still in the water after this many seconds fades away (it got stuck).
@export var max_crossing_time := 180.0
## How long a fish that does not cross stays before it fades away (seconds). Only fish made
## with spawn(..., travel_dir = 0), e.g. by tests.
@export var min_lifetime := 35.0
@export var max_lifetime := 75.0
## Open water to use only when the level has no Water node (this node's coordinates).
@export var swim_area := Rect2(16, 392, 1120, 210)

## The kinds of fish that can appear here (this map's).
var kinds: Array = FishTypes.ALL

## New fish do not appear closer than this (pixels, left/right) to a fishing line in the water.
const LINE_GAP := 90.0
## Seconds between two looks at which fish are due.
const CHECK_EVERY := 0.2

var _water: Node
var _reach := Vector2(56.0, 1096.0)   # X range for new fish (see _reach_range)
var _round_time := 0.0
var _held := false
var _due := {}          # kind -> round time (seconds) when its next fish comes in
var _check_left := 0.0


func _enter_tree() -> void:
	add_to_group("fish_spawner")


func _ready() -> void:
	_water = get_tree().get_first_node_in_group("water")
	_reach = _reach_range()
	if use_map_settings:
		var m: Resource = Maps.current(get_tree())
		kinds = m.fish_types
		max_fish = m.max_fish
		start_fish = m.start_fish
		normal_interval = m.normal_interval
		rare_start_time = m.rare_start_time
		rare_interval = m.rare_interval
	for i in start_fish:
		var kind := pick_kind_to_spawn()
		var at := _random_spot_inside(kind, true)
		if at != Vector2.INF:
			var way := 1 if randf() < 0.5 else -1
			var exit_x := _reach.y if way > 0 else _reach.x
			if (exit_x - at.x) * way < 200.0:
				way = -way   # too close to that side: it would leave at once, so it goes the long way
			spawn(kind, at, way, way)
	plan_round()


## Make the plan of when each kind comes in, from the start of the round (round time 0):
## the normal kinds one after another from first_fish_time, spread over normal_interval;
## the rare kinds one after another from rare_start_time, spread over rare_interval. The order
## is random every round.
func plan_round() -> void:
	_round_time = 0.0
	_check_left = 0.0
	_due.clear()
	var normal := kinds.filter(func(k): return not FishTypes.is_rare(k))
	var rare := kinds.filter(func(k): return FishTypes.is_rare(k))
	normal.shuffle()
	rare.shuffle()
	for i in normal.size():
		_due[normal[i]] = first_fish_time + i * normal_interval / normal.size()
	for i in rare.size():
		_due[rare[i]] = rare_start_time + i * rare_interval / rare.size()


## Hold the round: no new fish come and the round time stops (the Map 1 tutorial).
func hold() -> void:
	_held = true


## Go on after hold().
func release() -> void:
	_held = false


## True while hold() is on.
func is_held() -> bool:
	return _held


## Seconds of the round so far (counted while the game runs and the spawner is not held).
func round_time() -> float:
	return _round_time


## Round time when the next fish of this kind comes in (INF if it never does).
func next_time(kind: ItemData) -> float:
	return float(_due.get(kind, INF))


## Seconds between two fish of this kind (normal_interval, or rare_interval for a rare kind).
func interval_of(kind: ItemData) -> float:
	return rare_interval if FishTypes.is_rare(kind) else normal_interval


func _process(delta: float) -> void:
	if _held:
		return
	_round_time += delta
	_check_left -= delta
	if _check_left > 0.0:
		return
	_check_left = CHECK_EVERY
	_spawn_due()


# Every kind whose time has come gets a fish (the one that has waited longest first), while
# there is room. A kind that cannot come in now (water full, or a fishing line at both sides)
# stays due and comes as soon as it can; its next fish is interval_of() after that.
func _spawn_due() -> void:
	var due := kinds.filter(func(k): return _due.has(k) and float(_due[k]) <= _round_time)
	due.sort_custom(func(a, b): return float(_due[a]) < float(_due[b]))
	for kind in due:
		if get_fish().size() >= max_fish:
			return
		if _spawn_at_side(kind):
			_due[kind] = _round_time + interval_of(kind)


## A random kind of fish of this map, weighted by spawn_rate.
func pick_kind() -> ItemData:
	var total := 0.0
	for kind in kinds:
		total += _rate(kind)
	var roll := randf() * total
	for kind in kinds:
		roll -= _rate(kind)
		if roll <= 0.0:
			return kind
	return kinds.back()


## The kind for a start fish: one that is missing from the mix. Each kind should have
## about spawn_rate / (all spawn rates) * max_fish fish in the water; the kinds that have
## fewer than that are picked, the more missing the likelier.
func pick_kind_to_spawn() -> ItemData:
	var total := 0.0
	for kind in kinds:
		total += _rate(kind)
	if total <= 0.0:
		return pick_kind()
	var swimming := {}
	for f in get_fish():
		swimming[f.fish_data] = int(swimming.get(f.fish_data, 0)) + 1
	var missing := []
	var all_missing := 0.0
	for kind in kinds:
		var m := maxf(0.0, _rate(kind) / total * max_fish - int(swimming.get(kind, 0)))
		missing.append(m)
		all_missing += m
	if all_missing <= 0.0:
		return pick_kind()
	var roll := randf() * all_missing
	for i in kinds.size():
		roll -= missing[i]
		if roll <= 0.0 and missing[i] > 0.0:
			return kinds[i]
	return pick_kind()


## Add one fish of `kind` with its mouth at `at` (this node's coordinates).
## facing: 1 = swim right, -1 = swim left, 0 = random.
## travel_dir: 1 = cross the map to the right side and leave there, -1 = to the left side,
## 0 = no crossing (it wanders and fades away after its lifetime).
func spawn(kind: ItemData, at: Vector2, facing := 0, travel_dir := 0) -> Node2D:
	var fish: Node2D = FISH_SCENE.instantiate()
	fish.fish_data = kind
	fish.swim_area = swim_area
	fish.rare = FishTypes.is_rare(kind)
	fish.travel = travel_dir
	if travel_dir != 0:
		fish.exit_x = _reach.y if travel_dir > 0 else _reach.x
		fish.lifetime = max_crossing_time
	else:
		fish.lifetime = randf_range(min_lifetime, max_lifetime)
	fish.position = at
	add_child(fish)
	if travel_dir != 0 and facing == 0:
		facing = travel_dir
	var right := facing > 0 or (facing == 0 and randf() < 0.5)
	fish.move_direction = Vector2.RIGHT if right else Vector2.LEFT
	fish.update_sprite_direction()
	return fish


## Fish swimming now (not leaving or being removed).
func get_fish() -> Array:
	return get_children().filter(func(c): return c.is_in_group("swimming_fish") \
		and not c.is_queued_for_deletion() and not c.leaving)


func _rate(kind: ItemData) -> float:
	var r: Variant = kind.get("spawn_rate")
	return maxf(0.0, float(r)) if r != null else 1.0


# A new fish comes in at the left or right side and crosses the map. False if it could not.
func _spawn_new(kind: ItemData) -> bool:
	return _spawn_at_side(kind)


# A new fish fades in at the left or right side of the open water and swims across. Never near
# a fishing line: if the line is at one side, the other side is tried; if no side is free, no
# fish comes this time (false; _spawn_due tries again soon).
func _spawn_at_side(kind: ItemData) -> bool:
	var lines := _line_xs()
	var from_left := randf() < 0.5
	for attempt in 6:
		if attempt == 3:
			from_left = not from_left
		var y := _depth_y(kind, (_reach.x + _reach.y) / 2.0)
		var x := _side_x(y, from_left)
		if x != INF and not _near_line(x, lines):
			var way := 1 if from_left else -1
			_fade_in(spawn(kind, Vector2(x, y), way, way))
			if FishTypes.is_rare(kind):
				rare_fish_appeared.emit(kind, from_left)
			return true
	return false


func _fade_in(fish: Node2D) -> void:
	var alpha: float = fish.modulate.a
	fish.modulate.a = 0.0
	fish.create_tween().tween_property(fish, "modulate:a", alpha, 0.8)


# A random spot in open water at a depth this kind likes, between the walls (or INF if none
# found). away_from_lines: not within LINE_GAP of a fishing line that is in the water.
func _random_spot_inside(kind: ItemData, away_from_lines := false) -> Vector2:
	var lines: Array[float] = []
	if away_from_lines:
		lines = _line_xs()
	for attempt in 30:
		var x := randf_range(_reach.x, _reach.y)
		if _near_line(x, lines):
			continue
		var p := Vector2(x, _depth_y(kind, x))
		if _open(p) and _open(p + Vector2(-34, 0)) and _open(p + Vector2(34, 0)):
			return p
	return Vector2.INF


# X (this node's coordinates) of every fishing line that is in the water.
func _line_xs() -> Array[float]:
	var lines: Array[float] = []
	for hook in get_tree().get_nodes_in_group("fishing_hook"):
		var end := hook.get("hook_end") as Node2D
		if end and end.is_visible_in_tree():
			lines.append(to_local(end.global_position).x)
	return lines


# True if X is closer than LINE_GAP (left/right) to one of these lines.
func _near_line(x: float, lines: Array[float]) -> bool:
	return lines.any(func(lx: float): return absf(x - lx) < LINE_GAP)


# X range (this node's coordinates) for new fish: the open water between the walls that stop
# the boat (TowerWalls), 40 px in from them, so the fishing line can reach every new fish.
# Crossing fish leave when they get to the far end of this range.
func _reach_range() -> Vector2:
	var lo: float = _water.left_x if _water else swim_area.position.x
	var hi: float = _water.right_x if _water else swim_area.end.x
	var mid := (lo + hi) / 2.0
	var walls := get_parent().get_node_or_null("TowerWalls") if get_parent() else null
	if walls:
		for c in walls.get_children():
			var shape := c as CollisionShape2D
			if shape == null or not (shape.shape is RectangleShape2D):
				continue
			var half: float = (shape.shape as RectangleShape2D).size.x / 2.0 * absf(shape.global_scale.x)
			var cx := to_local(shape.global_position).x
			if cx < mid:
				lo = maxf(lo, cx + half)
			else:
				hi = minf(hi, cx - half)
	return Vector2(lo + 40.0, hi - 40.0)


# Y for a random depth in this kind's range at X.
func _depth_y(kind: ItemData, x: float) -> float:
	var lo: Variant = kind.get("min_depth")
	var hi: Variant = kind.get("max_depth")
	var depth := randf_range(float(lo) if lo != null else 0.1, float(hi) if hi != null else 0.9)
	if _water:
		return float(_water.depth_to_y(x, depth))
	return lerpf(swim_area.position.y, swim_area.end.y, depth)


# First open-water X from the left or right side at height Y, with room for the body: open
# water every 8 px over 40 px (and a little below), so neither the mouth nor the body starts in
# rock or on a dome's curved top.
func _side_x(y: float, from_left: bool) -> float:
	var x0: float = _reach.x - 40.0   # the inside edge of the walls
	var x1: float = _reach.y + 40.0
	var step := 8.0 if from_left else -8.0
	var x := x0 + 4.0 if from_left else x1 - 4.0
	while x > x0 and x < x1:
		var room := true
		for k in 6:
			var p := Vector2(x + step * k, y)
			if not _open(p) or not _open(p + Vector2(0.0, 6.0)):
				room = false
				break
		if room:
			return x + step * 4.0   # a body length in, so the whole fish is in the water
		x += step
	return INF


func _open(p: Vector2) -> bool:
	if _water:
		return _water.is_water(p)
	return swim_area.has_point(p)
