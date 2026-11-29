extends SceneTree

# Makes the two pictures for Map 2's sunken ship (tile source 5 and 6 of Map2.tscn):
#
# 1. "1 Fisherman/background 4/3_wreck.png": a copy of 3.png without its orange sand dunes.
#    - the dune colours and the loose seaweed in the dunes are made see-through;
#    - sand that lay ON the hull is painted over with the hull's own colours;
#    - where the hull goes down into the sand, it is continued down to the sea floor of the map,
#      so no water shows under it (the front sand covers the join).
# 2. "1 Fisherman/background 2/Ocean View Files/Layers/Day/Middle_front.png": Day/Middle.png
#    with only the sea floor's sand, corals and bright weeds left (the water and the dark
#    background weeds see-through). Map2 draws its rows 12..14 in front of the ship's bottom
#    (tile layer TileMap/Front) so the ship sits IN the sand with plants in front of it.
#
# Run:  Godot.exe --headless --path <project> --script <project>/tools/make_ship2.gd
# Then: Godot.exe --headless --path <project> --import

const SRC := "res://1 Fisherman/background 4/3.png"
const DST := "res://1 Fisherman/background 4/3_wreck.png"
const MIDDLE := "res://1 Fisherman/background 2/Ocean View Files/Layers/Day/Middle.png"
const MIDDLE_FRONT := "res://1 Fisherman/background 2/Ocean View Files/Layers/Day/Middle_front.png"

const SAND := ["ab743c", "d9a066", "c88b4d", "e9b37b"]   # 3.png's dune colours
const HULL_TOP := 150       # 3.png y where the mossy hull starts (the rusty deck is above)
const FLOOR_Y := 260        # 3.png y of Map2's sand line (map y 612; the picture is placed 352 lower)
const DEEPEST := 271        # the hull may be continued down to here (end of 3.png row 16)
const CLONE_UP := 37        # holes copy the hull texture this many pixels higher up
const FRONT_FIRST_ROW := 12 # Middle_front: rows 12..14 (the sea floor) are kept
const MIDDLE_SEE_THROUGH := ["1040a0", "006984"]   # Middle.png water and dark background weeds


func _initialize() -> void:
	var errors := 0
	errors += _make_ship()
	errors += _make_middle_front()
	quit(errors)


func _rgb(c: Color) -> String:
	return c.to_html(false)


func _make_ship() -> int:
	var img := Image.load_from_file(ProjectSettings.globalize_path(SRC))
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var sand := {}
	for s in SAND:
		sand[s] = true
	# solid: opaque and (above the hull) anything, (in the hull part) not dune sand
	var solid := PackedByteArray()
	solid.resize(w * h)
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			solid[y * w + x] = 1 if c.a > 0.5 and not (y >= HULL_TOP and sand.has(_rgb(c))) else 0
	# the ship = the biggest connected group of solid pixels; the rest is loose dune seaweed
	var ship := _biggest_group(solid, w, h)
	# per column: lowest ship pixel in the hull part, and how far down the hull is continued
	var bottom := PackedInt32Array()
	bottom.resize(w)
	var target := PackedInt32Array()
	target.resize(w)
	for x in w:
		bottom[x] = -1
		for y in range(h - 1, HULL_TOP - 1, -1):
			if ship[y * w + x] == 1:
				bottom[x] = y
				break
		target[x] = bottom[x]
		if bottom[x] >= 0 and FLOOR_Y - bottom[x] < 40:
			target[x] = DEEPEST   # the hull goes into the sand here: continue it to the floor
	# The two ends of the hull curve up: the continued bottom may only go down one pixel per
	# pixel sideways (45 degrees) from the ends, so the hull gets a sloped keel, not a wall.
	for pass_i in 2:
		var xs := range(w) if pass_i == 0 else range(w - 1, -1, -1)
		var prev := -1
		for x in xs:
			if bottom[x] < 0:
				prev = -1
				continue
			var limit := bottom[x] if prev < 0 else prev + 1
			target[x] = maxi(bottom[x], mini(target[x], limit))
			prev = target[x]
	for x in w:
		if bottom[x] >= 0:
			target[x] = clampi(target[x], bottom[x], maxi(bottom[x], DEEPEST))
	# new picture: ship pixels stay; holes in the hull (where sand or seaweed lay on it, and the
	# continuation down to the floor) are filled with the hull's colours; everything else clear
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var known := PackedByteArray()
	known.resize(w * h)
	var todo: Array[Vector2i] = []
	for y in h:
		for x in w:
			var i := y * w + x
			var c := img.get_pixel(x, y)
			if y < HULL_TOP:
				out.set_pixel(x, y, c)          # deck, cabin, mast: unchanged
				known[i] = 1 if c.a > 0.5 else 0
			elif ship[i] == 1:
				out.set_pixel(x, y, c)
				known[i] = 1
			elif bottom[x] >= 0 and y <= target[x] and (c.a > 0.5 or y > bottom[x]):
				todo.append(Vector2i(x, y))     # sand/seaweed on the hull, or below it to the floor
			else:
				out.set_pixel(x, y, Color(0, 0, 0, 0))
	# fill the holes with the hull's own moss texture: copy the hull pixel CLONE_UP (or 2x, 3x)
	# pixels higher in the same column; what is left gets the most common neighbour colour
	var filled := 0
	var rest: Array[Vector2i] = []
	for p in todo:
		var got := false
		for k in range(1, 5):
			var q := Vector2i(p.x, p.y - CLONE_UP * k)
			if q.y >= HULL_TOP and ship[q.y * w + q.x] == 1:
				out.set_pixel(p.x, p.y, img.get_pixel(q.x, q.y))
				got = true
				break
		if got:
			filled += 1
		else:
			rest.append(p)
	for p in todo:
		if not rest.has(p):
			known[p.y * w + p.x] = 1
	todo = rest
	for round_i in 200:
		var next: Array[Vector2i] = []
		var done: Array = []
		for p in todo:
			var votes := {}
			for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, -1), Vector2i(1, -1)]:
				var q: Vector2i = p + d
				if q.x < 0 or q.y < 0 or q.x >= w or q.y >= h or known[q.y * w + q.x] == 0:
					continue
				var key := out.get_pixel(q.x, q.y).to_rgba32()
				votes[key] = int(votes.get(key, 0)) + 1
			if votes.is_empty():
				next.append(p)
				continue
			var best := 0
			var best_n := -1
			for k in votes:
				if votes[k] > best_n:
					best = k
					best_n = votes[k]
			done.append([p, Color.hex(best)])
		for e in done:
			var p: Vector2i = e[0]
			out.set_pixel(p.x, p.y, e[1])
			known[p.y * w + p.x] = 1
			filled += 1
		todo = next
		if todo.is_empty() or done.is_empty():
			break
	for p in todo:
		out.set_pixel(p.x, p.y, Color(0, 0, 0, 0))
	var err := out.save_png(ProjectSettings.globalize_path(DST))
	print("3_wreck.png: %d hull pixels filled, %d left clear, save error %d" % [filled, todo.size(), err])
	return int(err != OK)


# 1 for the pixels of the biggest 8-connected group of `solid` pixels.
func _biggest_group(solid: PackedByteArray, w: int, h: int) -> PackedByteArray:
	var label := PackedInt32Array()
	label.resize(w * h)
	var sizes := [0]
	var next_label := 1
	for start in w * h:
		if solid[start] == 0 or label[start] != 0:
			continue
		var stack: Array[int] = [start]
		label[start] = next_label
		var n := 0
		while not stack.is_empty():
			var i: int = stack.pop_back()
			n += 1
			var x := i % w
			var y := floori(i / float(w))
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					var nx: int = x + dx
					var ny: int = y + dy
					if nx < 0 or ny < 0 or nx >= w or ny >= h:
						continue
					var j: int = ny * w + nx
					if solid[j] == 1 and label[j] == 0:
						label[j] = next_label
						stack.append(j)
		sizes.append(n)
		next_label += 1
	var biggest := 1
	for l in range(1, sizes.size()):
		if sizes[l] > sizes[biggest]:
			biggest = l
	var out := PackedByteArray()
	out.resize(w * h)
	for i in w * h:
		out[i] = 1 if label[i] == biggest else 0
	return out


func _make_middle_front() -> int:
	var img := Image.load_from_file(ProjectSettings.globalize_path(MIDDLE))
	img.convert(Image.FORMAT_RGBA8)
	var clear := {}
	for s in MIDDLE_SEE_THROUGH:
		clear[s] = true
	for y in img.get_height():
		for x in img.get_width():
			if y < FRONT_FIRST_ROW * 16 or clear.has(_rgb(img.get_pixel(x, y))):
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	var err := img.save_png(ProjectSettings.globalize_path(MIDDLE_FRONT))
	print("Middle_front.png: save error %d" % err)
	return int(err != OK)
