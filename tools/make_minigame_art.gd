extends SceneTree

# Draws the pictures of the Fishing action (the mini-game) in "Fishing action/" (since 2026-11-26:
# they replace pictures that looked cut from another game, Stardew Valley, whose art may not be
# used). Same file names and places as before, in the game's own navy-and-gold look:
# - justbar.png (56x412): the bar: a navy frame with gold trim and rivets, water (light at the
#   top, dark at the bottom) with a few bubbles and sand at the bottom. The water is x 14..41,
#   y 9..403 (centre 28, 206 = the sprite's centre): the green bar (28x160, centre x 28) moves in
#   it, between y 9 and 412 - 9, on whole pixels when it rests at the top or the bottom.
# - greenbar.png (28x160): the green catch bar (the scene shows it 75 % opaque; its collision
#   shape in "Fishing action.tscn" has the same size).
# - progress.png / emptypreogress.png (22x412): the catch meter full / empty, same frame, so the
#   meter fills from the bottom without a seam; as tall as the bar, side by side with it.
# - fish.png (28x28): an orange fish facing left, drawn on a 14x14 grid, each pixel 2x2.
# Every pixel is set by this script (nothing is read), so re-running gives the same files.
# Then run Godot once with --headless --import (the files keep their uids).
# Usage: Godot --headless --path <project> --script res://tools/make_minigame_art.gd

const DIR := "res://Fishing action/"

const CLEAR := Color(0, 0, 0, 0)
const NAVY_DARK := Color8(8, 14, 28)
const NAVY := Color8(20, 35, 64)          # the colour of the game's panels
const NAVY_LIGHT := Color8(38, 60, 100)
const GOLD := Color8(200, 151, 90)        # the panels' border colour
const GOLD_LIGHT := Color8(255, 215, 105)
const GOLD_DARK := Color8(122, 84, 42)
const WATER_TOP := Color8(118, 196, 232)
const WATER_BOTTOM := Color8(22, 70, 140)
const SAND := Color8(214, 178, 112)
const SAND_DARK := Color8(176, 140, 82)
const PEBBLE := Color8(120, 128, 140)

const BAR_SIZE := Vector2i(56, 412)
const WATER := Rect2i(14, 9, 28, 395)     # x 14..41, y 9..403
const METER_SIZE := Vector2i(22, 412)


func _initialize() -> void:
	_save(_bar(), "justbar.png")
	_save(_green_bar(), "greenbar.png")
	_save(_meter(false), "emptypreogress.png")
	_save(_meter(true), "progress.png")
	_save(_fish(), "fish.png")
	quit()


func _save(img: Image, file: String) -> void:
	var err := img.save_png(ProjectSettings.globalize_path(DIR + file))
	print("%s %dx%d %s" % [file, img.get_width(), img.get_height(), "saved" if err == OK else "ERROR %d" % err])


func _new(size: Vector2i) -> Image:
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	img.fill(CLEAR)
	return img


# A frame: 1 px dark outline, 2 px gold trim (light top-left, dark bottom-right), the rest
# `body`, and rounded corners (the outer corner pixels see-through).
func _frame(img: Image, body: Color) -> void:
	var w := img.get_width()
	var h := img.get_height()
	img.fill(body)
	for x in w:
		for y in h:
			var edge: int = mini(mini(x, y), mini(w - 1 - x, h - 1 - y))
			if edge == 0:
				img.set_pixel(x, y, NAVY_DARK)
			elif edge <= 2:
				var light := (x <= 2 or y <= 2) and x < w - 3 and y < h - 3
				var dark := (x >= w - 3 or y >= h - 3) and x > 2 and y > 2
				img.set_pixel(x, y, GOLD_LIGHT if light and edge == 1 else (GOLD_DARK if dark and edge == 1 else GOLD))
	for c in [Vector2i(0, 0), Vector2i(w - 1, 0), Vector2i(0, h - 1), Vector2i(w - 1, h - 1)]:
		var sx: int = 1 if c.x == 0 else -1
		var sy: int = 1 if c.y == 0 else -1
		img.set_pixelv(c, CLEAR)
		img.set_pixel(c.x + sx, c.y, CLEAR)
		img.set_pixel(c.x, c.y + sy, CLEAR)
		img.set_pixel(c.x + sx, c.y + sy, NAVY_DARK)


func _bar() -> Image:
	var img := _new(BAR_SIZE)
	_frame(img, NAVY)
	# Gold trim around the water.
	var trim := WATER.grow(2)
	for x in range(trim.position.x, trim.end.x):
		for y in range(trim.position.y, trim.end.y):
			if not WATER.has_point(Vector2i(x, y)):
				var inner := WATER.grow(1).has_point(Vector2i(x, y))
				img.set_pixel(x, y, GOLD_DARK if inner else GOLD)
	# The water: light at the top, dark at the bottom, a lighter stripe on its left side.
	for y in range(WATER.position.y, WATER.end.y):
		var t := float(y - WATER.position.y) / float(WATER.size.y - 1)
		var c := WATER_TOP.lerp(WATER_BOTTOM, t)
		for x in range(WATER.position.x, WATER.end.x):
			var shade := c
			if x - WATER.position.x < 3:
				shade = c.lerp(Color.WHITE, 0.12)
			elif WATER.end.x - x <= 2:
				shade = c.darkened(0.12)
			img.set_pixel(x, y, shade)
	# Bubbles (small rings), always at the same places.
	for b in [Vector2i(20, 48), Vector2i(33, 92), Vector2i(23, 141), Vector2i(36, 196), Vector2i(19, 250),
			Vector2i(31, 297), Vector2i(24, 341), Vector2i(35, 370)]:
		for d in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
			var p: Vector2i = b + d
			img.set_pixelv(p, img.get_pixelv(p).lerp(Color.WHITE, 0.55))
		img.set_pixelv(b + Vector2i(-1, -1), img.get_pixelv(b + Vector2i(-1, -1)).lerp(Color.WHITE, 0.3))
	# Sand at the bottom, with a wavy top, dark grains and two pebbles.
	for x in range(WATER.position.x, WATER.end.x):
		var top := 393 + int(round(1.5 * sin(float(x) * 0.7)))
		for y in range(top, WATER.end.y):
			var grain := (x * 7 + y * 13) % 11 == 0
			img.set_pixel(x, y, SAND_DARK if grain or y == top else SAND)
	for p in [Vector2i(19, 400), Vector2i(20, 400), Vector2i(34, 398), Vector2i(35, 398), Vector2i(34, 399)]:
		img.set_pixelv(p, PEBBLE)
	# Rivets on both sides of the frame.
	for y in range(30, BAR_SIZE.y - 20, 50):
		for cx in [7, 48]:
			_rivet(img, Vector2i(cx, y))
	return img


func _rivet(img: Image, c: Vector2i) -> void:
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			img.set_pixel(c.x + dx, c.y + dy, GOLD)
	img.set_pixel(c.x - 1, c.y - 1, GOLD_LIGHT)
	img.set_pixel(c.x + 1, c.y + 1, GOLD_DARK)
	img.set_pixel(c.x + 2, c.y + 1, NAVY_DARK)
	img.set_pixel(c.x + 1, c.y + 2, NAVY_DARK)


func _green_bar() -> Image:
	var img := _new(Vector2i(28, 160))
	var w := img.get_width()
	var h := img.get_height()
	for x in w:
		for y in h:
			var edge: int = mini(mini(x, y), mini(w - 1 - x, h - 1 - y))
			var c := Color8(104, 208, 76)
			if edge == 0:
				c = Color8(28, 92, 34)
			elif y <= 3:
				c = Color8(176, 242, 132)
			elif x <= 2:
				c = Color8(140, 228, 104)
			elif x >= w - 3 or y >= h - 3:
				c = Color8(70, 166, 54)
			img.set_pixel(x, y, c)
	var mid := h >> 1
	for y in [mid - 5, mid, mid + 5]:   # a grip in the middle
		for x in range(9, 19):
			img.set_pixel(x, y, Color8(58, 140, 48))
	for c in [Vector2i(0, 0), Vector2i(w - 1, 0), Vector2i(0, h - 1), Vector2i(w - 1, h - 1)]:
		img.set_pixelv(c, CLEAR)
	return img


func _meter(full: bool) -> Image:
	var img := _new(METER_SIZE)
	_frame(img, NAVY_DARK)
	var inside := Rect2i(3, 3, METER_SIZE.x - 6, METER_SIZE.y - 6)
	for y in range(inside.position.y, inside.end.y):
		var t := float(inside.end.y - 1 - y) / float(inside.size.y - 1)   # 0 at the bottom
		for x in range(inside.position.x, inside.end.x):
			var c := Color8(14, 24, 46)
			if full:
				c = Color8(46, 170, 70).lerp(Color8(150, 240, 110), t)
				if x - inside.position.x < 2:
					c = c.lerp(Color.WHITE, 0.3)
			img.set_pixel(x, y, c)
	# Ten marks up the meter.
	for i in range(1, 10):
		var y := inside.end.y - 1 - int(round(inside.size.y * i / 10.0))
		for x in [inside.position.x, inside.position.x + 1, inside.end.x - 2, inside.end.x - 1]:
			img.set_pixel(x, y, Color8(30, 110, 50) if full else GOLD_DARK)
	return img


# Fish on a 14x14 grid (each grid pixel = 2x2 picture pixels), facing left.
func _fish() -> Image:
	var grid := {}   # Vector2i -> Color
	var body := Color8(242, 150, 52)
	var belly := Color8(255, 206, 120)
	var back := Color8(214, 104, 34)
	var fin := Color8(200, 86, 28)
	for x in 14:
		for y in 14:
			var p := Vector2i(x, y)
			var e := pow((x - 5.5) / 5.0, 2.0) + pow((y - 7.0) / 3.3, 2.0)
			if e <= 1.0:
				grid[p] = belly if y >= 9 else (back if y <= 4 else body)
			elif x >= 10 and x <= 12 and absf(y - 7.0) <= (x - 9) * 1.2 and not (x == 12 and absf(y - 7.0) < 1.0):
				grid[p] = fin   # the tail, a little forked
			elif y in [2, 3] and x >= 4 and x <= 7 and (y == 3 or x in [5, 6]):
				grid[p] = fin   # the fin on the back
	grid[Vector2i(6, 9)] = fin   # side fin
	grid[Vector2i(7, 9)] = fin
	for y in range(5, 10):   # gill line
		if grid.has(Vector2i(4, y)):
			grid[Vector2i(4, y)] = back
	grid[Vector2i(2, 6)] = Color8(20, 16, 24)   # the eye
	grid[Vector2i(2, 5)] = Color.WHITE
	# A dark outline around everything.
	var outline := Color8(92, 38, 12)
	var shape := grid.keys()
	for p in shape:
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = p + d
			if not grid.has(q) and q.x >= 0 and q.y >= 0 and q.x < 14 and q.y < 14:
				grid[q] = outline
	var img := _new(Vector2i(28, 28))
	for p in grid:
		img.fill_rect(Rect2i(p * 2, Vector2i(2, 2)), grid[p])
	return img
