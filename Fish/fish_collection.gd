extends Node

## Your fish collection, kept separately for each map: how many of each kind of fish
## (res://Fish/types/) you have caught in Map 1, Map 2 and Map 3, and which maps you have
## finished (all the map's kinds caught: Map 1 10, Map 2 and Map 3 15). Saved to `save_path`
## every time it changes.
##
## How the maps go:
## - The maps are played in order: Map 1 is always open, the next map opens when the one before
##   it has been finished once (is_unlocked). That stays so, also after the game is closed.
## - When a map that is not finished starts, its collection starts empty again (every round you
##   try to catch all its kinds). A finished map keeps its full collection.
## - A map counts as finished only while all of its kinds (as they are now) are in its
##   collection (is_completed). If the kinds of a finished map are changed later (Map 1 got
##   other fish on 2026-11-23), it starts a round again and can be finished again (with the
##   notice); the next map stays open.
## - The catch that completes a map emits `map_completed` (MapComplete shows the notice).
##
## Catches go to the map being played (the MapInfo node's map). The Collection screen can
## show any map's collection. The main menu has one of these too (which maps are open).
##
## Other nodes find it with:  get_tree().get_first_node_in_group("fish_collection")

## A fish was added to the current map's collection. `count` is how many of that kind you have
## now in this map.
signal changed(fish: ItemData, count: int)
## The catch that was just added completed this map: all its kinds are caught now.
signal map_completed(map_id: String)

const FishTypes = preload("res://Fish/fish_types.gd")
const Maps = preload("res://Maps/maps.gd")

## Where the collection is saved (user:// is the game's own save folder).
@export var save_path := "user://fish_collection.cfg"

## Map id ("map1") -> { kind id ("bluegill") -> how many caught }.
var counts := {}
## Map ids of the finished maps.
var completed: Array[String] = []

var _loaded_from := ""


func _enter_tree() -> void:
	add_to_group("fish_collection")
	load_collection()


func _ready() -> void:
	if save_path != _loaded_from:
		load_collection()   # the save path was changed after it entered the tree (tests)
	if _in_a_map():
		start_round()


## A map has started: a map that is not finished starts with an empty collection. Only in
## memory: the save file changes with the first catch (so just opening a map, e.g. running
## the scenes in a test, never writes it).
func start_round() -> void:
	var map_id := current_map_id()
	if not is_completed(map_id):
		counts[map_id] = {}


## Id of the map being played ("map1", "map2", "map3").
func current_map_id() -> String:
	var m: Resource = Maps.current(get_tree() if is_inside_tree() else null)
	return m.map_id


## The kinds of fish that live in a map (Map 1 10, Map 2 and Map 3 15). "" = the map being played.
func all_fish(map_id := "") -> Array:
	var m: Resource = Maps.by_id(_map(map_id))
	return m.fish_types if m else FishTypes.ALL


## Add `amount` of `fish` to the current map's collection and save. Returns the new count of
## that kind in this map. If this completes the map, `map_completed` is emitted too.
## A map that is still locked (run on its own with F6) cannot be finished: that is practice.
func add_fish(fish: ItemData, amount := 1) -> int:
	if fish == null:
		return 0
	var map_id := current_map_id()
	var id := FishTypes.id_of(fish)
	var was_finished := is_completed(map_id)
	if not counts.has(map_id):
		counts[map_id] = {}
	counts[map_id][id] = int(counts[map_id].get(id, 0)) + amount
	var just_completed := is_unlocked(map_id) and not was_finished \
		and get_kinds_caught(map_id) >= all_fish(map_id).size()
	if just_completed and not completed.has(map_id):
		completed.append(map_id)
	save_collection()
	changed.emit(fish, counts[map_id][id])
	if just_completed:
		map_completed.emit(map_id)
	return counts[map_id][id]


## How many of this kind you have in a map ("" = the map being played).
func get_count(fish: ItemData, map_id := "") -> int:
	if fish == null:
		return 0
	var in_map: Dictionary = counts.get(_map(map_id), {})
	return int(in_map.get(FishTypes.id_of(fish), 0))


## How many fish you have in total in a map ("" = the map being played), counting the kinds
## that live there (so it always matches the Collection screen).
func get_total(map_id := "") -> int:
	var total := 0
	for fish in all_fish(map_id):
		total += get_count(fish, map_id)
	return total


## How many different kinds you have caught at least once in a map ("" = the map being played).
func get_kinds_caught(map_id := "") -> int:
	var kinds := 0
	for fish in all_fish(map_id):
		if get_count(fish, map_id) > 0:
			kinds += 1
	return kinds


## True when a map is finished ("" = the map being played): all its kinds were caught in one
## round (saved in [progress] completed) and they are all still in its collection - a map
## whose kinds were changed after it was finished is not finished any more (see the top).
func is_completed(map_id := "") -> bool:
	var id := _map(map_id)
	return completed.has(id) and get_kinds_caught(id) >= all_fish(id).size()


## True if a map has been finished once (saved), even if its kinds were changed since.
func was_finished_once(map_id: String) -> bool:
	return completed.has(map_id)


## True if a map can be played: the first map always, every other map once the map before it
## (in res://Maps/maps.gd) has been finished once.
func is_unlocked(map_id: String) -> bool:
	for i in Maps.ALL.size():
		if Maps.ALL[i].map_id == map_id:
			return i == 0 or was_finished_once(Maps.ALL[i - 1].map_id)
	return false


## True when every map is finished: the whole game is done.
func all_completed() -> bool:
	return Maps.ALL.all(func(m): return is_completed(m.map_id))


func save_collection() -> void:
	var cfg := ConfigFile.new()
	for map_id in counts:
		for id in counts[map_id]:
			cfg.set_value(map_id, id, counts[map_id][id])
	if not completed.is_empty():
		cfg.set_value("progress", "completed", completed)
	var err := cfg.save(save_path)
	if err != OK:
		push_warning("Could not save the fish collection to %s (error %d)" % [save_path, err])


func load_collection() -> void:
	counts.clear()
	completed.clear()
	_loaded_from = save_path
	var cfg := ConfigFile.new()
	var err := cfg.load(save_path)
	if err == ERR_FILE_NOT_FOUND:
		return   # nothing saved yet
	if err != OK:
		# Damaged file: keep a copy before the next save writes over it.
		var backup := save_path + ".bak"
		DirAccess.copy_absolute(ProjectSettings.globalize_path(save_path), ProjectSettings.globalize_path(backup))
		push_warning("Could not read the fish collection (%s, error %d). A copy was kept as %s." % [save_path, err, backup])
		return
	for section in cfg.get_sections():
		if section == "progress":
			for map_id in cfg.get_value("progress", "completed", []):
				if Maps.by_id(String(map_id)) and not completed.has(String(map_id)):
					completed.append(String(map_id))
			continue
		# Saves from before there were several maps have one [fish] section: that was Map 1.
		var map_id := "map1" if section == "fish" else section
		if not counts.has(map_id):
			counts[map_id] = {}
		for id in cfg.get_section_keys(section):
			counts[map_id][id] = int(counts[map_id].get(id, 0)) + int(cfg.get_value(section, id, 0))
	# A map that is not open yet has no catches (a save from before the maps were played in
	# order may have some). They leave the file with the next save.
	for map_id in counts.keys():
		if not is_unlocked(map_id):
			counts.erase(map_id)


func _map(map_id: String) -> String:
	return map_id if map_id != "" else current_map_id()


# True for the FishCollection of a map scene (its parent has a MapInfo node), not the one of
# the main menu or one made by a test.
func _in_a_map() -> bool:
	var parent := get_parent()
	return parent != null and parent.get_node_or_null("MapInfo") != null
