extends SceneTree

# Spawns many new fish at the sides of each map (FishSpawner._spawn_at_side) and counts the ones
# whose mouth or body starts outside open water. Not a test; a quick check for the spawner.
# Usage: godot --headless --path <project> --script res://tools/side_spawn_check.gd
const Maps = preload("res://Maps/maps.gd")
const Keys = preload("res://scripts/keys.gd")
const SAVE := "user://side_check_collection.cfg"
const TRIES := 3000


func _initialize() -> void:
	Keys.settings_path = "user://test_settings_none.cfg"
	seed(7)
	for m in Maps.ALL:
		var world: Node = load(m.scene_path).instantiate()
		world.get_node("FishCollection").save_path = SAVE
		root.add_child(world)
		for i in 3:
			await process_frame
		var spawner: Node = world.get_node("FishSpawner")
		var water: Node = world.get_node("Water")
		spawner.max_fish = 0
		var bad_mouth := 0
		var bad_body := 0
		var made := 0
		var example := ""
		for i in TRIES:
			var before: Array = spawner.get_children()
			spawner._spawn_at_side(spawner.pick_kind())
			for c in spawner.get_children():
				if before.has(c):
					continue
				made += 1
				var mouth_ok: bool = water.is_water(c.global_position)
				var body_ok: bool = water.is_water(c.body_centre_global())
				if not mouth_ok:
					bad_mouth += 1
					if example == "":
						example = "%s at %s" % [c.fish_data.item_name, c.global_position]
				if not body_ok:
					bad_body += 1
				spawner.remove_child(c)
				c.free()
		print("CHECK %s: %d side fish, mouth not in water %d, body not in water %d  %s" % [m.display_name, made, bad_mouth, bad_body, example])
		root.remove_child(world)
		world.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	quit()
