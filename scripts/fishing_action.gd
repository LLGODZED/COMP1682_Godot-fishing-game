extends Node2D

## Fishing minigame: keep the fish inside the green bar until the meter is full.
## Works on its own (main menu > Play) and inside the FishingPopup that opens when a
## fish bites in the world.
##
## Its physics bodies use collision layer 2 only, so when the minigame runs inside the
## world they never touch the boat or anything else on layer 1.

## Emitted once when the catch meter fills up.
signal fish_caught
## Emitted once when the catch meter runs empty (the fish got away).
signal fish_escaped

## How much the meter changes every timer tick (0.2 s).
@export var gain_per_tick := 3.0
@export var loss_per_tick := 2.0
## If true, the fish gets away when the meter reaches 0. Off by default so the minigame
## can't end with no message when it runs on its own; FishingPopup turns it on.
@export var can_escape := false
## Seconds at the start during which the meter does not go down (time to read the hint).
@export var grace_time := 1.0
## When played on its own (main menu > Play): seconds the result shows before going back
## to the main menu.
@export var back_to_menu_time := 2.0
## Seconds you have to fill the meter; when time runs out the fish gets away (fish_escaped).
## 0 = no time limit. FishingPopup sets it (10 seconds).
@export var time_limit := 0.0

var is_on_bar = false
var is_finished = false
var _elapsed := 0.0


## Seconds left before the fish gets away (only when there is a time limit).
func get_time_left() -> float:
	if time_limit <= 0.0:
		return INF
	return maxf(0.0, time_limit - _elapsed)

@onready var green_bar: RigidBody2D = $outside/RigidBody2D
@onready var fish_area: Area2D = $fish/Area2D

func _on_area_2d_body_entered(body: Node2D) -> void:
	if body == green_bar:
		is_on_bar = true

func _on_area_2d_body_exited(body: Node2D) -> void:
	if body == green_bar:
		is_on_bar = false


func _on_timer_timeout() -> void:
	if is_finished:
		return
	_elapsed += $Timer.wait_time
	# Fish counts as caught-in-zone only while it overlaps the green bar.
	is_on_bar = fish_area.overlaps_body(green_bar)
	if is_on_bar:
		%TextureProgressBar.value += gain_per_tick
	elif _elapsed > grace_time:
		%TextureProgressBar.value -= loss_per_tick
	if %TextureProgressBar.value >= %TextureProgressBar.max_value:
		_end_minigame(true)
	elif can_escape and %TextureProgressBar.value <= %TextureProgressBar.min_value:
		_end_minigame(false)
	elif time_limit > 0.0 and _elapsed >= time_limit:
		_end_minigame(false)   # out of time: the fish gets away


func _end_minigame(caught: bool) -> void:
	is_finished = true
	# Stops both the meter and the fish (both listen to this timer).
	$Timer.stop()
	$fish.stop()
	green_bar.set_physics_process(false)
	if caught:
		print('fish catches!')
		fish_caught.emit()
	else:
		print('fish escaped')
		fish_escaped.emit()
	# Played on its own (main menu > Play) nothing else shows a result: show it here and
	# go back to the main menu. Inside FishingPopup the pop-up shows the notice instead.
	if get_tree().current_scene == self:
		_show_standalone_result(caught)


func _show_standalone_result(caught: bool) -> void:
	var layer := CanvasLayer.new()
	var label := Label.new()
	label.name = "ResultLabel"
	label.text = "Fish caught!" if caught else "The fish got away..."
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 32)
	label.add_theme_constant_override("outline_size", 8)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	layer.add_child(label)
	add_child(layer)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Connected (not awaited) so nothing runs if this scene is already gone.
	get_tree().create_timer(back_to_menu_time).timeout.connect(_back_to_menu)


func _back_to_menu() -> void:
	get_tree().change_scene_to_file("res://UI/main.tscn")
