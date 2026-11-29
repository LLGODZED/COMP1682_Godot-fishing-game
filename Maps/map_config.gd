extends Resource

## One fishing map: its scene, the kinds of fish that live there, how many fish swim at once,
## when the fish come and how long a round lasts. Edit res://Maps/map1.tres, map2.tres,
## map3.tres in the Inspector.
##
## Use it from other scripts with:  const MapConfig = preload("res://Maps/map_config.gd")

## Id used as the save key, e.g. "map1". Do not change it after you have caught fish there.
@export var map_id := "map1"
## Name shown in the main menu, the counter and the Collection screen.
@export var display_name := "Map 1"
## The map's scene.
@export_file("*.tscn") var scene_path := ""
## The kinds of fish in this map (Map 1: 10, Map 2 and Map 3: 15). The ones with `rare` on in
## their fish type are the map's rare fish (5 per map).
@export var fish_types: Array[ItemData] = []
## Most fish swimming at once. When the water is full, a fish that is due waits for room.
@export var max_fish := 15
## Fish already swimming when the map starts (0 = the map starts with no fish).
@export var start_fish := 0
## Every normal kind of fish comes in once every this many seconds (60 = every minute). In the
## first minute they come one after another, so they do not all come at once.
@export var normal_interval := 60.0
## The rare fish come only after this many seconds of the round (180 = after 3:00).
@export var rare_start_time := 180.0
## Then every rare kind comes in once every this many seconds (30).
@export var rare_interval := 30.0
## Obstacles (old boots, shoes and tires) put in the water at random spots when the map starts
## (res://Obstacles/obstacle_spawner.gd): Map 1 6, Map 2 8, Map 3 10. The bait gets stuck on them.
@export var obstacle_count := 8
## The background music of this map (res://Sounds/Music/). It loops until the map is finished
## or the player leaves the map (res://scripts/music_player.gd).
@export var music: AudioStream
## Seconds in one round (480 = 8 minutes). When it runs out: "Time's Up, You Fail".
@export var time_limit := 480.0
## How much the Fishing action meter fills every 0.2 s while the fish is in the green bar
## (it starts at 30 of 100; 4 = full in 3.6 s at best). Higher = easier.
@export var catch_gain_per_tick := 4.0
## How much it drops every 0.2 s while the fish is outside the green bar. Lower = easier.
@export var catch_loss_per_tick := 2.0
