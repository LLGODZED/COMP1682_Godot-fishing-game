extends CanvasLayer

## Round timer of a map. It counts down from the map's time limit (Map 1: 6, Map 2: 8, Map 3:
## 10 minutes) in the top-right corner and turns red in the last 30 seconds. It only counts
## while the game runs (and not while the Map 1 tutorial holds it): while the
## game is paused (for example the Collection screen is open) the clock stops.
##
## When the time runs out the game pauses and the notice "Time's Up / You Fail" appears with
## two buttons: Try Again (play this map again from the start) and Quit (back to the main menu).
##
## Put one MapTimer in every map scene (instance res://UI/MapTimer.tscn). The time comes from
## the map's res://Maps/mapN.tres (time_limit). Other nodes find it with:
##   get_tree().get_first_node_in_group("map_timer")

## The time has run out. Emitted once, just before the game pauses and the notice appears.
signal time_up

const Maps = preload("res://Maps/maps.gd")

const NORMAL_COLOR := Color.WHITE
const WARNING_COLOR := Color(1, 0.35, 0.3)

## Keys that still work while the notice is shown: they move between and press its buttons.
const NOTICE_ACTIONS: Array[StringName] = [&"ui_accept", &"ui_select", &"ui_left", &"ui_right",
	&"ui_up", &"ui_down", &"ui_focus_next", &"ui_focus_prev"]

## Seconds for this round instead of the map's own time limit (0 = use the map's time_limit,
## set in res://Maps/mapN.tres; 360 = 6 minutes).
@export var time_limit_override := 0.0
## The time turns red when this many seconds are left.
@export var warning_time := 30.0
## The scene that the Quit button opens.
@export_file("*.tscn") var menu_scene := "res://UI/main.tscn"
## Seconds before the notice's buttons work, so a key that was pressed in the game at that
## moment (Space is also the fishing key) does not restart the map before you can read it.
@export var button_delay := 0.75

@onready var box: PanelContainer = $Box
@onready var time_label: Label = $Box/Time
@onready var notice: CanvasLayer = $TimeUp
@onready var notice_panel: PanelContainer = $TimeUp/Panel
@onready var try_again_button: Button = $TimeUp/Panel/VBox/Buttons/TryAgain
@onready var quit_button: Button = $TimeUp/Panel/VBox/Buttons/Quit

var _time_left := 0.0
var _over := false
var _leaving := false
var _shown_seconds := -1
var _warning := false
var _stopped := false
var _held := false


func _enter_tree() -> void:
	add_to_group("map_timer")


func _ready() -> void:
	notice.hide()
	try_again_button.pressed.connect(try_again)
	quit_button.pressed.connect(quit_to_menu)
	_time_left = get_time_limit()
	_update_label()


## Seconds this round lasts.
func get_time_limit() -> float:
	if time_limit_override > 0.0:
		return time_limit_override
	return Maps.current(get_tree()).time_limit


## Seconds left (0 when the time is up).
func time_left() -> float:
	return _time_left


## Stop the clock for good (the map is finished: MapComplete calls it). Time's Up never comes.
func stop_clock() -> void:
	_stopped = true


## Hold the clock: it waits (shows the full time) until release_clock(). The Map 1 tutorial
## holds it while the tutorial is shown, so the round starts after it.
func hold_clock() -> void:
	_held = true


## Start the clock after hold_clock().
func release_clock() -> void:
	_held = false


## True while hold_clock() is on.
func is_held() -> bool:
	return _held


## True once the time has run out (the "Time's Up" notice is shown).
func is_over() -> bool:
	return _over


func _process(delta: float) -> void:
	# This node also runs while the game is paused (so the notice's buttons work),
	# but the clock only counts while the game is running.
	if _over or _stopped or _held or get_tree().paused:
		return
	_time_left = maxf(_time_left - delta, 0.0)
	_update_label()
	if _time_left <= 0.0:
		_finish()


func _input(event: InputEvent) -> void:
	# While the notice is shown only its buttons use the keyboard, so for example C cannot
	# open the Collection screen (which would un-pause the game).
	if _over and event is InputEventKey and not _is_notice_key(event):
		get_viewport().set_input_as_handled()


func _is_notice_key(event: InputEvent) -> bool:
	for action in NOTICE_ACTIONS:
		if event.is_action(action):
			return true
	return false


# "Time 3:59" (minutes:seconds, rounded up so it shows 0:00 only when the time is up).
func _update_label() -> void:
	var seconds := ceili(_time_left)
	if seconds == _shown_seconds:
		return
	_shown_seconds = seconds
	time_label.text = "Time %d:%02d" % [floori(seconds / 60.0), seconds % 60]
	var warning := _time_left <= warning_time
	time_label.add_theme_color_override("font_color", WARNING_COLOR if warning else NORMAL_COLOR)
	if warning and not _warning:
		_flash(box)   # the last seconds have started
	_warning = warning


func _finish() -> void:
	_over = true
	_time_left = 0.0
	_update_label()
	time_up.emit()
	get_tree().paused = true
	notice.show()
	# The buttons wait a moment (see button_delay), then Try Again gets the keyboard focus.
	try_again_button.disabled = true
	quit_button.disabled = true
	# Fade the panel in. The tween runs although the game is paused.
	notice_panel.modulate.a = 0.0
	var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(notice_panel, "modulate:a", 1.0, 0.25)
	tween.tween_interval(maxf(button_delay - 0.25, 0.0))
	tween.tween_callback(_enable_buttons)


func _enable_buttons() -> void:
	try_again_button.disabled = false
	quit_button.disabled = false
	try_again_button.grab_focus()


## Try Again: play this map again from the start (with a full timer).
func try_again() -> void:
	if _leaving:
		return
	_leaving = true
	get_tree().paused = false
	var scene := get_tree().current_scene
	if scene and scene.scene_file_path != "":
		get_tree().reload_current_scene()
	else:
		get_tree().change_scene_to_file(Maps.current(get_tree()).scene_path)


## Quit: go back to the main menu.
func quit_to_menu() -> void:
	if _leaving:
		return
	_leaving = true
	get_tree().paused = false
	get_tree().change_scene_to_file(menu_scene)


func _exit_tree() -> void:
	# Never leave the next scene paused if this map is closed some other way.
	if _over and not _leaving:
		get_tree().paused = false


# A short gold flash so you notice the time is running out.
func _flash(control: CanvasItem) -> void:
	control.modulate = Color(1.0, 0.85, 0.3)
	var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(control, "modulate", Color.WHITE, 0.6)
