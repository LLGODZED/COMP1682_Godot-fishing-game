class_name FishingPopup
extends CanvasLayer

## Pop-up that opens when a fish bites: the Fishing action minigame, placed on the side
## of the screen away from the boat. When the minigame ends it emits `result` right away,
## shows a notice ("You caught a Bluegill!" or "The fish got away..."), then emits `closed`
## and removes itself.

## The minigame has just ended (emitted before the notice). `caught` is false if the fish got away.
signal result(caught: bool)
## The notice has been shown and the pop-up is closing.
signal closed(caught: bool)

## Seconds the catch notice stays on screen.
@export var notice_time := 2.0
## Seconds you have to catch the fish. When time runs out it gets away and swims on.
@export var catch_time_limit := 10.0
## How much the meter fills per 0.2 s while the fish is in the green bar (4: full in 3.6 s at best).
## In a map the map's catch_gain_per_tick is used instead (res://Maps/mapN.tres; Map 1: 5).
@export var catch_gain_per_tick := 4.0

## Area of the minigame (plus its frame) in its own coordinates, used to place it.
const GAME_RECT := Rect2(80, -12, 106, 436)

const Keys = preload("res://scripts/keys.gd")

## The fish on the line (ItemData from res://Fish/types/).
var fish: ItemData
## Screen X of the boat; the minigame is put on the other half of the screen. < 0 = centre.
var avoid_screen_x := -1.0

@onready var game: Node2D = $Game
@onready var minigame: Node = $Game/FishingAction
@onready var hint: Label = $Hint
@onready var notice: PanelContainer = $Notice
@onready var notice_icon: TextureRect = $Notice/VBox/Icon
@onready var notice_label: Label = $Notice/VBox/Label
@onready var time_label: Label = $Game/TimeLabel


func _enter_tree() -> void:
	add_to_group("fishing_popup")   # MapComplete waits until no pop-up is open


## Call before adding the pop-up to the tree: which fish bit (shown in the notice), and
## the boat's screen X so the minigame does not cover it.
func setup(fish_on_line: ItemData, boat_screen_x := -1.0) -> void:
	fish = fish_on_line
	avoid_screen_x = boat_screen_x


## The help lines with the pull keys of the Settings screen (also after they are changed in the
## Paused menu while the pop-up is open).
func refresh_keys() -> void:
	hint.text = "A fish took the bait! Catch it in %d seconds.\nHold %s or the mouse button to keep the green bar on the fish." \
		% [int(round(catch_time_limit)), Keys.keys_text(&"pull", ", ")]


func _ready() -> void:
	notice.hide()
	# In the pop-up you have catch_time_limit seconds; running out of time is how you lose.
	# How fast the meter fills and drops comes from the map (Map 1 is easier), if there is one.
	minigame.time_limit = catch_time_limit
	var info := get_tree().get_first_node_in_group("map_info")
	if info and info.get("map_config"):
		catch_gain_per_tick = info.map_config.catch_gain_per_tick
		minigame.loss_per_tick = info.map_config.catch_loss_per_tick
	minigame.gain_per_tick = catch_gain_per_tick
	minigame.can_escape = false
	# Two short lines between the catch counter (top left) and the map timer (top right).
	Keys.ensure()
	add_to_group("key_hints")
	refresh_keys()
	minigame.fish_caught.connect(_on_fish_caught)
	minigame.fish_escaped.connect(_on_fish_escaped)
	get_viewport().size_changed.connect(_layout)
	_layout()
	# The catch counter keeps only its top line while the pop-up is open, so its rows of fish
	# icons (up to 3) never end up under the minigame or the hint.
	_set_hud_compact(true)


func _exit_tree() -> void:
	_set_hud_compact(false)


func _set_hud_compact(on: bool) -> void:
	var hud := get_tree().get_first_node_in_group("fish_hud")
	if hud and hud.has_method("set_compact"):
		hud.set_compact(on)


func _process(_delta: float) -> void:
	if not game.visible:
		return
	var left: float = minigame.get_time_left()
	time_label.text = "%.1f s" % left
	time_label.modulate = Color(1, 0.35, 0.3) if left < 2.0 else Color.WHITE


func _layout() -> void:
	var size := get_viewport().get_visible_rect().size
	var center_x := size.x / 2.0
	if avoid_screen_x >= 0.0:
		center_x = size.x * (0.27 if avoid_screen_x > size.x / 2.0 else 0.73)
	var pos := Vector2(center_x - GAME_RECT.size.x / 2.0, (size.y - GAME_RECT.size.y) / 2.0)
	pos.x = clampf(pos.x, 8.0, maxf(8.0, size.x - GAME_RECT.size.x - 8.0))
	game.position = (pos - GAME_RECT.position).round()
	# The notice goes on the same side, so the man and the hooked fish stay visible.
	var half_w := (notice.offset_right - notice.offset_left) / 2.0
	var notice_x := clampf(center_x, half_w + 8.0, maxf(half_w + 8.0, size.x - half_w - 8.0))
	notice.anchor_left = notice_x / size.x
	notice.anchor_right = notice.anchor_left


func _on_fish_caught() -> void:
	_show_notice(true)


func _on_fish_escaped() -> void:
	_show_notice(false)


func _show_notice(caught: bool) -> void:
	# Emitted first: PlayerHook reacts, and PlayerRow adds a caught fish to the collection,
	# so the count below already includes it.
	result.emit(caught)
	var fish_name: String = fish.item_name if fish else "fish"
	var text := "The fish got away..."
	if caught:
		var article := "an" if fish_name.substr(0, 1).to_lower() in ["a", "e", "i", "o", "u"] else "a"
		text = "You caught %s %s!" % [article, fish_name]
		var collection := get_tree().get_first_node_in_group("fish_collection")
		if collection and fish:
			text += "\n%s in your collection: %d" % [fish_name, collection.get_count(fish)]
	notice_label.text = text
	notice_icon.texture = fish.icon if caught and fish else null
	notice_icon.visible = notice_icon.texture != null
	game.hide()
	hint.hide()
	notice.show()
	# Connected (not awaited) so nothing runs if the pop-up is already gone.
	# Not processed while the game is paused (e.g. the Collection screen is open).
	get_tree().create_timer(notice_time, false).timeout.connect(_close.bind(caught))


func _close(caught: bool) -> void:
	closed.emit(caught)
	queue_free()
