extends Node

## The water in the level: where the surface is and where the solid ground is under it.
## Ground = the rock, dome and tower tiles (sources `solid_sources`) of the map's main tile layer
## (the TileMapLayer "TileMap/Main"), measured pixel by pixel from the tile pictures (so the rounded
## dome tops and the rock steps are followed exactly). Where a column has none of those tiles, the
## sea floor is the sand at `sand_y`.
## The fishing line, the bait and the swimming fish use this so they never go through the
## sea floor, the domes, the towers or the rocks.
##
## Other nodes find it with:  get_tree().get_first_node_in_group("water")

## The map's main tile layer (TileMap/Main: the tiles the owner paints). Empty = the sibling
## node "TileMap" and its child "Main".
@export var main_layer: TileMapLayer
## Tile source ids that are solid: 1 = Tile.png (rocks), 4 = tower.png, 11 = dome-2.png.
@export var solid_sources: Array[int] = [1, 4, 11]
## Y of the water surface (world pixels).
@export var surface_y := 376.0
## Y of the sand on the sea floor where there are no solid tiles (world pixels).
@export var sand_y := 612.0

var left_x := 0.0
var right_x := 1152.0
var _floor := PackedFloat32Array()   # floor Y for each world pixel column from left_x


func _enter_tree() -> void:
	add_to_group("water")


func _ready() -> void:
	if main_layer == null:
		main_layer = get_parent().get_node_or_null("TileMap/Main") as TileMapLayer
	_build()


func _build() -> void:
	if main_layer == null or main_layer.tile_set == null:
		_floor = PackedFloat32Array([sand_y])
		return
	var tile_size := main_layer.tile_set.tile_size
	var used := main_layer.get_used_rect()
	var origin := main_layer.global_position
	left_x = origin.x + used.position.x * tile_size.x
	right_x = origin.x + used.end.x * tile_size.x
	_floor.resize(int(right_x - left_x))
	_floor.fill(sand_y)
	var images := {}   # source id -> Image of its atlas texture
	for cell in main_layer.get_used_cells():
		var source_id := main_layer.get_cell_source_id(cell)
		if not source_id in solid_sources:
			continue
		var cell_x := origin.x + cell.x * tile_size.x
		var cell_y := origin.y + cell.y * tile_size.y
		if cell_y + tile_size.y <= surface_y:
			continue
		var image := _source_image(source_id, images)
		var atlas := main_layer.get_cell_atlas_coords(cell)
		for px in tile_size.x:
			var top := _first_solid_row(image, atlas, tile_size, px)
			if top < 0:
				continue   # see-through column in this tile
			var y := cell_y + top
			var col := int(cell_x - left_x) + px
			if y > surface_y and col >= 0 and col < _floor.size() and y < _floor[col]:
				_floor[col] = y


func _source_image(source_id: int, cache: Dictionary) -> Image:
	if not cache.has(source_id):
		var source := main_layer.tile_set.get_source(source_id) as TileSetAtlasSource
		cache[source_id] = source.texture.get_image() if source and source.texture else null
	return cache[source_id]


# First row (0..tile height-1) in this column of the tile that is not see-through, or -1.
func _first_solid_row(image: Image, atlas: Vector2i, tile_size: Vector2i, px: int) -> int:
	if image == null:
		return 0   # no picture to read: treat the whole tile as solid
	var x := atlas.x * tile_size.x + px
	for py in tile_size.y:
		var y := atlas.y * tile_size.y + py
		if x < image.get_width() and y < image.get_height() and image.get_pixel(x, y).a > 0.5:
			return py
	return -1


## Y of the solid ground (or sand) under world X.
func floor_y(x: float) -> float:
	if _floor.is_empty():
		return sand_y
	return _floor[clampi(int(floor(x - left_x)), 0, _floor.size() - 1)]


## Highest ground (smallest Y) under the world X range from_x..to_x.
func floor_y_between(from_x: float, to_x: float) -> float:
	var a := minf(from_x, to_x)
	var b := maxf(from_x, to_x)
	var y := floor_y(a)
	var x := a + 1.0
	while x <= b:
		y = minf(y, floor_y(x))
		x += 1.0
	return minf(y, floor_y(b))


## True if the world point is in open water (under the surface, above the ground, inside the map).
func is_water(p: Vector2) -> bool:
	return p.x >= left_x and p.x < right_x and p.y > surface_y and p.y < floor_y(p.x)


## World Y for a depth between 0 (just under the surface) and 1 (just above the ground) at X.
func depth_to_y(x: float, depth: float, margin := 14.0) -> float:
	var top := surface_y + margin
	var bottom := maxf(top, floor_y(x) - margin)
	return lerpf(top, bottom, clampf(depth, 0.0, 1.0))
