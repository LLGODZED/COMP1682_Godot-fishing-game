extends Node2D

## An obstacle under water (since 2026-11-24): an old boot, an old shoe or an old tire in the
## water (pictures in res://3 Objects/Obstacles/, made by tools/make_obstacles.gd). The map's
## ObstacleSpawner puts them in the water once, when the map starts; they stay all round.
## If the fishing bait touches one, the hook gets stuck (PlayerHook `snagged`): for 2 seconds,
## then he pulls the line out and the player has to cast again. Fish swim in front of them (they
## do not stop the fish).
##
## Other nodes find them with:  get_tree().get_nodes_in_group("obstacles")

## The kinds: id -> [name used in the notice, picture].
const KINDS := {
	"boot": ["old boot", preload("res://3 Objects/Obstacles/boot.png")],
	"shoe": ["old shoe", preload("res://3 Objects/Obstacles/shoe.png")],
	"tire": ["old tire", preload("res://3 Objects/Obstacles/tire.png")],
}

## How far it rocks gently up and down in the water (picture pixels; 1 = 2 screen pixels).
@export var bob_height := 1.0
## Seconds for one rock up and down.
@export var bob_time := 3.0

## "boot", "shoe" or "tire" (set_kind()).
var kind := "boot"
var _t := 0.0
var _image: Image

@onready var sprite: Sprite2D = $Sprite2D


func _enter_tree() -> void:
	add_to_group("obstacles")


## Make it an old boot, shoe or tire (before or after it is added to the map).
func set_kind(id: String) -> void:
	kind = id if KINDS.has(id) else "boot"
	if is_node_ready():
		_apply()


func _ready() -> void:
	_t = randf() * bob_time   # they do not all rock together
	_apply()


func _apply() -> void:
	sprite.texture = KINDS[kind][1]
	_image = sprite.texture.get_image()


## "old boot", "old shoe" or "old tire".
func display_name() -> String:
	return KINDS[kind][0]


## The picture's box on the screen (world pixels).
func hit_rect() -> Rect2:
	var r := sprite.get_rect()
	var a := sprite.to_global(r.position)
	var b := sprite.to_global(r.end)
	return Rect2(Vector2(minf(a.x, b.x), minf(a.y, b.y)), (b - a).abs())


## True if the world rectangle `area` (the bait) touches the obstacle itself - one of the
## picture's pixels, not just the empty corners of its box.
func touches(area: Rect2) -> bool:
	if _image == null or not area.intersects(hit_rect()):
		return false
	var a := sprite.to_local(area.position)
	var b := sprite.to_local(area.end)
	var size := Vector2(_image.get_size())
	var from := Vector2(minf(a.x, b.x), minf(a.y, b.y)) + size / 2.0   # the sprite is centred
	var to := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + size / 2.0
	for y in range(maxi(0, floori(from.y)), mini(int(size.y), ceili(to.y))):
		for x in range(maxi(0, floori(from.x)), mini(int(size.x), ceili(to.x))):
			var px := int(size.x) - 1 - x if sprite.flip_h else x
			if _image.get_pixel(px, y).a > 0.5:
				return true
	return false


func _process(delta: float) -> void:
	_t += delta
	# Whole picture pixels only, so it stays sharp.
	sprite.position.y = roundf(sin(_t / bob_time * TAU) * bob_height)
