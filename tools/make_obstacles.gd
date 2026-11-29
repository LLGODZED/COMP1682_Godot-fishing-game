extends SceneTree

# Makes the 3 obstacle pictures (2026-11-24) from the owner's item sheet
# "3 Objects/Catch/Gemini_Generated_Image_2wdwmq2wdwmq2wdw.png" (uid://e20u2kmqm6rj; 8 items in
# boxes on a dark navy background: boot, shoe, can, bottle, tire, net, anchor, crate):
#   3 Objects/Obstacles/boot.png, shoe.png, tire.png
# For each item: cut its box, make the navy background see-through (only the background joined
# to the outside, so the dark inside of the boot and the shoe stays; the tire also loses the
# background in its hole), and shrink it to pixel art about the size of a fish icon (fish are
# 16x16, the obstacles 15-16 px on their longest side since 2026-11-24 evening - the owner asked
# for smaller ones; before that 20-22 px; both are drawn at 2x in the game). Each new pixel takes the most
# common colour of the sheet pixels it covers (so the colours stay clean, no blur), and is
# see-through when less than half of them belong to the item; single loose pixels are dropped.
# The sheet itself is never changed.
# Usage: Godot --headless --path <project> --script res://tools/make_obstacles.gd
# then:  Godot --headless --path <project> --import
const SHEET := "res://3 Objects/Catch/Gemini_Generated_Image_2wdwmq2wdwmq2wdw.png"
const OUT_DIR := "res://3 Objects/Obstacles"
# name -> [inner part of its box on the sheet (x, y, w, h), size of the longest side in pixels,
#          true = also clear the background inside holes (the tire)]
const ITEMS := {
	"boot": [Rect2i(104, 630, 288, 286), 15, false],
	"shoe": [Rect2i(428, 630, 288, 286), 16, false],
	"tire": [Rect2i(1396, 630, 284, 286), 15, true],
}


# 1 for every background pixel joined to the edge of the part (flood fill), or every background
# pixel at all when `holes` is on.
func background_mask(part: Image, holes: bool) -> PackedByteArray:
	var w := part.get_width()
	var h := part.get_height()
	var bg := PackedByteArray()
	bg.resize(w * h)
	if holes:
		for y in h:
			for x in w:
				bg[y * w + x] = 1 if is_background(part.get_pixel(x, y)) else 0
		return bg
	var todo: Array[Vector2i] = []
	for x in w:
		todo.append(Vector2i(x, 0))
		todo.append(Vector2i(x, h - 1))
	for y in h:
		todo.append(Vector2i(0, y))
		todo.append(Vector2i(w - 1, y))
	while not todo.is_empty():
		var p: Vector2i = todo.pop_back()
		if p.x < 0 or p.y < 0 or p.x >= w or p.y >= h or bg[p.y * w + p.x] == 1:
			continue
		if not is_background(part.get_pixel(p.x, p.y)):
			continue
		bg[p.y * w + p.x] = 1
		todo.append(p + Vector2i.LEFT)
		todo.append(p + Vector2i.RIGHT)
		todo.append(p + Vector2i.UP)
		todo.append(p + Vector2i.DOWN)
	return bg


# The sheet's navy background (about 20, 22, 37, darker towards the box edges).
func is_background(c: Color) -> bool:
	var r := c.r8
	var g := c.g8
	var b := c.b8
	return r < 34 and g < 36 and b < 56 and b - r > 8


func _initialize() -> void:
	var sheet := Image.load_from_file(ProjectSettings.globalize_path(SHEET))
	if sheet == null:
		push_error("cannot read " + SHEET)
		quit(1)
		return
	sheet.convert(Image.FORMAT_RGBA8)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	for item in ITEMS:
		var box: Rect2i = ITEMS[item][0]
		var longest: int = ITEMS[item][1]
		var part := sheet.get_region(box)
		var bg := background_mask(part, ITEMS[item][2])
		# The item's pixels and their bounding box.
		var keep := PackedByteArray()
		keep.resize(part.get_width() * part.get_height())
		var lo := Vector2i(part.get_width(), part.get_height())
		var hi := Vector2i(-1, -1)
		for y in part.get_height():
			for x in part.get_width():
				if bg[y * part.get_width() + x] == 0:
					keep[y * part.get_width() + x] = 1
					lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
					hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
		var bw := hi.x - lo.x + 1
		var bh := hi.y - lo.y + 1
		var cell := float(maxi(bw, bh)) / float(longest)   # sheet pixels per new pixel
		var ow := ceili(bw / cell)
		var oh := ceili(bh / cell)
		var out := Image.create(ow, oh, false, Image.FORMAT_RGBA8)
		out.fill(Color(0, 0, 0, 0))
		for oy in oh:
			for ox in ow:
				var x0 := lo.x + int(ox * cell)
				var y0 := lo.y + int(oy * cell)
				var x1 := mini(lo.x + int((ox + 1) * cell), hi.x + 1)
				var y1 := mini(lo.y + int((oy + 1) * cell), hi.y + 1)
				var total := 0
				var votes := {}   # colour bucket -> [count, r sum, g sum, b sum]
				for y in range(y0, y1):
					for x in range(x0, x1):
						total += 1
						if keep[y * part.get_width() + x] == 0:
							continue
						var c := part.get_pixel(x, y)
						var bucket := (c.r8 >> 4) << 8 | (c.g8 >> 4) << 4 | (c.b8 >> 4)
						var v: Array = votes.get(bucket, [0, 0, 0, 0])
						v[0] += 1
						v[1] += c.r8
						v[2] += c.g8
						v[3] += c.b8
						votes[bucket] = v
				var kept := 0
				var best: Array = []
				for v in votes.values():
					kept += v[0]
					if best.is_empty() or v[0] > best[0]:
						best = v
				if total == 0 or kept * 2 < total:
					continue
				out.set_pixel(ox, oy, Color8(best[1] / best[0], best[2] / best[0], best[3] / best[0], 255))
		# Drop loose pixels (no item pixel left, right, above or below): specks under the drips.
		var loose := []
		for oy in oh:
			for ox in ow:
				if out.get_pixel(ox, oy).a == 0.0:
					continue
				var friends := 0
				for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var q: Vector2i = Vector2i(ox, oy) + d
					if q.x >= 0 and q.y >= 0 and q.x < ow and q.y < oh and out.get_pixel(q.x, q.y).a > 0.0:
						friends += 1
				if friends == 0:
					loose.append(Vector2i(ox, oy))
		for q in loose:
			out.set_pixel(q.x, q.y, Color(0, 0, 0, 0))
		var path := OUT_DIR.path_join(item + ".png")
		out.save_png(ProjectSettings.globalize_path(path))
		print("saved %s  %dx%d  (item %dx%d on the sheet, %.1f sheet px per pixel)" % [path, ow, oh, bw, bh, cell])
	quit()
