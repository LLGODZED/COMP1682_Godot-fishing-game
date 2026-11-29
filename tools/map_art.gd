extends SceneTree

# Brings a map's art up to the same standard (edits the .tscn text; the rest of the file stays as it is):
#  - "Background": an instance of BackgroundmapN.tscn as the FIRST child of the root (the sky, drawn
#    behind everything at z_index -10)
#  - the tiles are in TileMapLayer nodes under the node "TileMap" (since 2026-11-24; before, one
#    TileMap node with layers): "Main" keeps the tiles the owner painted (Fish/water.gd reads it),
#    except stray water tiles in the open water that break their row's pattern (bits of wave crest
#    under the water, seams in the wave band): they get the tile their row uses at that column
#  - tiles missing from a multi-tile picture are added to Main (the water tile there moves to Back)
#  - a bottom row 40 is added to Main (the window is 648 px tall, the tiles ended at y 640):
#    rock under rock, everywhere else sand flipped upside down (only its plain lower half shows)
#  - "Back" (z_index -1, made if missing, right after Main): the right water tile behind every
#    see-through tile under the water surface, copied from the nearest water tile in the same row
#    (so the map's own pattern goes on)
#  - sources in "remove_sources" are taken out of the TileSet, with all their tiles (every layer)
# It only adds what is missing, so running it again changes nothing.
#
# Run:  Godot.exe --headless --path <project> --script res://tools/map_art.gd -- res://Maps/Map2.tscn [<out file>] [<in file>]
#   <in file> = read a copy of that map instead (to try the tool; the map's settings are used).
# Then load the map in Godot and run tests/test_map.gd.

const FLIP_V := 8192      # TileSetAtlasSource.TRANSFORM_FLIP_V, stored in the alternative id
const MAP_W := 72         # cells across the 1152 px screen
const BOTTOM_ROW := 40    # the 648 px window shows the top half of row 40

# water / rock = tile source ids of the water picture (Middle.png) and the rocks (Tile.png).
# surface_row = the row of the water-surface tiles. pictures = [source, offset, atlas area] that
# must be complete (Map2: the whole sunken ship, 3_wreck.png rows 0..17 — that picture is 3.png
# without its sand dunes, made by tools/make_ship2.gd).
# row_rows = first..last row where a water tile from another atlas row is a stray one;
# phase_rows = first..last row (the wave band) where the column must follow the row too.
const MAPS := {
	"res://Maps/Map1.tscn": {"background": "res://Maps/Backgroundmap1.tscn", "remove_sources": [12]},
	"res://Maps/Map2.tscn": {"background": "res://Maps/Backgroundmap2.tscn", "fill": true, "water": 1,
		"rock": 2, "surface_row": 23, "pictures": [[5, Vector2i(17, 22), Rect2i(0, 0, 36, 18)]],
		"row_rows": Vector2i(24, 35), "phase_rows": Vector2i(23, 25)},
	"res://Maps/Map3.tscn": {"background": "res://Maps/Backgroundmap3.tscn", "fill": true, "water": 0,
		"rock": 5, "surface_row": 24, "pictures": [],
		"row_rows": Vector2i(25, 35), "phase_rows": Vector2i(24, 26)},
}

var ts: TileSet
var ts_id := ""          # the TileSet's SubResource id in the .tscn text
var layer_names: Array[String] = []   # the TileMapLayer nodes under "TileMap", in order
var images := {}   # source id -> Image of its atlas texture


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not MAPS.has(args[0]):
		printerr("usage: -- <one of %s> [<out file>] [<in file>]" % [MAPS.keys()])
		quit(1)
		return
	var path: String = args[0]
	var out_path: String = args[1] if args.size() > 1 else path
	var in_path: String = args[2] if args.size() > 2 else path
	var cfg: Dictionary = MAPS[path]
	var text := FileAccess.get_file_as_string(in_path)
	var scene: Node = (ResourceLoader.load(in_path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
	var main := scene.get_node_or_null("TileMap/Main") as TileMapLayer
	if main == null or main.tile_set == null or _block(text, "Main").x < 0:
		printerr("%s has no TileMapLayer \"TileMap/Main\" with a TileSet" % in_path)
		scene.free()
		quit(1)
		return
	ts = main.tile_set
	for c in scene.get_node("TileMap").get_children():
		if c is TileMapLayer:
			layer_names.append(String(c.name))
	var b := _block(text, "Main")
	var key := "tile_set = SubResource(\""
	var at := text.find(key, b.x)
	if at >= 0 and at < b.y:
		ts_id = text.substr(at + key.length(), text.find("\"", at + key.length()) - at - key.length())

	text = _add_background(text, cfg["background"])
	for sid: int in cfg.get("remove_sources", []):
		text = _remove_source(text, sid)
	if cfg.get("fill", false):
		text = _fill(text, cfg)

	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	print("written ", out_path)
	scene.free()
	quit()


# ---------------------------------------------------------------- background

func _add_background(text: String, bg_path: String) -> String:
	if text.find('[node name="Background" parent="."') >= 0:
		print("Background: already there")
		return text
	var uid := ResourceLoader.get_resource_uid(bg_path)
	var uid_part := ' uid="%s"' % ResourceUID.id_to_text(uid) if uid != ResourceUID.INVALID_ID else ""
	var ext_id := "%d_bg" % (text.count("[ext_resource ") + 1)
	var ext_line := '[ext_resource type="PackedScene"%s path="%s" id="%s"]' % [uid_part, bg_path, ext_id]
	var eol := text.find("\n", text.rfind("[ext_resource "))
	text = text.substr(0, eol + 1) + ext_line + "\n" + text.substr(eol + 1)
	# The root node's block ends at the first blank line after it: the first child goes there.
	var root_end := text.find("\n\n", text.find("[node ")) + 2
	var node_line := '[node name="Background" parent="." unique_id=%d instance=ExtResource("%s")]' % [randi_range(1, 2147483646), ext_id]
	print("Background: added ", bg_path)
	return text.substr(0, root_end) + node_line + "\n\n" + text.substr(root_end)


# ---------------------------------------------------------------- removing a source

func _remove_source(text: String, sid: int) -> String:
	var key := "sources/%d = SubResource(\"" % sid
	var at := text.find(key)
	if at < 0:
		print("source %d: already gone" % sid)
		return text
	var sub_id := text.substr(at + key.length(), text.find("\"", at + key.length()) - at - key.length())
	text = text.substr(0, at) + text.substr(text.find("\n", at) + 1)
	var head := '[sub_resource type="TileSetAtlasSource" id="%s"]' % sub_id
	var start := text.find(head)
	var end := text.find("\n\n", start) + 2
	var block := text.substr(start, end - start)
	text = text.substr(0, start) + text.substr(end)
	var tex_key := "texture = ExtResource(\""
	var t := block.find(tex_key)
	if t >= 0:
		var ext_id := block.substr(t + tex_key.length(), block.find("\"", t + tex_key.length()) - t - tex_key.length())
		if text.find("ExtResource(\"%s\")" % ext_id) < 0:
			var line := text.find('id="%s"]' % ext_id)
			var line_start := text.rfind("\n", line) + 1
			text = text.substr(0, line_start) + text.substr(text.find("\n", line) + 1)
	var removed := 0
	for layer_name in layer_names:
		var cells := _get_layer(text, layer_name)
		var kept := {}
		for c: Vector2i in cells:
			if cells[c][0] == sid:
				removed += 1
			else:
				kept[c] = cells[c]
		text = _put_layer(text, layer_name, kept)
	print("source %d: removed from the TileSet with its %d tiles" % [sid, removed])
	return text


# ---------------------------------------------------------------- filling holes

func _fill(text: String, cfg: Dictionary) -> String:
	var water: int = cfg["water"]
	var rock: int = cfg["rock"]
	var surface: int = cfg["surface_row"]
	var main := _get_layer(text, "Main")
	var back := _get_layer(text, "Back")
	var main_set := {}   # new or changed Main cells
	var back_add := {}   # new Back cells

	# 0. stray water tiles in the open water get their row's tile
	main_set.merge(_fix_water(main, water, cfg))
	var strays := main_set.keys()
	main.merge(main_set, true)

	# 1. missing tiles of multi-tile pictures
	var added: Array[Vector2i] = []
	for p: Array in cfg.get("pictures", []):
		var sid: int = p[0]
		var off: Vector2i = p[1]
		var area: Rect2i = p[2]
		var src := ts.get_source(sid) as TileSetAtlasSource
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				var a := Vector2i(x, y)
				if not src.has_tile(a) or _count_pixels(sid, a, true) == 0:
					continue
				var c := a + off
				if main.has(c) and main[c][0] == sid and main[c][1] == a:
					continue
				if main.has(c) and main[c][0] != water:
					print("  picture tile ", a, " not added: cell ", c, " holds ", main[c])
					continue
				if main.has(c) and not back.has(c):
					back_add[c] = main[c]
				main_set[c] = [sid, a, 0]
				added.append(c)

	# 2. bottom row: rock under rock (the rock columns repeat every 1 or 2 rows), sand elsewhere
	var all := main.duplicate()
	all.merge(main_set, true)
	for x in MAP_W:
		var c := Vector2i(x, BOTTOM_ROW)
		var up1 := Vector2i(x, BOTTOM_ROW - 1)
		var up2 := Vector2i(x, BOTTOM_ROW - 2)
		if all.has(c) or not all.has(up1) or all[up1][0] != rock:
			continue
		var from: Array = all[up2] if all.has(up2) and all[up2][0] == rock else all[up1]
		main_set[c] = [rock, from[1], 0]
	all.merge(main_set, true)
	for x in MAP_W:
		var c := Vector2i(x, BOTTOM_ROW)
		if all.has(c):
			continue
		var sand := _water_near(all, Vector2i(x, BOTTOM_ROW - 1), water, true)
		main_set[c] = [water, sand[1], FLIP_V]
	all.merge(main_set, true)

	# 3. water behind every see-through tile under the water surface
	for c: Vector2i in all:
		var tile: Array = all[c]
		if c.y < surface or tile[0] == water or back.has(c) or back_add.has(c):
			continue
		if _count_pixels(tile[0], tile[1], false) == 0:
			continue
		var w := _water_near(all, c, water, false)
		if w.is_empty():
			print("  no water in row ", c.y, " for cell ", c)
			continue
		back_add[c] = w

	print("Main: %d tiles added or changed" % main_set.size())
	print("      stray water tiles fixed: %s" % [_sorted(strays)])
	print("      picture tiles added: %s" % [_sorted(added)])
	print("      bottom row %d: %d tiles" % [BOTTOM_ROW, main_set.keys().filter(func(k: Vector2i) -> bool: return k.y == BOTTOM_ROW).size()])
	print("Back: %d water tiles added" % back_add.size())

	# text: Main (changed cells in their place, new ones at the end), Back (new ones at the end;
	# a new Back node right after Main if the map has none)
	var main_new := _get_layer(text, "Main")
	for c: Vector2i in main_new:
		if main_set.has(c):
			main_new[c] = main_set[c]
	for c: Vector2i in _sorted(main_set.keys()):
		if not main_new.has(c):
			main_new[c] = main_set[c]
	text = _put_layer(text, "Main", main_new)
	var back_new := _get_layer(text, "Back")
	for c: Vector2i in _sorted(back_add.keys()):
		back_new[c] = back_add[c]
	if _block(text, "Back").x >= 0:
		text = _put_layer(text, "Back", back_new)
	elif not back_new.is_empty():
		var at := _block(text, "Main").y
		var node := '[node name="Back" type="TileMapLayer" parent="TileMap" unique_id=%d]\nz_index = -1\ntile_map_data = PackedByteArray("%s")\ntile_set = SubResource("%s")\n\n' \
			% [randi_range(1, 2147483646), Marshalls.raw_to_base64(_encode(back_new)), ts_id]
		text = text.substr(0, at) + node + text.substr(at)
	return text


## Water tiles in the rows "row_rows" that use another atlas row than most of their row, and in the
## rows "phase_rows" also those whose column does not follow the row: cell -> the row's own tile.
func _fix_water(main: Dictionary, water: int, cfg: Dictionary) -> Dictionary:
	var out := {}
	var row_rows: Vector2i = cfg.get("row_rows", Vector2i(1, 0))
	var phase_rows: Vector2i = cfg.get("phase_rows", Vector2i(1, 0))
	var cols := (ts.get_source(water) as TileSetAtlasSource).get_atlas_grid_size().x
	for y in range(mini(row_rows.x, phase_rows.x), maxi(row_rows.y, phase_rows.y) + 1):
		var rows := {}
		var phases := {}
		var cells: Array[Vector2i] = []
		for x in MAP_W:
			var c := Vector2i(x, y)
			if main.has(c) and main[c][0] == water:
				var a: Vector2i = main[c][1]
				rows[a.y] = rows.get(a.y, 0) + 1
				phases[posmod(x - a.x, cols)] = phases.get(posmod(x - a.x, cols), 0) + 1
				cells.append(c)
		if cells.is_empty():
			continue
		var best_row: int = _most(rows)
		var best_phase: int = _most(phases)
		if rows[best_row] * 10 < cells.size() * 6:
			continue   # no clear pattern in this row: leave it as it is
		for c in cells:
			var a: Vector2i = main[c][1]
			var want := a
			if c.y >= row_rows.x and c.y <= row_rows.y and a.y != best_row:
				want = Vector2i(posmod(c.x - best_phase, cols), best_row)
			elif c.y >= phase_rows.x and c.y <= phase_rows.y and posmod(c.x - a.x, cols) != best_phase:
				want = Vector2i(posmod(c.x - best_phase, cols), a.y)
			if want != a:
				out[c] = [water, want, main[c][2]]
	return out


func _most(counts: Dictionary) -> int:
	var best: int = counts.keys()[0]
	for k: int in counts:
		if counts[k] > counts[best]:
			best = k
	return best


## The water tile that belongs at cell c: the nearest water tile in the same row, with its column
## moved on by the distance (the water picture repeats every 9 columns). [] if the row has none.
func _water_near(all: Dictionary, c: Vector2i, water: int, include_self: bool) -> Array:
	var cols := (ts.get_source(water) as TileSetAtlasSource).get_atlas_grid_size().x
	for k in range(0 if include_self else 1, MAP_W):
		for dir: int in [-1, 1]:
			var n := c + Vector2i(dir * k, 0)
			if all.has(n) and all[n][0] == water:
				var a: Vector2i = all[n][1]
				return [water, Vector2i(posmod(a.x - dir * k, cols), a.y), all[n][2]]
	return []


## Pixels of an atlas tile that are opaque (opaque = true) or see-through (opaque = false).
func _count_pixels(sid: int, a: Vector2i, opaque: bool) -> int:
	if not images.has(sid):
		var img := (ts.get_source(sid) as TileSetAtlasSource).texture.get_image()
		if img.is_compressed():
			img.decompress()
		images[sid] = img
	var image: Image = images[sid]
	var n := 0
	for y in 16:
		for x in 16:
			var px := Vector2i(a.x * 16 + x, a.y * 16 + y)
			var alpha := image.get_pixelv(px).a if px.x < image.get_width() and px.y < image.get_height() else 0.0
			if (alpha >= 0.99) == opaque:
				n += 1
	return n


func _sorted(keys: Array) -> Array:
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	return keys


# ---------------------------------------------------------------- tile_map_data text
# A TileMapLayer node's tiles in the .tscn: tile_map_data = PackedByteArray("<base64>") = 2 bytes
# format (0), then 12 bytes per cell, each a little-endian 16-bit number: x, y, source id,
# atlas x, atlas y, alternative (flips included). Cells stay in the file's order.

## Start and end (the next "[node"/"[connection" line, or the end) of the node block of
## TileMap/<layer_name> in the text, or (-1, -1).
func _block(text: String, layer_name: String) -> Vector2i:
	var start := text.find('[node name="%s" type="TileMapLayer" parent="TileMap"' % layer_name)
	if start < 0:
		return Vector2i(-1, -1)
	var end := text.length()
	for head: String in ["\n[node ", "\n[connection "]:
		var at := text.find(head, start)
		if at >= 0:
			end = mini(end, at + 1)
	return Vector2i(start, end)


## Cells of the layer: cell -> [source id, atlas coords, alternative], in the file's order.
func _get_layer(text: String, layer_name: String) -> Dictionary:
	var cells := {}
	var b := _block(text, layer_name)
	var key := "tile_map_data = PackedByteArray(\""
	var at := text.find(key, b.x)
	if b.x < 0 or at < 0 or at >= b.y:
		return cells
	var data := Marshalls.base64_to_raw(text.substr(at + key.length(), text.find("\"", at + key.length()) - at - key.length()))
	if data.size() < 2 or data.decode_u16(0) != 0:
		push_error("%s: unknown tile_map_data format" % layer_name)
		return cells
	for i in range(2, data.size() - 11, 12):
		cells[Vector2i(data.decode_s16(i), data.decode_s16(i + 2))] = [data.decode_u16(i + 4),
			Vector2i(data.decode_u16(i + 6), data.decode_u16(i + 8)), data.decode_u16(i + 10)]
	return cells


func _encode(cells: Dictionary) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(2 + cells.size() * 12)
	data.encode_u16(0, 0)
	var i := 2
	for c: Vector2i in cells:
		var t: Array = cells[c]
		data.encode_s16(i, c.x)
		data.encode_s16(i + 2, c.y)
		data.encode_u16(i + 4, t[0])
		data.encode_u16(i + 6, t[1].x)
		data.encode_u16(i + 8, t[1].y)
		data.encode_u16(i + 10, t[2])
		i += 12
	return data


## Writes the cells into the layer's tile_map_data line (only if they changed).
func _put_layer(text: String, layer_name: String, cells: Dictionary) -> String:
	var b := _block(text, layer_name)
	if b.x < 0:
		return text
	var old := _get_layer(text, layer_name)
	if old == cells and old.keys() == cells.keys():
		return text
	var line := "tile_map_data = PackedByteArray(\"%s\")\n" % Marshalls.raw_to_base64(_encode(cells))
	var key := "tile_map_data = PackedByteArray(\""
	var at := text.find(key, b.x)
	if at >= 0 and at < b.y:
		return text.substr(0, at) + line + text.substr(text.find("\n", at) + 1)
	var eol := text.find("\n", b.x) + 1   # no tiles yet: the line goes right under the node line
	return text.substr(0, eol) + line + text.substr(eol)
