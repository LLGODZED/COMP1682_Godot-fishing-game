extends CanvasLayer

## The tutorial at the start of Map 1. When it shows (since 2026-11-24, the owner's choice):
## - the first time Map 1 starts after the game was opened; not again while the game stays open
##   (Try Again, Map 1 chosen again in the menu): `shown_this_run`, a static var, so it is false
##   again the next time the game is opened;
## - never once Map 1 has been finished (FishCollection.was_finished_once(): the save).
## So a player who has not finished Map 1 sees it once each time they open the game.
## 6 short notices, 24 seconds in all (`step_times`: 3, 3, 5, 5, 4, 4 s; the obstacle notice was
## added on 2026-11-24, it was 5 notices / 20 s before), that say what to do and which key
## does what (with the keys set in Settings). While it is shown the round waits: the clock does
## not run and no fish come yet (MapTimer.hold_clock(), FishSpawner.hold()). You can already try
## the keys. Enter shows the next notice at once, Backspace the one before (not when that key is
## one of the game's keys in Settings); the Skip button ends the tutorial. It waits while the
## game is paused (Paused, Collection screen). The counter top left shows only its top line
## meanwhile, so the notice never covers its rows of fish icons.
##
## Put it in Map1.tscn (instance res://UI/Tutorial.tscn). Other nodes find it with:
##   get_tree().get_first_node_in_group("tutorial")

## The tutorial is over (or skipped): the round has started.
signal finished

const Keys = preload("res://scripts/keys.gd")
const Maps = preload("res://Maps/maps.gd")

## Off: the tutorial does not show and does not hold the round (the tests turn it off).
static var enabled := true
## True once the tutorial has been shown since the game was opened (then it does not show again
## until the game is closed and opened). Tests set it back to false to see it again.
static var shown_this_run := false

## Seconds each notice is shown (6 notices, 24 s in all). The longer notices get more time.
@export var step_times: Array[float] = [3.0, 3.0, 5.0, 5.0, 4.0, 4.0]

@onready var panel: PanelContainer = $Panel
@onready var step_label: Label = %Step
@onready var keys_label: Label = %NextHint
@onready var title_label: Label = %Title
@onready var text_label: Label = %Text
@onready var bar: ProgressBar = %Bar
@onready var skip_button: Button = %Skip

var _step := -1
var _step_left := 0.0
var _running := false


func _enter_tree() -> void:
	add_to_group("tutorial")
	add_to_group("key_hints")   # refresh_keys() after the keys are changed in Settings


func _ready() -> void:
	skip_button.pressed.connect(finish)
	hide()
	if not _wants_to_show():
		return
	shown_this_run = true
	Keys.ensure()
	_running = true
	_hold_round(true)
	_set_hud_compact(true)
	show()
	_show_step(0)


## True while the tutorial is shown (the round waits).
func is_running() -> bool:
	return _running


## Number of the notice shown now (0..5), -1 when not running.
func current_step() -> int:
	return _step if _running else -1


## How many notices there are.
func step_count() -> int:
	return steps().size()


## Seconds notice i is shown.
func step_time(i: int) -> float:
	return step_times[i] if i >= 0 and i < step_times.size() else 4.0


## Seconds the whole tutorial lasts (24).
func total_time() -> float:
	var total := 0.0
	for i in step_count():
		total += step_time(i)
	return total


## The notices: [title, text] with the keys the game uses now.
func steps() -> Array:
	return [
		["Welcome to Map 1!",
			"Catch all %d kinds of fish before the time runs out.\nThe clock starts after this tutorial." % _kinds_in_map()],
		["Row the boat",
			"%s: row left        %s: row right" % [Keys.keys_text(&"row_left"), Keys.keys_text(&"row_right")]],
		["Fish",
			"Stop the boat. %s: drop the line (press again: reel in)\n%s: line down        %s: line up" \
				% [Keys.keys_text(&"fish"), Keys.keys_text(&"line_down"), Keys.keys_text(&"line_up")]],
		["Catch the fish",
			"A fish bites when it touches the bait. You have %d seconds:\nhold %s or the mouse button to keep the fish in the green bar." \
				% [_catch_seconds(), Keys.keys_text(&"pull", " / ")]],
		["Watch out for junk!",
			"Old boots, shoes and tires lie in the water. If your bait touches one,\nthe hook gets stuck for %d seconds and you have to cast again." \
				% _snag_seconds()],
		["Rare fish",
			"Rare fish have a gold outline. They come after %s.\n%s: Fish Collection        Esc: pause" \
				% [_rare_wait_text(), Keys.keys_text(&"collection")]],
	]


## Show the next notice now (Enter). After the last one the tutorial ends.
func next_step() -> void:
	if not _running:
		return
	if _step + 1 >= step_count():
		finish()
	else:
		_show_step(_step + 1)


## Show the notice before again (Backspace), with its full time.
func previous_step() -> void:
	if _running:
		_show_step(maxi(_step - 1, 0))


## End the tutorial now (Skip, or after the last notice): the round starts.
func finish() -> void:
	if not _running:
		return
	_running = false
	_step = -1
	hide()
	_hold_round(false)
	_set_hud_compact(false)
	finished.emit()


## The keys were changed in Settings: show the notice again with the new keys.
func refresh_keys() -> void:
	if _running:
		_fill_step()


func _process(delta: float) -> void:
	if not _running:
		return
	_step_left -= delta
	# The bar fills over the whole tutorial (24 s).
	var done := 0.0
	for i in _step:
		done += step_time(i)
	done += step_time(_step) - maxf(_step_left, 0.0)
	bar.value = done / total_time() * bar.max_value
	if _step_left <= 0.0:
		next_step()


func _unhandled_input(event: InputEvent) -> void:
	if not _running:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or _is_game_key(event):
		return
	if _is(key, KEY_ENTER) or _is(key, KEY_KP_ENTER):
		get_viewport().set_input_as_handled()
		next_step()
	elif _is(key, KEY_BACKSPACE):
		get_viewport().set_input_as_handled()
		previous_step()


func _is(key: InputEventKey, code: Key) -> bool:
	return key.keycode == code or key.physical_keycode == code


# True if the key is one of the game's keys (Settings): then it does that, not next/back.
func _is_game_key(event: InputEvent) -> bool:
	for a in Keys.ACTIONS:
		if event.is_action(a["action"]):
			return true
	return false


func _show_step(i: int) -> void:
	_step = i
	_step_left = step_time(i)
	_fill_step()
	panel.modulate.a = 0.0
	create_tween().tween_property(panel, "modulate:a", 1.0, 0.2)


func _fill_step() -> void:
	var s: Array = steps()[_step]
	step_label.text = "Tutorial %d/%d" % [_step + 1, step_count()]
	title_label.text = s[0]
	text_label.text = s[1]
	# "Enter: next   Backspace: back", leaving out a key that is a game key in Settings.
	var used := {}
	for codes in Keys.current().values():
		for code in codes:
			used[code] = true
	var parts := []
	if not used.has(KEY_ENTER):
		parts.append("Enter: next")
	if not used.has(KEY_BACKSPACE):
		parts.append("Backspace: back")
	keys_label.text = "   ".join(parts) + "   " if not parts.is_empty() else ""


func _hold_round(on: bool) -> void:
	var timer := get_tree().get_first_node_in_group("map_timer")
	if timer:
		if on:
			timer.hold_clock()
		else:
			timer.release_clock()
	var spawner := get_tree().get_first_node_in_group("fish_spawner")
	if spawner:
		if on:
			spawner.hold()
		else:
			spawner.release()


# Show it when this map starts? Only if it is on, not shown yet since the game was opened, and
# this map has never been finished (the save).
func _wants_to_show() -> bool:
	if not enabled or shown_this_run:
		return false
	var collection := get_tree().get_first_node_in_group("fish_collection")
	return collection == null or not collection.was_finished_once(collection.current_map_id())


func _set_hud_compact(on: bool) -> void:
	var hud := get_tree().get_first_node_in_group("fish_hud")
	if hud and hud.has_method("set_compact"):
		hud.set_compact(on)


func _kinds_in_map() -> int:
	var collection := get_tree().get_first_node_in_group("fish_collection")
	return collection.all_fish().size() if collection else 10


# Seconds to catch a fish in the Fishing action pop-up (10).
func _catch_seconds() -> int:
	var popup_script: Script = load("res://scripts/fishing_popup.gd")
	return int(round(float(popup_script.get_property_default_value(&"catch_time_limit"))))


# Seconds the hook stays stuck on an obstacle (2: PlayerHook's snag_time).
func _snag_seconds() -> int:
	var hook_script: Script = load("res://character/PlayerHook.gd")
	return int(round(float(hook_script.get_property_default_value(&"snag_time"))))


# "3 minutes" (the map's rare_start_time).
func _rare_wait_text() -> String:
	var seconds: float = Maps.current(get_tree()).rare_start_time
	if seconds < 60.0:
		return "%d seconds" % int(seconds)
	var minutes := int(round(seconds / 60.0))
	return "1 minute" if minutes == 1 else "%d minutes" % minutes


func _exit_tree() -> void:
	if _running:
		_hold_round(false)
		_set_hud_compact(false)
