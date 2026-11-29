extends SceneTree

# Loads every .gd and .tscn in the project (debug build => GDScript warnings are printed),
# and instantiates every scene once, to surface load/instantiate errors.
func _walk(dir: String, out: Array) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	d.list_dir_begin()
	var n := d.get_next()
	while n != "":
		if n.begins_with("."):
			n = d.get_next()
			continue
		var p := dir.path_join(n)
		if d.current_is_dir():
			_walk(p, out)
		elif n.ends_with(".gd") or n.ends_with(".tscn"):
			out.append(p)
		n = d.get_next()

func _initialize() -> void:
	var files := []
	_walk("res://", files)
	for f in files:
		print("--- loading ", f)
		var r = load(f)
		if r == null:
			printerr("LOAD FAILED: ", f)
		elif r is PackedScene:
			var inst = r.instantiate()
			if inst == null:
				printerr("INSTANTIATE FAILED: ", f)
			else:
				inst.free()
	print("checked ", files.size(), " files")
	quit()
