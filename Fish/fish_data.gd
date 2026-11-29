extends ItemData

## A kind of fish: an ItemData collectible (name, icon, description) plus how often it
## appears and how it swims. Edit the values in the Inspector on the files in res://Fish/types/.
##
## Use it from other scripts with:  const FishData = preload("res://Fish/fish_data.gd")

## How it swims.
##  CRUISE - long straight runs, rarely turns.
##  DART   - quick bursts, then glides and slows right down.
##  WAVE   - swims along waving up and down.
##  AMBUSH - waits almost still, then dashes.
##  BOTTOM - slow along the sea floor, stops now and then to feed.
##  ZIGZAG - small and twitchy: turns and changes depth often.
##  PATROL - swims a short way, pauses, turns back.
##  ROOT   - hangs nose-down over the floor for long spells, slowly bobbing, then shuffles on.
##  GLIDE  - slow and steady, gliding far one way then far back, rising and sinking gently.
##  FLUTTER - quick little hops with stops in between, often flicking back the other way.
## The styles below (VERTICAL .. DEEP) rise and sink smoothly and tilt their nose up or down
## the way they go:
##  VERTICAL - (oarfish) slowly rises and sinks a long way (from min_depth to max_depth),
##             nose tilted about 40 degrees up or down, then hangs level; barely moves sideways.
##  CHARGE   - (swordfish) very fast charges right across the water, then brakes into a slow,
##             wide U-turn (curving down or up) and charges back.
##  LEAP     - (marlin) fast just under the surface, with sharp quick dives and rises.
##  LAPS     - (tuna) fast and steady laps at one depth: a long run, slow down, turn, run back.
##  DRIFT    - (ocean sunfish) floats just under the surface, drifting very slowly, often stops.
##  HOME     - (clownfish) stays at its home spot: short darts out, a look around, back home.
##  HOVER    - (lionfish) almost still, turning around now and then, tiny drifts.
##  FIGURE8  - (butterfly fish) swims in figure-eight loops: two ups and downs for each swing
##             left and right.
##  LURK     - (grouper) sits low near the bottom, barely moving; sometimes a short lunge up.
##  STALK    - (barracuda) holds perfectly still for a long time, then a long fast sprint.
##  CRAWL    - (catfish) creeps along the sea floor, following its shape, with short stops.
##  MEANDER  - (koi) slow, smooth S-curves; speed and depth change gently; gentle U-turns.
##  UPSTREAM - (rainbow trout) faces into a current: drifts back tail first, then swims forward
##             in bursts; seldom turns.
##  JUMP     - (largemouth bass) swims down at its depth, rises fast to just under the
##             surface, then sinks back down.
##  DEEP     - (sturgeon) very long, slow, straight runs along the very bottom; turns only at
##             walls.
enum MoveStyle { CRUISE, DART, WAVE, AMBUSH, BOTTOM, ZIGZAG, PATROL, ROOT, GLIDE, FLUTTER,
	VERTICAL, CHARGE, LEAP, LAPS, DRIFT, HOME, HOVER, FIGURE8, LURK, STALK,
	CRAWL, MEANDER, UPSTREAM, JUMP, DEEP }

## A rare fish (5 in every map): it comes into the map only after 3:00 of a round (round time),
## every 30 seconds (a normal fish comes every minute from the start); it has a gold outline,
## and a notice "Rare fish spawn" says when one comes in. See res://Fish/fish_spawner.gd.
@export var rare := false
## How often this fish is picked for the fish already in the water when a map starts
## (only if the map's start_fish is more than 0; 2 = twice as often as 1).
@export var spawn_rate := 1.0
## How it swims (see above).
@export var move_style: MoveStyle = MoveStyle.CRUISE
## Normal swimming speed (world pixels per second).
@export var swim_speed := 24.0
## Depth it likes: 0 = just under the surface, 1 = just above the sea floor.
@export_range(0.0, 1.0) var min_depth := 0.1
@export_range(0.0, 1.0) var max_depth := 0.9
## WAVE, GLIDE, FLUTTER, ROOT, DRIFT, HOVER and MEANDER: how far it moves up and down
## (pixels) and how fast. FIGURE8: how high its loops go (wave_speed is not used).
@export var wave_height := 8.0
@export var wave_speed := 3.0
