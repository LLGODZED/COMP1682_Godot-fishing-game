extends SceneTree

# Map art of Map1, Map2 and Map3: the sky (BackgroundmapN.tscn) is the first child and covers the
# 1152x648 screen 1:1, the node "TileMap" (a Node2D since 2026-11-24, no old TileMap node left)
# holds the TileMapLayer nodes (first "Main", which Water reads, then "Back" behind; Map1/Map2 also
# "Front"), all with the same TileSet at (0, 0), no tile points at a missing atlas tile, no screen
# pixel is left empty, under the water every pixel is a tile pixel (the sky never shows through
# the water), the multi-tile pictures are complete and the bottom row's sand is flipped (only
# plain sand shows).
# The scenes are only instanced, never added to the tree (no game script runs, nothing is saved).
# Usage: godot --headless --path <project> --script tests/test_map.gd [-- Map2=<other file.tscn> ...]
var fails := 0

const SCREEN := Vector2i(1152, 648)
const FLIP_H := 4096    # TileSetAtlasSource.TRANSFORM_FLIP_H (in the alternative id)
const FLIP_V := 8192    # TileSetAtlasSource.TRANSFORM_FLIP_V
const TRANSPOSE := 16384
const BOTTOM_ROW := 40
const COLS := 72         # 16 px cells across the screen
const ROWS := 41         # row 40 is half on screen

# surface = tile row of the water-surface tiles (below it only tiles may show),
# water = tile source of the water picture (Middle.png),
# pictures = [source, offset (cell - atlas), atlas area (empty = the whole picture)] that must be complete.
const MAPS := {
	"Map1": {"surface": 22, "water": 8, "pictures": [
		[2, Vector2i(0, 5), Rect2i()], [2, Vector2i(27, 5), Rect2i()], [2, Vector2i(52, 5), Rect2i()],
		[4, Vector2i(0, 32), Rect2i()], [4, Vector2i(71, 32), Rect2i()],
		# domes from atlas row 1 (the owner left out row 0, the top 2 px of the glass arc)
		[11, Vector2i(6, 34), Rect2i(0, 1, 5, 5)], [11, Vector2i(61, 34), Rect2i(0, 1, 5, 5)],
		[3, Vector2i(-3, 13), Rect2i(3, 0, 33, 9)]]},   # shipwreck above the water, on screen
	"Map2": {"surface": 23, "water": 1, "pictures": [
		[0, Vector2i(0, 2), Rect2i()], [0, Vector2i(27, 1), Rect2i()], [0, Vector2i(52, 1), Rect2i()],
		[4, Vector2i(0, 18), Rect2i()], [4, Vector2i(71, 18), Rect2i()],
		[4, Vector2i(6, 33), Rect2i()], [4, Vector2i(65, 33), Rect2i()],
		[5, Vector2i(17, 22), Rect2i(0, 0, 36, 18)]]},   # sunken ship (3_wreck.png: 3.png without its sand dunes)
	"Map3": {"surface": 24, "water": 0, "pictures": [
		[2, Vector2i(0, 1), Rect2i()], [2, Vector2i(25, 1), Rect2i()], [2, Vector2i(51, 2), Rect2i()],
		[1, Vector2i(0, 29), Rect2i()], [1, Vector2i(71, 29), Rect2i()],
		[1, Vector2i(5, 33), Rect2i()], [1, Vector2i(66, 33), Rect2i()],
		[4, Vector2i(0, 19), Rect2i()], [4, Vector2i(67, 19), Rect2i()]]},
}

var images := {}   # texture resource path -> Image
var masks := {}    # "texture/atlas/alternative" -> PackedByteArray of 256 (1 = opaque pixel)


func check(label: String, cond: bool) -> void:
	print(("PASS  " if cond else "FAIL  ") + label)
	if not cond:
		fails += 1


func _image(tex: Texture2D) -> Image:
	if not images.has(tex.resource_path):
		var img := tex.get_image()
		if img.is_compressed():
			img.decompress()
		images[tex.resource_path] = img
	return images[tex.resource_path]


## Opaque pixels of a placed tile as drawn (flips applied), 16x16 = 256 bytes.
func _mask(ts: TileSet, sid: int, atlas: Vector2i, alt: int) -> PackedByteArray:
	var tex := (ts.get_source(sid) as TileSetAtlasSource).texture
	var key := "%s/%s/%d" % [tex.resource_path, atlas, alt]
	if masks.has(key):
		return masks[key]
	var img := _image(tex)
	var m := PackedByteArray()
	m.resize(256)
	for py in 16:
		for px in 16:
			var sx := px
			var sy := py
			if alt & TRANSPOSE:
				sx = py
				sy = px
			if alt & FLIP_H:
				sx = 15 - sx
			if alt & FLIP_V:
				sy = 15 - sy
			var p := Vector2i(atlas.x * 16 + sx, atlas.y * 16 + sy)
			if p.x < img.get_width() and p.y < img.get_height() and img.get_pixelv(p).a >= 0.99:
				m[py * 16 + px] = 1
	masks[key] = m
	return m


func _has_pixels(img: Image, a: Vector2i) -> bool:
	for py in 16:
		for px in 16:
			var p := Vector2i(a.x * 16 + px, a.y * 16 + py)
			if p.x < img.get_width() and p.y < img.get_height() and img.get_pixelv(p).a > 0.01:
				return true
	return false


## The screen parts the Background covers with opaque pixels: [sky picture rect, fill rect]
## (empty rects when that part is missing or not drawn 1:1). Also checks the sky is in sync.
func _check_background(id: String, scene: Node) -> Array:
	var bg: Node2D = null
	if scene.get_child_count() > 0:
		bg = scene.get_child(0) as Node2D
	var ok := bg != null and bg.name == "Background"
	check("%s: Background is the first child of the root" % id, ok)
	if not ok:
		return [Rect2(), Rect2()]
	var want_path := "res://Maps/Background%s.tscn" % id.to_lower()
	check("%s: Background is %s (got %s)" % [id, want_path, bg.scene_file_path], bg.scene_file_path == want_path)
	check("%s: Background is drawn behind every tile layer (z_index %d <= -2)" % [id, bg.z_index], bg.z_index <= -2)
	var sky := bg.get_node_or_null("Back") as Sprite2D
	var fill := bg.get_node_or_null("Fill") as ColorRect
	var sky_rect := Rect2()
	var fill_rect := Rect2()
	if sky and sky.texture:
		var tex_size := sky.texture.get_size()
		var size := sky.region_rect.size if sky.region_enabled else tex_size
		var one_to_one := bg.position == Vector2.ZERO and bg.scale == Vector2.ONE and sky.scale == Vector2.ONE \
			and not sky.centered and sky.offset == Vector2.ZERO and sky.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
		var repeats := size.x <= tex_size.x or sky.texture_repeat == CanvasItem.TEXTURE_REPEAT_ENABLED
		var img := _image(sky.texture)
		var opaque := true
		for y in img.get_height():
			for x in img.get_width():
				if img.get_pixel(x, y).a < 0.99:
					opaque = false
		check("%s: sky picture drawn 1:1 (nearest, not stretched), repeating across, fully opaque" % id, one_to_one and repeats and opaque and size.y <= tex_size.y)
		if one_to_one and repeats and opaque:
			sky_rect = Rect2(sky.position, size)
		if fill:
			var bottom := img.get_pixel(0, img.get_height() - 1)
			var flat := true
			for x in img.get_width():
				if img.get_pixel(x, img.get_height() - 1) != bottom:
					flat = false
			check("%s: Fill has the colour of the sky picture's flat bottom row (%s, Fill %s)" % [id, bottom.to_html(false), fill.color.to_html(false)],
				flat and fill.color.to_rgba32() == bottom.to_rgba32())
			check("%s: Fill starts where the sky picture ends (y %d)" % [id, int(sky.position.y + size.y)], is_equal_approx(fill.position.y, sky.position.y + size.y))
	else:
		check("%s: Background has a Sprite2D \"Back\" with the sky picture" % id, false)
	if fill and fill.color.a >= 0.99 and bg.position == Vector2.ZERO and bg.scale == Vector2.ONE:
		fill_rect = Rect2(fill.position, fill.size)
	var covered := Rect2(Vector2.ZERO, SCREEN)
	var both := sky_rect.merge(fill_rect) if sky_rect.has_area() and fill_rect.has_area() else Rect2()
	check("%s: Background covers the whole %dx%d screen" % [id, SCREEN.x, SCREEN.y],
		sky_rect.has_area() and fill_rect.has_area() and both.encloses(covered) and sky_rect.end.y >= fill_rect.position.y
		and sky_rect.position.x <= 0 and sky_rect.end.x >= SCREEN.x and fill_rect.position.x <= 0 and fill_rect.end.x >= SCREEN.x)
	return [sky_rect, fill_rect]


func _check_map(id: String, path: String) -> void:
	var cfg: Dictionary = MAPS[id]
	var packed := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	check("%s: %s loads" % [id, path], packed != null)
	if packed == null:
		return
	var scene := packed.instantiate()
	var old_nodes := scene.find_children("*", "TileMap", true, false)
	check("%s: no old TileMap node is left (deprecated since Godot 4.3; %d found)" % [id, old_nodes.size()], old_nodes.is_empty())
	var holder := scene.get_node_or_null("TileMap") as Node2D
	var layers: Array[TileMapLayer] = []
	if holder:
		for c in holder.get_children():
			if c is TileMapLayer:
				layers.append(c)
	check("%s: has a node \"TileMap\" holding TileMapLayer nodes (%d)" % [id, layers.size()], not layers.is_empty())
	if layers.is_empty() or layers[0].tile_set == null:
		check("%s: the first layer has a TileSet" % id, false)
		scene.free()
		return
	var main := layers[0]
	var ts := main.tile_set
	var bg_rects := _check_background(id, scene)

	check("%s: the first layer is \"Main\" (the one Water reads)" % id, main.name == "Main")
	check("%s: the second layer is \"Back\", drawn behind (z < 0)" % id,
		layers.size() > 1 and layers[1].name == "Back" and layers[1].z_index < 0)
	var water_node := scene.get_node_or_null("Water")
	check("%s: Water reads the Main layer" % id, water_node != null and water_node.get("main_layer") == main)
	var same_set := true
	var in_place := holder.position == Vector2.ZERO and holder.scale == Vector2.ONE and holder.rotation == 0.0
	for layer in layers:
		same_set = same_set and layer.tile_set == ts
		in_place = in_place and layer.position == Vector2.ZERO and layer.scale == Vector2.ONE and layer.rotation == 0.0 \
			and layer.enabled and layer.visible
	check("%s: every layer uses the same TileSet" % id, same_set)
	check("%s: TileMap and its layers are at (0, 0), not scaled, shown (a 16 px cell = 16 screen pixels)" % id, in_place)

	var bad := 0
	for layer in layers:
		for cell in layer.get_used_cells():
			var sid := layer.get_cell_source_id(cell)
			var src: TileSetAtlasSource = null
			if ts.has_source(sid):
				src = ts.get_source(sid) as TileSetAtlasSource
			var atlas := layer.get_cell_atlas_coords(cell)
			var alt := layer.get_cell_alternative_tile(cell) & ~(FLIP_H | FLIP_V | TRANSPOSE)
			if src == null or not src.has_tile(atlas) or not src.has_alternative_tile(atlas, alt):
				bad += 1
	check("%s: no tile points at a missing atlas tile (%d bad)" % [id, bad], bad == 0)

	# Every screen pixel: an opaque pixel of some tile layer, or (above the water only) the Background.
	var water_top := (int(cfg["surface"]) + 1) * 16
	var sky_rect: Rect2 = bg_rects[0]
	var fill_rect: Rect2 = bg_rects[1]
	var empty := 0
	var sky_in_water := 0
	var first := Vector2i(-1, -1)
	var first_water := Vector2i(-1, -1)
	for cy in ROWS:
		for cx in COLS:
			var cell := Vector2i(cx, cy)
			var tiles: Array[PackedByteArray] = []
			for layer in layers:
				var sid := layer.get_cell_source_id(cell)
				if sid >= 0 and ts.has_source(sid):
					tiles.append(_mask(ts, sid, layer.get_cell_atlas_coords(cell), layer.get_cell_alternative_tile(cell)))
			for py in 16:
				var y := cy * 16 + py
				if y >= SCREEN.y:
					break
				for px in 16:
					var covered := false
					for m in tiles:
						if m[py * 16 + px] == 1:
							covered = true
							break
					if covered:
						continue
					var p := Vector2(cx * 16 + px + 0.5, y + 0.5)
					if y >= water_top:
						sky_in_water += 1
						if first_water.x < 0:
							first_water = Vector2i(p)
					if not (sky_rect.has_point(p) or fill_rect.has_point(p)):
						empty += 1
						if first.x < 0:
							first = Vector2i(p)
	check("%s: no empty pixel on the 1152x648 screen (%d empty, first at %s)" % [id, empty, first], empty == 0)
	check("%s: under the water (y >= %d) every pixel is a tile pixel (%d not, first at %s)" % [id, water_top, sky_in_water, first_water], sky_in_water == 0)

	for pic: Array in cfg["pictures"]:
		var sid: int = pic[0]
		var off: Vector2i = pic[1]
		var area: Rect2i = pic[2]
		var src: TileSetAtlasSource = null
		if ts.has_source(sid):
			src = ts.get_source(sid) as TileSetAtlasSource
		if src == null:
			check("%s: picture source %d exists" % [id, sid], false)
			continue
		if not area.has_area():
			area = Rect2i(Vector2i.ZERO, src.get_atlas_grid_size())
		var img := _image(src.texture)
		var gaps := 0
		for ay in range(area.position.y, area.end.y):
			for ax in range(area.position.x, area.end.x):
				var a := Vector2i(ax, ay)
				if not src.has_tile(a) or not _has_pixels(img, a):
					continue
				if main.get_cell_source_id(a + off) != sid or main.get_cell_atlas_coords(a + off) != a:
					gaps += 1
		check("%s: %s at %s is complete (%d tiles missing)" % [id, src.texture.resource_path.get_file(), off, gaps], gaps == 0)

	var water: int = cfg["water"]
	var not_flipped := 0
	var bottom := 0
	for x in COLS:
		var c := Vector2i(x, BOTTOM_ROW)
		if main.get_cell_source_id(c) == water:
			bottom += 1
			if not (main.get_cell_alternative_tile(c) & FLIP_V):
				not_flipped += 1
	check("%s: bottom row %d sand is flipped, only plain sand shows (%d of %d not)" % [id, BOTTOM_ROW, not_flipped, bottom], bottom > 0 and not_flipped == 0)
	scene.free()


func _initialize() -> void:
	var paths := {}
	for id: String in MAPS:
		paths[id] = "res://Maps/%s.tscn" % id
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		if kv.size() == 2 and MAPS.has(kv[0]):
			paths[kv[0]] = kv[1]
	for id: String in MAPS:
		_check_map(id, paths[id])
	print("RESULT: %d failed" % fails)
	quit(1 if fails > 0 else 0)
