extends CanvasLayer

## The "Paused" notice of a map. Esc pauses the game and shows it, with three buttons:
## - Continue (or Esc again): go on playing.
## - Settings: the Settings screen (the same one as in the main menu, UI/SettingsMenu.tscn):
##   Keys, and Audio with only the master volume, the sound effects (SFX) and this map's music.
##   Save settings or Cancel comes back to "Paused"; the new keys and sound are used at once.
## - Return to Title Screen: back to the main menu (this round is over).
## While it is shown everything stops: the fish, the Fishing action pop-up, the map timer and
## the Map 1 tutorial. The music goes on (res://scripts/music_player.gd).
## Esc does not pause while the Collection screen is open (there Esc closes the Collection
## screen) or while the "Time's Up" or map-finished notice is shown (or about to be shown).
##
## Put one PauseMenu in every map scene (instance res://UI/PauseMenu.tscn).
## Other nodes find it with:  get_tree().get_first_node_in_group("pause_menu")

const Maps = preload("res://Maps/maps.gd")

## The scene that "Return to Title Screen" opens.
@export_file("*.tscn") var menu_scene := "res://UI/main.tscn"

@onready var panel: PanelContainer = $Panel
@onready var continue_button: Button = $Panel/VBox/Continue
@onready var settings_button: Button = $Panel/VBox/Settings
@onready var title_button: Button = $Panel/VBox/TitleScreen
@onready var message: Label = $Panel/VBox/Message
@onready var settings_menu: Control = $SettingsMenu

var _open := false
var _leaving := false


func _enter_tree() -> void:
	add_to_group("pause_menu")


func _ready() -> void:
	hide()
	settings_menu.hide()
	message.hide()
	continue_button.pressed.connect(resume)
	settings_button.pressed.connect(open_settings)
	title_button.pressed.connect(return_to_title)
	settings_menu.closed.connect(_on_settings_closed)


## True while the "Paused" notice is shown (also while its Settings screen is open).
func is_open() -> bool:
	return _open


## True while the Settings screen of the pause menu is open.
func is_settings_open() -> bool:
	return _open and settings_menu.visible


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if is_settings_open():
		return   # the Settings screen uses Esc itself (its "Save settings" question)
	if _open:
		resume()
		get_viewport().set_input_as_handled()
	elif _can_pause():
		pause()
		get_viewport().set_input_as_handled()


## Pause the game and show "Paused".
func pause() -> void:
	if _open:
		return
	_open = true
	get_tree().paused = true
	settings_menu.hide()
	message.hide()
	panel.show()
	show()
	continue_button.grab_focus()


## Continue: hide "Paused" and go on playing.
func resume() -> void:
	if not _open or _leaving:
		return
	_open = false
	settings_menu.hide()
	hide()
	get_tree().paused = false


## Settings: show the Settings screen (the game stays paused, the music goes on). Its Audio tab
## shows only the master volume, the sound effects (SFX) and this map's music.
func open_settings() -> void:
	if not _open or _leaving:
		return
	message.hide()
	panel.hide()
	settings_menu.open(Maps.current(get_tree()).map_id)


## Return to Title Screen: go back to the main menu.
func return_to_title() -> void:
	if not _open or _leaving:
		return
	_leaving = true
	get_tree().paused = false
	get_tree().change_scene_to_file(menu_scene)


func _on_settings_closed(saved: bool) -> void:
	panel.show()
	settings_button.grab_focus()
	if saved:
		message.show()
	# The keys may have changed (also "Return to default settings" + Cancel): every key hint
	# (the tutorial, the fishing hint, the Collection button...) shows the keys again.
	get_tree().call_group("key_hints", "refresh_keys")


# Only when nothing else has paused the game (the Collection screen, "Time's Up", the
# map-finished notice), and not in the moment between the catch that finishes the map and its
# "Congratulations" notice (Return to Title Screen would skip that notice for good).
func _can_pause() -> bool:
	if get_tree().paused:
		return false
	var done := get_tree().get_first_node_in_group("map_complete")
	return not (done and done.has_method("is_waiting") and done.is_waiting())


func _exit_tree() -> void:
	if _open and not _leaving:
		get_tree().paused = false   # never leave the next scene paused
