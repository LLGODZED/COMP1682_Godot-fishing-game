extends Sprite2D

## Fish moves up and down at random, but always stays inside the bar.
## Limits are the fish's centre Y in the parent's coordinates
## (the bar picture spans Y 0..412, its water 9..403; minus a little and half the fish).
@export var min_y := 26.0
@export var max_y := 386.0
## Chance per timer tick that the fish picks a new spot.
@export var move_chance := 0.35
@export var min_move_time := 0.4
@export var max_move_time := 1.0

var tween: Tween

func _ready() -> void:
	randomize()
	position.y = clamp(position.y, min_y, max_y)

func _on_timer_timeout() -> void:
	if randf() > move_chance:
		return
	var target_y := randf_range(min_y, max_y)
	if tween:
		tween.kill()
	tween = create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(self, "position:y", target_y, randf_range(min_move_time, max_move_time))

func stop() -> void:
	if tween:
		tween.kill()
