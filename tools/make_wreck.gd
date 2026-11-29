extends SceneTree

# Makes "1 Fisherman/background 4/orig_wreck.png": a copy of orig.png (the shipwreck picture
# used by Map1.tscn's tiles, source 3) where the light-blue day sky and its white clouds are
# see-through, so the night sky (Night/Back.png) shows around the ship.
# Only the part above the water is changed (y < WATER_Y); the water and the ship stay as they are.
#
# Run:  Godot.exe --headless --path <project> --script <project>/tools/make_wreck.gd
# Then: Godot.exe --headless --path <project> --import   (so Godot imports the new picture)

const SRC := "res://1 Fisherman/background 4/orig.png"
const DST := "res://1 Fisherman/background 4/orig_wreck.png"
# Sky and cloud colours of orig.png (sky cyan, cloud light, cloud lighter).
const SKY := ["76f7ff", "b9fbff", "e2fdff"]
# orig.png rows 2..9 (y 32..159) are used by the map; the sea starts about here.
const WATER_Y := 158


func _initialize() -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path(SRC))
	img.convert(Image.FORMAT_RGBA8)
	var sky := {}
	for h in SKY:
		sky[Color.html(h).to_rgba32()] = true
	var cleared := 0
	for y in mini(WATER_Y, img.get_height()):
		for x in img.get_width():
			if sky.has(img.get_pixel(x, y).to_rgba32()):
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				cleared += 1
	var err := img.save_png(ProjectSettings.globalize_path(DST))
	print("orig_wreck.png: %d sky pixels made see-through, save error %d" % [cleared, err])
	quit(1 if err != OK else 0)
