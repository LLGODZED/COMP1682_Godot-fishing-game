extends CanvasLayer

## The notice when you finish a map: all its kinds of fish caught in one round (Map 1 10, Map 2
## and Map 3 15)
## (FishCollection.map_completed). It says "Congratulations, you have completed the fishing
## collection!". The map timer stops at once and the game pauses while the notice is shown.
## It waits until the catch notice of the Fishing action pop-up has gone.
## - When there is a next map (res://Maps/maps.gd): two buttons, Return to Title Screen (the
##   main menu; the next map is open there now) and Go to Map N.
## - When every map is finished (the whole game): one button, Continue, and after
##   `final_wait` seconds it goes to the main menu by itself. The main menu then says
##   "Congratulations, you have finished the game!" (Maps.finished_notice).
##
## Put one MapComplete in every map scene (instance res://UI/MapComplete.tscn).
## Other nodes find it with:  get_tree().get_first_node_in_group("map_complete")

const Maps = preload("res://Maps/maps.gd")

## Keys that still work while the notice is shown: they move between and press its buttons.
const NOTICE_ACTIONS: Array[StringName] = [&"ui_accept", &"ui_select", &"ui_left", &"ui_right",
	&"ui_up", &"ui_down", &"ui_focus_next", &"ui_focus_prev"]

## Seconds before the buttons work, so a key that is still held from the Fishing action (Space)
## does not press one before you can read the notice.
@export var button_delay := 0.75
## After the last map: seconds before it goes to the main menu by itself.
@export var final_wait := 5.0
## The scene of Return to Title Screen.
@export_file("*.tscn") var menu_scene := "res://UI/main.tscn"

@onready var notice_panel: PanelContainer = $Panel
@onready var map_label: Label = $Panel/VBox/MapName
@onready var going_label: Label = $Panel/VBox/Going
@onready var menu_button: Button = $Panel/VBox/Buttons/ReturnToTitle
@onready var next_button: Button = $Panel/VBox/Buttons/NextMap

## The map that comes next (its res://Maps/mapN.tres), or null after the last map.
var next_map: Resource
## True when this was the last map still to finish: the whole game is done.
var finished_game := false

var _pending := false
var _open := false
var _leaving := false


func _enter_tree() -> void:
	add_to_group("map_complete")


func _ready() -> void:
	hide()
	menu_button.pressed.connect(return_to_title)
	next_button.pressed.connect(go_to_next_map)
	var collection := get_tree().get_first_node_in_group("fish_collection")
	if collection and collection.has_signal("map_completed"):
		collection.map_completed.connect(_on_map_completed)


## True while the notice is shown.
func is_open() -> bool:
	return _open


## True from the catch that finished the map until the notice is shown.
func is_waiting() -> bool:
	return _pending


func _on_map_completed(_map_id: String) -> void:
	var timer := get_tree().get_first_node_in_group("map_timer")
	if timer and timer.has_method("stop_clock"):
		timer.stop_clock()   # finished: the time can no longer run out
	_pending = true


func _process(_delta: float) -> void:
	# Shown once the catch notice has gone, and not while the game is paused ("Paused").
	if _pending and not get_tree().paused and get_tree().get_nodes_in_group("fishing_popup").is_empty():
		_pending = false
		_show()


func _input(event: InputEvent) -> void:
	# While the notice is shown only its buttons use the keyboard (no Collection screen, no
	# "Paused").
	if _open and event is InputEventKey and not _is_notice_key(event):
		get_viewport().set_input_as_handled()


func _is_notice_key(event: InputEvent) -> bool:
	for action in NOTICE_ACTIONS:
		if event.is_action(action):
			return true
	return false


func _show() -> void:
	var collection := get_tree().get_first_node_in_group("fish_collection")
	var m: Resource = Maps.current(get_tree())
	var i := Maps.ALL.find(m)
	next_map = Maps.ALL[i + 1] if i >= 0 and i + 1 < Maps.ALL.size() else null
	finished_game = collection != null and collection.has_method("all_completed") and collection.all_completed()
	map_label.text = "%s - all %d kinds of fish caught" % [m.display_name, m.fish_types.size()]
	if finished_game:
		next_map = null
		menu_button.text = "Continue"
		going_label.show()
	else:
		menu_button.text = "Return to Title Screen"
		going_label.hide()
	next_button.visible = next_map != null
	if next_map:
		next_button.text = "Go to %s" % String(next_map.display_name).get_slice(" - ", 0)
	_open = true
	get_tree().paused = true
	show()
	menu_button.disabled = true
	next_button.disabled = true
	# Fade the panel in. The tween runs although the game is paused.
	notice_panel.modulate.a = 0.0
	var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(notice_panel, "modulate:a", 1.0, 0.25)
	tween.tween_interval(maxf(button_delay - 0.25, 0.0))
	tween.tween_callback(_enable_buttons)
	if finished_game:
		tween.tween_interval(maxf(final_wait - button_delay, 0.0))
		tween.tween_callback(return_to_title)


func _enable_buttons() -> void:
	menu_button.disabled = false
	next_button.disabled = false
	(next_button if next_button.visible else menu_button).grab_focus()


## Go to the next map.
func go_to_next_map() -> void:
	if _leaving or next_map == null:
		return
	_leaving = true
	get_tree().paused = false
	get_tree().change_scene_to_file(next_map.scene_path)


## Back to the main menu (after the last map it shows "you have finished the game" there).
func return_to_title() -> void:
	if _leaving:
		return
	_leaving = true
	if finished_game:
		Maps.finished_notice = true
	get_tree().paused = false
	get_tree().change_scene_to_file(menu_scene)


func _exit_tree() -> void:
	if _open and not _leaving:
		get_tree().paused = false   # never leave the next scene paused
