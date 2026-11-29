extends RigidBody2D

## Green catch bar. Hold the "pull" keys (Space / Up by default, see res://scripts/keys.gd and
## the main menu's Settings), the left mouse button or touch to rise, release to fall.
## Moved by script (body is frozen as kinematic) so it can never leave the bar.

const Keys = preload("res://scripts/keys.gd")

@export var lift := 1400.0      # upward acceleration while pressing
@export var gravity := 900.0    # downward acceleration when released
@export var max_speed := 450.0
@export var bounce := 0.3       # how much speed is kept when hitting top/bottom
## Limits for this body's centre Y, in the bar's local coordinates
## (the water of the bar picture is -197..197, the green bar is 160 px tall: at +-117 it touches
## the water's top or bottom exactly).
@export var min_y := -117.0
@export var max_y := 117.0

var speed := 0.0

func _ready() -> void:
	Keys.ensure()
	freeze = true
	freeze_mode = RigidBody2D.FREEZE_MODE_KINEMATIC
	lock_rotation = true

func _is_pressing() -> bool:
	return Input.is_action_pressed(&"pull") \
		or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)

func _physics_process(delta: float) -> void:
	var accel := -lift if _is_pressing() else gravity
	speed = clamp(speed + accel * delta, -max_speed, max_speed)
	position.y += speed * delta
	if position.y < min_y:
		position.y = min_y
		speed = -speed * bounce
	elif position.y > max_y:
		position.y = max_y
		speed = -speed * bounce
