## Every fishing map, in menu order. Each one is a res://Maps/mapN.tres (Maps/map_config.gd).
##
## Use it from other scripts with:  const Maps = preload("res://Maps/maps.gd")

## Set by MapComplete when the last map is finished: the main menu then shows "Congratulations,
## you have finished the game!" once (and turns this off again).
static var finished_notice := false

const ALL := [
	preload("res://Maps/map1.tres"),
	preload("res://Maps/map2.tres"),
	preload("res://Maps/map3.tres"),
]


## The map with this id ("map1"...), or null.
static func by_id(id: String) -> Resource:
	for m in ALL:
		if m.map_id == id:
			return m
	return null


## The map whose scene is `path` ("res://Maps/Map2.tscn"), or null.
static func for_scene(path: String) -> Resource:
	for m in ALL:
		if m.scene_path == path:
			return m
	return null


## The map that is being played: the MapInfo node's map, else the map of the current scene,
## else the first map.
static func current(tree: SceneTree) -> Resource:
	if tree == null:
		return ALL[0]
	var info := tree.get_first_node_in_group("map_info")
	if info and info.get("map_config"):
		return info.map_config
	if tree.current_scene:
		var m := for_scene(tree.current_scene.scene_file_path)
		if m:
			return m
	return ALL[0]
