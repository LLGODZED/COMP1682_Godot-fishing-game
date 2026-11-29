extends SceneTree

# Main menu > Play runs "Fishing action.tscn" as the current scene. Filling the meter must
# show a result and go back to the main menu (not freeze).
# Usage: godot --headless --fixed-fps 60 --path <project> --script tests/test_standalone.gd
const Keys = preload("res://scripts/keys.gd")
var fails := 0

func check(label: String, cond: bool) -> void:
	print(("PASS  " if cond else "FAIL  ") + label)
	if not cond:
		fails += 1

func _initialize() -> void:
	Keys.settings_path = "user://test_settings_none.cfg"   # default keys; never the real settings
	change_scene_to_file("res://Fishing action/Fishing action.tscn")
	for i in 5:
		await physics_frame
	var game: Node = current_scene
	check("minigame is the current scene", game != null and game.scene_file_path == "res://Fishing action/Fishing action.tscn")
	var fs: Sprite2D = game.get_node("fish")
	fs.stop()
	game.get_node("Timer").timeout.disconnect(fs._on_timer_timeout)
	fs.position.y = game.get_node("outside").position.y + game.green_bar.position.y   # inside the green bar
	game.get_node("%TextureProgressBar").value = 94
	for i in 60:
		await physics_frame
	check("meter full -> minigame ended", game.is_finished)
	var label: Label = game.find_child("ResultLabel", true, false)
	check("result message shown", label != null and label.text == "Fish caught!" and label.is_visible_in_tree())
	for i in 150:
		await physics_frame
	check("back to the main menu after the message", current_scene != null and current_scene.scene_file_path == "res://UI/main.tscn")
	print("RESULT: %d failed" % fails)
	quit(1 if fails > 0 else 0)
