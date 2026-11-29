extends Node2D

## Puts the map's obstacles (old boots, shoes and tires: res://Obstacles/Obstacle.tscn) in the
## water once, when the map starts (since 2026-11-24): `count` of them - the map setting
## `obstacle_count` (Map 1 6, Map 2 8, Map 3 10) - about as many of each kind, each at a random
## spot in open water: between the walls, at least `top_gap` below the surface (under the boat),
## never in the sand, rocks, domes or buildings, and not touching each other. No more come later
## in the round; a new round (Try Again, the map chosen again) puts them at new random spots.
##
## Put it in every map scene (instance res://Obstacles/ObstacleSpawner.tscn) BEFORE FishSpawner,
## so the fish and the fishing line are drawn in front of the obstacles.
## Other nodes find it with:  get_tree().get_first_node_in_group("obstacle_spawner")

const Maps = preload("res://Maps/maps.gd")
const Obstacle = preload("res://Obstacles/obstacle.gd")
const OBSTACLE_SCENE := preload("res://Obstacles/Obstacle.tscn")

## Off: the maps start with no obstacles (tests that are not about them turn it off).
static var enabled := true

## Use the map's obstacle_count (res://Maps/mapN.tres) instead of `count`.
@export var use_map_settings := true
## How many obstacles the map gets.
@export var count := 8
## No obstacle higher than this many pixels under the water surface (room for the boat).
@export var top_gap := 70.0
## Pixels between the middles of two obstacles (less only if there is no room otherwise).
@export var min_gap := 100.0
## Pixels kept free next to the walls at the sides.
@export var edge_gap := 24.0

var _water: Node


func _enter_tree() -> void:
	add_to_group("obstacle_spawner")


func _ready() -> void:
	_water = get_tree().get_first_node_in_group("water")
	if use_map_settings:
		count = Maps.current(get_tree()).obstacle_count
	if enabled:
		place_all()


## The obstacles in the water now.
func get_obstacles() -> Array:
	return get_children().filter(func(c): return c.is_in_group("obstacles") and not c.is_queued_for_deletion())


## Put `count` obstacles at new random spots (the old ones are removed). The map start does
## this once. Not in a map (no Water node, e.g. this scene run on its own): none.
func place_all() -> void:
	for old in get_obstacles():
		remove_child(old)
		old.queue_free()
	if _water == null:
		return
	# About as many of each kind (6 = 2 boots, 2 shoes, 2 tires), in a random order.
	var ids: Array = Obstacle.KINDS.keys()
	ids.shuffle()
	var kinds := []
	for i in count:
		kinds.append(ids[i % ids.size()])
	kinds.shuffle()
	var taken: Array[Rect2] = []
	for id in kinds:
		var obstacle: Node2D = OBSTACLE_SCENE.instantiate()
		obstacle.set_kind(id)
		add_child(obstacle)
		obstacle.sprite.flip_h = randf() < 0.5
		var size: Vector2 = obstacle.hit_rect().size
		var spot := _find_spot(size, taken)
		if spot == Vector2.INF:
			push_warning("ObstacleSpawner: no room for obstacle %d of %d" % [taken.size() + 1, count])
			remove_child(obstacle)
			obstacle.queue_free()
			continue
		obstacle.global_position = spot
		taken.append(Rect2(spot - size / 2.0, size))


# A random spot (the middle of a size-big obstacle) in open water, away from the others;
# Vector2.INF if there is none.
func _find_spot(size: Vector2, taken: Array[Rect2]) -> Vector2:
	if _water == null:
		return Vector2.INF
	var reach := _reach_range()
	for attempt in 600:
		# Spread them out; only if that does not work, allow them closer (never touching).
		var gap := min_gap if attempt < 300 else (min_gap * 0.6 if attempt < 450 else 0.0)
		var x := randf_range(reach.x + size.x / 2.0, reach.y - size.x / 2.0)
		var top: float = _water.surface_y + top_gap + size.y / 2.0
		var bottom: float = _water.floor_y_between(x - size.x / 2.0, x + size.x / 2.0) - size.y / 2.0 - 4.0
		if bottom <= top:
			continue
		var spot := Vector2(x, randf_range(top, bottom))
		var box := Rect2(spot - size / 2.0, size)
		if not _in_open_water(box):
			continue
		var free := true
		for other in taken:
			if other.grow(8.0).intersects(box) or other.get_center().distance_to(spot) < gap:
				free = false
				break
		if free:
			return spot
	return Vector2.INF


# True if the whole box (and 4 px around it) is open water.
func _in_open_water(box: Rect2) -> bool:
	var area := box.grow(4.0)
	var y := area.position.y
	while y <= area.end.y:
		var x := area.position.x
		while x <= area.end.x:
			if not _water.is_water(Vector2(x, y)):
				return false
			x += 6.0
		if not _water.is_water(Vector2(area.end.x, y)):
			return false
		y += 6.0
	return _water.is_water(area.end) and _water.is_water(Vector2(area.position.x, area.end.y))


# Open water between the walls (world X from, to), like FishSpawner: the TowerWalls node's
# rectangle shapes, then `edge_gap` more.
func _reach_range() -> Vector2:
	var lo: float = _water.left_x
	var hi: float = _water.right_x
	var mid := (lo + hi) / 2.0
	var walls := get_parent().get_node_or_null("TowerWalls") if get_parent() else null
	if walls:
		for c in walls.get_children():
			var shape := c as CollisionShape2D
			if shape == null or not (shape.shape is RectangleShape2D):
				continue
			var half: float = (shape.shape as RectangleShape2D).size.x / 2.0 * absf(shape.global_scale.x)
			var cx := shape.global_position.x
			if cx < mid:
				lo = maxf(lo, cx + half)
			else:
				hi = minf(hi, cx - half)
	return Vector2(lo + edge_gap, hi - edge_gap)
