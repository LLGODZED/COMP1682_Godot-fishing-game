@tool
extends Label

## The time of the map timer (the Box/Time label of res://UI/MapTimer.tscn).
## While playing, res://UI/map_timer.gd sets it (the time counts down from the map's time).
## In Godot's editor this script (a @tool script, so it also runs in the editor) shows the round
## time of the map the timer is in, so every map scene shows its own time - Map 1 "Time 6:00",
## Map 2 "Time 8:00", Map 3 "Time 10:00" - and not the text saved in MapTimer.tscn ("Time 8:00",
## which every map used to show in the editor; since 2026-11-24). The time is the MapTimer's
## time_limit_override if it is more than 0, else the time_limit of the map's MapInfo node
## (map_config = res://Maps/mapN.tres). A change in the Inspector shows within half a second.
## Nothing is saved: the label belongs to MapTimer.tscn. MapTimer.tscn opened on its own (no
## map around it) keeps its saved text.

## Seconds between two looks at the map's time in the editor.
const EDITOR_REFRESH := 0.5

var _wait := 0.0


func _ready() -> void:
	if not Engine.is_editor_hint():
		set_process(false)   # in the game map_timer.gd sets the text
		return
	show_map_time()


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = EDITOR_REFRESH
		show_map_time()


## Show the round time of the map this timer is in ("Time 6:00"). Nothing changes if the timer
## is not in a map.
func show_map_time() -> void:
	var seconds := roundi(map_time())
	if seconds <= 0:
		return
	var shown := "Time %d:%02d" % [floori(seconds / 60.0), seconds % 60]
	if text != shown:
		text = shown


## The round time (seconds) of the map this timer is in, or 0 if it is not in a map.
func map_time() -> float:
	var timer: Node = owner   # the MapTimer node (the root of MapTimer.tscn)
	if timer == null:
		return 0.0
	var override: Variant = timer.get("time_limit_override")
	if (override is float or override is int) and float(override) > 0.0:
		return float(override)
	var map: Node = timer.get_parent()
	var info: Node = map.get_node_or_null("MapInfo") if map else null
	var config: Variant = info.get("map_config") if info else null
	if not config is Resource:
		return 0.0
	var limit: Variant = (config as Resource).get("time_limit")
	if limit == null and (config as Resource).get_script():
		# In the editor a map setting that is not written in the .tres has its script's default.
		limit = ((config as Resource).get_script() as Script).get_property_default_value(&"time_limit")
	return float(limit) if (limit is float or limit is int) else 0.0
