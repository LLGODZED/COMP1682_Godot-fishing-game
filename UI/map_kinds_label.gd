@tool
extends Label

## A label that shows the number of fish kinds of the map, as seen in Godot's editor (since
## 2026-11-24): the counter's "Kinds 0/10" (UI/FishHUD.tscn, Box/VBox/Top/Kinds) and the
## Collection screen's "Kinds caught: 0 / 10      Fish caught: 0" (UI/FishCollectionMenu.tscn,
## Panel/VBox/Summary). While playing, res://UI/fish_hud.gd and res://UI/fish_collection_menu.gd
## set their text. In the editor this @tool script shows `editor_text` with the number of kinds
## of the map it is in (the fish_types of its MapInfo's map_config, res://Maps/mapN.tres: Map 1
## 10, Map 2 and Map 3 15), so Map 1 no longer shows the "15" saved in those scenes. A change in
## the Inspector shows within half a second. Nothing is saved: the label belongs to its own scene,
## which opened on its own (no map around it) keeps its saved text.
## Like res://UI/map_time_label.gd (the map timer's time).

## The text shown in the editor; %d is the map's number of fish kinds.
@export var editor_text := "Kinds 0/%d"

## Seconds between two looks at the map in the editor.
const EDITOR_REFRESH := 0.5

var _wait := 0.0


func _ready() -> void:
	if not Engine.is_editor_hint():
		set_process(false)   # in the game its own script sets the text
		return
	show_map_kinds()


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = EDITOR_REFRESH
		show_map_kinds()


## Show editor_text with the number of kinds of the map this label is in. Nothing changes if it
## is not in a map.
func show_map_kinds() -> void:
	var count := map_kinds()
	if count <= 0 or not editor_text.contains("%d"):
		return
	var shown := editor_text % count
	if text != shown:
		text = shown


## The number of fish kinds of the map this label is in (the first parent that has a "MapInfo"
## child), or 0 if it is not in a map.
func map_kinds() -> int:
	var node: Node = get_parent()
	while node:
		var info := node.get_node_or_null("MapInfo")
		if info:
			var config: Variant = info.get("map_config")
			var kinds: Variant = (config as Resource).get("fish_types") if config is Resource else null
			return (kinds as Array).size() if kinds is Array else 0
		node = node.get_parent()
	return 0
