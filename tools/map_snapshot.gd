extends SceneTree

# Saves how the 3 maps' tiles look and where their ground is, to compare the maps before and after
# a change of the map files (made for the TileMap -> TileMapLayer change, 2026-11-24). For each map:
#   <folder>/MapN.png        the screen with only the Background and the tiles drawn (1152x648)
#   <folder>/MapN_water.txt  Water's left_x, right_x, surface_y and floor_y of every pixel column
# Everything else of the map (player, fish, obstacles, HUD, music, save) is removed before the map
# is added, so nothing runs and nothing is saved.
# Run it with a window (it reads the drawn screen), not --headless, and an existing folder:
#   Godot.exe --fixed-fps 60 --path <project> --script res://tools/map_snapshot.gd -- <folder>
# Then compare two folders file by file (same pixels = the same PNG file).

const MAPS := ["res://Maps/Map1.tscn", "res://Maps/Map2.tscn", "res://Maps/Map3.tscn"]
const KEEP := ["Background", "TileMap", "Water"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not DirAccess.dir_exists_absolute(args[0]):
		printerr("usage: -- <existing folder>")
		quit(1)
		return
	_run(args[0])


func _run(folder: String) -> void:
	for path: String in MAPS:
		var scene := (ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
		for c in scene.get_children():
			if not String(c.name) in KEEP:
				scene.remove_child(c)
				c.free()
		root.add_child(scene)
		for i in 10:
			await process_frame
		await RenderingServer.frame_post_draw
		var map_name := path.get_file().get_basename()
		var img := root.get_texture().get_image()
		img.save_png(folder.path_join(map_name + ".png"))
		var water: Node = scene.get_node("Water")
		var lines := PackedStringArray()
		lines.append("left_x %s" % water.left_x)
		lines.append("right_x %s" % water.right_x)
		lines.append("surface_y %s" % water.surface_y)
		var x: float = water.left_x
		while x < water.right_x:
			lines.append("%d %s" % [int(x), water.floor_y(x)])
			x += 1.0
		var f := FileAccess.open(folder.path_join(map_name + "_water.txt"), FileAccess.WRITE)
		f.store_string("\n".join(lines) + "\n")
		f.close()
		print("%s: %dx%d picture, ground of %d columns (x %s..%s)" % [map_name, img.get_width(), img.get_height(), lines.size() - 3, water.left_x, water.right_x])
		root.remove_child(scene)
		scene.free()
		await process_frame
	quit()
