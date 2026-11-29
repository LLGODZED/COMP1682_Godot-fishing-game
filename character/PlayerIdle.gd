class_name PlayerIdle
extends Node2D

## The man standing in the boat, waiting with his fishing line in the water.
## Plays the "Idle" animation (SteamMan_fish.png).
##
## Must be placed ABOVE the Boat node in the scene tree, so Body is drawn first
## (behind the boat: his legs are hidden by the hull and he stands inside it).
## Front has z_index 1, so it is drawn after the boat: it holds only the part of the
## fishing line that hangs over the side of the boat (SteamMan_fish_front.png),
## so the line goes over the hull into the water instead of behind it.

@onready var body: AnimatedSprite2D = $Body
@onready var front: Sprite2D = $Front


func _ready() -> void:
	body.frame_changed.connect(_sync_front)
	_sync_front()


## Show the man and start the Idle animation.
func start() -> void:
	show()
	body.play(&"Idle")
	_sync_front()


## Stop the animation and hide the man.
func stop() -> void:
	body.stop()
	hide()


# Keep the line in front of the boat on the same frame as the body.
func _sync_front() -> void:
	front.frame = clampi(body.frame, 0, front.hframes - 1)
