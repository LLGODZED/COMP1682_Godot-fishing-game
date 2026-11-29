## The game's controls (key binds). Each action has up to 2 keys. The Settings screen in the
## main menu shows them and lets you change them; they are saved to `settings_path`.
## The actions are made here when the game starts (not in Project Settings > Input Map), so
## call Keys.ensure() before reading them (every script that uses them does it in _ready).
## Esc (Godot's ui_cancel) is fixed: pause / close / back. The left mouse button also pulls.
##
## Use it from other scripts with:  const Keys = preload("res://scripts/keys.gd")

## Where the key binds are saved (user:// is the game's own save folder). Tests point this to a
## test file before anything else runs, so they never read or write the real one.
static var settings_path := "user://settings.cfg"

## Every action, in the order the Settings screen shows them: its name in the game, what the
## Settings screen calls it, its 2 default keys (physical keys, KEY_NONE = no key) and its group.
## Two actions of the same group cannot share a key; "pull" is only used in the Fishing action
## pop-up, so it may use the same keys as the boat.
const ACTIONS := [
	{"action": &"row_left", "label": "Row left", "keys": [KEY_A, KEY_LEFT], "group": "boat"},
	{"action": &"row_right", "label": "Row right", "keys": [KEY_D, KEY_RIGHT], "group": "boat"},
	{"action": &"fish", "label": "Start fishing / reel in", "keys": [KEY_F, KEY_SPACE], "group": "boat"},
	{"action": &"line_down", "label": "Line down", "keys": [KEY_S, KEY_DOWN], "group": "boat"},
	{"action": &"line_up", "label": "Line up", "keys": [KEY_W, KEY_UP], "group": "boat"},
	{"action": &"collection", "label": "Fish Collection", "keys": [KEY_C, KEY_NONE], "group": "boat"},
	{"action": &"pull", "label": "Pull the fish (hold)", "keys": [KEY_SPACE, KEY_UP], "group": "pull"},
]

## Keys that cannot be used for an action (Esc is pause / back).
const RESERVED := [KEY_ESCAPE]


## Make the actions (once per game run) with the saved keys, or the default keys.
static func ensure() -> void:
	if not InputMap.has_action(ACTIONS[0]["action"]):
		apply(load_saved())


## The default keys: action -> [key, key].
static func defaults() -> Dictionary:
	var binds := {}
	for a in ACTIONS:
		binds[a["action"]] = (a["keys"] as Array).duplicate()
	return binds


## The keys the game uses now: action -> [key, key].
static func current() -> Dictionary:
	ensure()
	var binds := {}
	for a in ACTIONS:
		var keys := []
		for ev in InputMap.action_get_events(a["action"]):
			if ev is InputEventKey and keys.size() < 2:
				keys.append(_code(ev))
		while keys.size() < 2:
			keys.append(KEY_NONE)
		binds[a["action"]] = keys
	return binds


## The saved keys (the default keys for anything not saved, or a damaged/missing file).
static func load_saved() -> Dictionary:
	var binds := defaults()
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) != OK:
		return binds
	for a in ACTIONS:
		# The file can have other parts too ([audio]); a missing key is not an error.
		if not cfg.has_section_key("keys", String(a["action"])):
			continue
		var saved: Variant = cfg.get_value("keys", String(a["action"]))
		if saved is Array and saved.size() == 2:
			var keys := [int(saved[0]), int(saved[1])]
			if keys.any(func(k): return k != KEY_NONE and not RESERVED.has(k)):
				binds[a["action"]] = keys.map(func(k): return KEY_NONE if RESERVED.has(k) else k)
	return binds


## Use these keys in the game now (action -> [key, key]).
static func apply(binds: Dictionary) -> void:
	for a in ACTIONS:
		var action: StringName = a["action"]
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
		for code in binds.get(action, a["keys"]):
			if int(code) != KEY_NONE:
				var ev := InputEventKey.new()
				ev.physical_keycode = int(code) as Key
				InputMap.action_add_event(action, ev)


## Save these keys to settings_path and use them now. Returns OK or an error code.
static func save(binds: Dictionary) -> int:
	apply(binds)
	var cfg := ConfigFile.new()
	cfg.load(settings_path)   # keep anything else saved there
	for a in ACTIONS:
		cfg.set_value("keys", String(a["action"]), binds.get(a["action"], a["keys"]))
	var err := cfg.save(settings_path)
	if err != OK:
		push_warning("Could not save the settings to %s (error %d)" % [settings_path, err])
	return err


## The name of a key as shown to the player ("A", "Space", "Left"), "-" for no key.
static func key_name(code: int) -> String:
	if code == KEY_NONE:
		return "-"
	var shown := code
	if DisplayServer.get_name() != "headless":
		var on_keyboard := DisplayServer.keyboard_get_keycode_from_physical(code as Key)
		if on_keyboard != KEY_NONE:
			shown = on_keyboard   # the letter printed on this keyboard (AZERTY...)
	return OS.get_keycode_string(shown as Key)


## The keys of an action as text: "A / Left" (or "A or Left" with sep " or ").
static func keys_text(action: StringName, sep := " / ") -> String:
	var names := []
	for code in current().get(action, []):
		if code != KEY_NONE:
			names.append(key_name(code))
	return sep.join(names) if not names.is_empty() else "-"


## The first key of an action as text ("F").
static func first_key(action: StringName) -> String:
	for code in current().get(action, []):
		if code != KEY_NONE:
			return key_name(code)
	return "-"


## The group of an action ("boat" or "pull").
static func group_of(action: StringName) -> String:
	for a in ACTIONS:
		if a["action"] == action:
			return a["group"]
	return ""


## What the Settings screen calls an action ("Row left").
static func label_of(action: StringName) -> String:
	for a in ACTIONS:
		if a["action"] == action:
			return a["label"]
	return String(action)


static func _code(ev: InputEventKey) -> int:
	return ev.physical_keycode if ev.physical_keycode != KEY_NONE else ev.keycode
