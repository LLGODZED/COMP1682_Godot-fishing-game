## Every kind of fish that can be caught, in all maps. Each one is a fish type (FishData, an
## ItemData collectible) in res://Fish/types/ (name, icon, description, how it swims, rare or
## not - edit them in the Inspector). Which fish live in which map is set in
## res://Maps/mapN.tres. Every kind lives in one map only:
## - Map 1: 10 kinds with the first fish pictures (res://1 Fisherman/fish icon/sprites/).
## - Map 2: 15 kinds from res://4 Icons/Saltwater Fish/.
## - Map 3: 15 kinds from res://4 Icons/Freshwater Fish/ (and the Eel).
## 5 kinds of every map are rare fish (`rare` is on in their file).
## To add a new fish: create a fish type in that folder, add it here and to a map's fish_types.
##
## Use it from other scripts with:  const FishTypes = preload("res://Fish/fish_types.gd")

const ALL := [
	# Map 1 (night sea): the first fish pictures. Normal:
	preload("res://Fish/types/common_carp.tres"),
	preload("res://Fish/types/mackerel.tres"),
	preload("res://Fish/types/bream.tres"),
	preload("res://Fish/types/dace.tres"),
	preload("res://Fish/types/perch.tres"),
	# Map 1 rare:
	preload("res://Fish/types/atlantic_salmon.tres"),
	preload("res://Fish/types/northern_pike.tres"),
	preload("res://Fish/types/bonefish.tres"),
	preload("res://Fish/types/napoleon_fish.tres"),
	preload("res://Fish/types/yellow_tang.tres"),
	# Map 2 (day, shipwreck): saltwater fish. Normal:
	preload("res://Fish/types/sardine.tres"),
	preload("res://Fish/types/flounder.tres"),
	preload("res://Fish/types/seabass.tres"),
	preload("res://Fish/types/cod.tres"),
	preload("res://Fish/types/red_snapper.tres"),
	preload("res://Fish/types/clownfish.tres"),
	preload("res://Fish/types/lionfish.tres"),
	preload("res://Fish/types/butterfly_fish.tres"),
	preload("res://Fish/types/grouper.tres"),
	preload("res://Fish/types/barracuda.tres"),
	# Map 2 rare:
	preload("res://Fish/types/swordfish.tres"),
	preload("res://Fish/types/marlin.tres"),
	preload("res://Fish/types/tuna.tres"),
	preload("res://Fish/types/oarfish.tres"),
	preload("res://Fish/types/ocean_sunfish.tres"),
	# Map 3 (noon): freshwater fish. Normal:
	preload("res://Fish/types/minnow.tres"),
	preload("res://Fish/types/bluegill.tres"),
	preload("res://Fish/types/angelfish.tres"),
	preload("res://Fish/types/chub.tres"),
	preload("res://Fish/types/mudskipper.tres"),
	preload("res://Fish/types/smallmouth_bass.tres"),
	preload("res://Fish/types/tigerfish.tres"),
	preload("res://Fish/types/tilapia.tres"),
	preload("res://Fish/types/walleye.tres"),
	preload("res://Fish/types/eel.tres"),
	# Map 3 rare:
	preload("res://Fish/types/catfish.tres"),
	preload("res://Fish/types/koi.tres"),
	preload("res://Fish/types/rainbow_trout.tres"),
	preload("res://Fish/types/largemouth_bass.tres"),
	preload("res://Fish/types/sturgeon.tres"),
]


## The fish type with this id ("bluegill"), or null.
static func by_id(id: String) -> Resource:
	for fish in ALL:
		if id_of(fish) == id:
			return fish
	return null


## Stable id for a fish type (its file name, e.g. "bluegill"). Used as the save key.
static func id_of(fish: Resource) -> String:
	return fish.resource_path.get_file().get_basename()


## True for a rare fish (`rare` is on in its fish type). Rare fish come later and more often
## (see res://Fish/fish_spawner.gd), have a gold outline, and a notice says when one comes in.
static func is_rare(fish: Resource) -> bool:
	return fish != null and bool(fish.get("rare"))
