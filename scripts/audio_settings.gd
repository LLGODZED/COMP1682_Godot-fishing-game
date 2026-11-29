## The game's sound settings (Settings > Audio):
## - master: the volume of everything (the Master audio bus: the music and the sound effects), 0..1,
## - sfx: the volume of the sound effects (rowing, the line, the bite, the reel; since 2026-11-24),
##   0..1: the "SFX" audio bus, made here at run time (it sends to Master),
## - the music volume of each place: "menu" (the main menu) and every map ("map1", "map2", "map3";
##   from res://Maps/maps.gd), 0..1,
## - device: the sound output device ("Default" = the computer's default). Godot sends all of its
##   sound to one device, so this is the device of the music and of the sound effects.
## They are saved with the keys, in the same file (Keys.settings_path, user://settings.cfg),
## section [audio]. The music players (res://scripts/music_player.gd, group "music_players")
## ask music_volume() for their volume; apply() tells them when it changes. The sound effects
## (res://character/boat_sounds.gd) play on the "SFX" bus, whose volume apply() sets.
##
## Use it from other scripts with:  const AudioSettings = preload("res://scripts/audio_settings.gd")

const Keys = preload("res://scripts/keys.gd")
const Maps = preload("res://Maps/maps.gd")

## Volumes of a new game (0..1).
const DEFAULT_MASTER := 0.8
const DEFAULT_MUSIC := 0.8
const DEFAULT_SFX := 0.8
const MENU_TRACK := "menu"
## The audio bus of the sound effects.
const SFX_BUS := &"SFX"

static var _values := {}
static var _loaded := false


## The music tracks that have their own volume, in Settings order: [id, name shown].
static func tracks() -> Array:
	var list := [[MENU_TRACK, "Main menu music"]]
	for m in Maps.ALL:
		list.append([m.map_id, "%s music" % String(m.display_name).get_slice(" - ", 0)])
	return list


## Load the saved settings and use them (once per game run).
static func ensure() -> void:
	if not _loaded:
		apply(load_saved())


## The default settings: {"master": 0.8, "sfx": 0.8, "device": "Default", "menu": 0.8, "map1": 0.8, ...}.
static func defaults() -> Dictionary:
	var values := {"master": DEFAULT_MASTER, "sfx": DEFAULT_SFX, "device": "Default"}
	for t in tracks():
		values[t[0]] = DEFAULT_MUSIC
	return values


## The settings the game uses now (a copy).
static func current() -> Dictionary:
	ensure()
	return _values.duplicate()


## The saved settings (the defaults for anything not saved, or a damaged/missing file).
static func load_saved() -> Dictionary:
	var values := defaults()
	var cfg := ConfigFile.new()
	if cfg.load(Keys.settings_path) != OK:
		return values
	for key in values:
		if not cfg.has_section_key("audio", key):
			continue
		var saved: Variant = cfg.get_value("audio", key)
		if key == "device":
			values[key] = String(saved) if saved is String else "Default"
		elif saved is float or saved is int:
			values[key] = clampf(float(saved), 0.0, 1.0)
	return values


## Use these settings now (also while the Settings screen is open, so a slider is heard at once,
## and while the game is paused): the master volume, the sound effects volume (the SFX bus), the
## output device, and every music player's volume.
static func apply(values: Dictionary) -> void:
	_loaded = true
	_values = defaults()
	for key in values:
		if _values.has(key):
			_values[key] = values[key]
	var master := clampf(float(_values["master"]), 0.0, 1.0)
	var bus := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(master, 0.0001)))
	AudioServer.set_bus_mute(bus, master <= 0.0)
	var sfx := clampf(float(_values["sfx"]), 0.0, 1.0)
	var sfx_bus := sfx_bus_index()
	AudioServer.set_bus_volume_db(sfx_bus, linear_to_db(maxf(sfx, 0.0001)))
	AudioServer.set_bus_mute(sfx_bus, sfx <= 0.0)
	var device := String(_values["device"])
	if not device_list().has(device):
		device = "Default"
	if AudioServer.output_device != device:
		AudioServer.output_device = device
	var tree := Engine.get_main_loop() as SceneTree
	if tree:
		tree.call_group("music_players", "refresh_volume")


## Save these settings to Keys.settings_path (the keys there stay) and use them now.
## Returns OK or an error code.
static func save(values: Dictionary) -> int:
	apply(values)
	var cfg := ConfigFile.new()
	cfg.load(Keys.settings_path)   # keep the keys saved there
	for key in _values:
		cfg.set_value("audio", key, _values[key])
	var err := cfg.save(Keys.settings_path)
	if err != OK:
		push_warning("Could not save the sound settings to %s (error %d)" % [Keys.settings_path, err])
	return err


## The music volume (0..1) of a track ("menu", "map1"...).
static func music_volume(track: String) -> float:
	ensure()
	return clampf(float(_values.get(track, DEFAULT_MUSIC)), 0.0, 1.0)


## The master volume (0..1).
static func master_volume() -> float:
	ensure()
	return clampf(float(_values["master"]), 0.0, 1.0)


## The sound effects volume (0..1).
static func sfx_volume() -> float:
	ensure()
	return clampf(float(_values["sfx"]), 0.0, 1.0)


## The index of the "SFX" audio bus. The project has no bus layout file, so it is made here (at
## the end, sending to Master) the first time it is needed; it stays for the whole game run.
static func sfx_bus_index() -> int:
	var i := AudioServer.get_bus_index(SFX_BUS)
	if i < 0:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, SFX_BUS)
		AudioServer.set_bus_send(i, &"Master")
	return i


## The sound output devices of this computer ("Default" first).
static func device_list() -> PackedStringArray:
	var list := AudioServer.get_output_device_list()
	if not list.has("Default"):
		list.insert(0, "Default")
	return list
