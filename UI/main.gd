extends Node2D

## Main menu: Play, Settings, Credits and Quit.
## - Play shows the map choice: one button for each map in res://Maps/maps.gd (made when the
##   menu opens, so a new map there gets its button by itself). The maps open in order: Map 1
##   is always open, the next map opens when the one before it is finished (all its kinds of
##   fish caught: Map 1 10, Map 2 and Map 3 15; the FishCollection node reads that from the
##   save). A map that is not open yet
##   shows "(locked)" and cannot be pressed. Choosing a map starts it. Back (or Esc) returns.
## - Settings shows the keys of the game and the sound (volumes, output device) and lets you
##   change them (UI/SettingsMenu.tscn).
## - Credits shows who made the game, where its pictures, music and sounds come from, and the
##   licence texts (UI/Credits.tscn). Back (or Esc) returns with the focus on Credits.
## - The background (the "Background" node, res://UI/MenuBackground.tscn) is the under-the-sea
##   picture of "1 Fisherman/background 1/Mainmenubackground", its layers scrolling slowly.
## - The menu music (the "Music" node, res://scripts/music_player.gd) plays until a map is chosen.
## - Quit closes the game.
## After the last map is finished the menu shows "Congratulations, you have finished the game!"
## once (Maps.finished_notice, set by MapComplete).

const Maps = preload("res://Maps/maps.gd")
const Keys = preload("res://scripts/keys.gd")
const MusicPlayer = preload("res://scripts/music_player.gd")

@onready var start_box: Control = %Start
@onready var map_choice: Control = %MapChoice
@onready var map_buttons: VBoxContainer = %MapButtons
@onready var play_button: Button = %btnPlay
@onready var settings: Control = %Settings
@onready var credits: Control = %Credits
@onready var credits_button: Button = %btnCredits
@onready var message: Label = %Message
@onready var finished_box: Control = %GameFinished
@onready var finished_ok: Button = %btnFinishedOk
@onready var collection: Node = $FishCollection

var _message_tween: Tween


func _ready() -> void:
	get_tree().paused = false   # never stay paused (e.g. after Quit on "Time's Up")
	Keys.ensure()
	for m in Maps.ALL:
		var button := Button.new()
		button.name = "btn" + String(m.map_id).to_pascal_case()   # btnMap1, btnMap2, ...
		button.custom_minimum_size = Vector2(300, 52)
		button.pressed.connect(open_map.bind(m.scene_path))
		map_buttons.add_child(button)
	settings.closed.connect(_on_settings_closed)
	credits.closed.connect(_on_credits_closed)
	finished_ok.pressed.connect(close_finished_notice)
	settings.hide()
	credits.hide()
	finished_box.hide()
	message.hide()
	show_start()
	if Maps.finished_notice:
		Maps.finished_notice = false
		show_finished_notice()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if finished_box.visible:
		close_finished_notice()
		get_viewport().set_input_as_handled()
	elif map_choice.visible:
		show_start()
		get_viewport().set_input_as_handled()


## Show the Play, Settings, Credits and Quit buttons.
func show_start() -> void:
	map_choice.hide()
	settings.hide()
	credits.hide()
	start_box.show()
	play_button.grab_focus()


## Show the map buttons (a locked map cannot be pressed). The newest open map has the focus.
func show_maps() -> void:
	start_box.hide()
	_update_map_buttons()
	map_choice.show()
	var newest: Button = null
	for button in map_buttons.get_children():
		if not button.disabled:
			newest = button
	if newest:
		newest.grab_focus()


## Show the Settings screen (the keys and the sound).
func show_settings() -> void:
	start_box.hide()
	map_choice.hide()
	message.hide()
	settings.open()


## Show the Credits screen (who made the game, the assets, the licences).
func show_credits() -> void:
	start_box.hide()
	map_choice.hide()
	message.hide()
	credits.open()


## "Congratulations, you have finished the game!" (after the last map).
func show_finished_notice() -> void:
	start_box.hide()   # nothing behind it can get the keyboard focus
	map_choice.hide()
	finished_box.show()
	finished_ok.grab_focus()


func close_finished_notice() -> void:
	finished_box.hide()
	show_start()


## True if a map ("map2") can be played now.
func is_map_open(map_id: String) -> bool:
	return collection == null or collection.is_unlocked(map_id)


## Start a map (its scene, e.g. "res://Maps/Map2.tscn"), if it is open.
func open_map(scene_path: String) -> void:
	var m: Resource = Maps.for_scene(scene_path)
	if m and not is_map_open(m.map_id):
		return
	get_tree().change_scene_to_file(scene_path)


func _update_map_buttons() -> void:
	for i in Maps.ALL.size():
		var m: Resource = Maps.ALL[i]
		var button: Button = map_buttons.get_child(i)
		var open := is_map_open(m.map_id)
		button.disabled = not open
		button.text = m.display_name
		button.tooltip_text = ""
		if not open:
			button.text += "  (locked)"
			button.tooltip_text = "Finish %s to open this map." % Maps.ALL[i - 1].display_name
		elif collection and collection.is_completed(m.map_id):
			button.text += "  (finished)"


func _on_btn_play_pressed() -> void:
	show_maps()


func _on_btn_settings_pressed() -> void:
	show_settings()


func _on_btn_credits_pressed() -> void:
	show_credits()


func _on_btn_back_pressed() -> void:
	show_start()


func _on_btn_quit_pressed() -> void:
	MusicPlayer.quit_game(get_tree())   # stops the music first, then closes the game


func _on_settings_closed(saved: bool) -> void:
	show_start()
	if saved:
		_show_message("Settings saved.")


func _on_credits_closed() -> void:
	show_start()
	credits_button.grab_focus()   # back where the player was


# A short line under the buttons that fades away.
func _show_message(text: String) -> void:
	message.text = text
	message.modulate.a = 1.0
	message.show()
	if _message_tween:
		_message_tween.kill()
	_message_tween = create_tween()
	_message_tween.tween_interval(2.0)
	_message_tween.tween_property(message, "modulate:a", 0.0, 0.6)
	_message_tween.tween_callback(message.hide)
