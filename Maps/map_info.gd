extends Node

## Tells the other nodes which map this scene is (its res://Maps/mapN.tres): the FishSpawner
## (which fish, how many), FishCollection (where catches are saved), FishHUD, the Collection
## screen and MapTimer. Put one MapInfo node in every map scene.
##
## Other scripts use:  Maps.current(get_tree())   (const Maps = preload("res://Maps/maps.gd"))

## This map's settings (a res://Maps/mapN.tres).
@export var map_config: Resource


func _enter_tree() -> void:
	add_to_group("map_info")
