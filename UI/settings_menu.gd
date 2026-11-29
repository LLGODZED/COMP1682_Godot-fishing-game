extends Control

## Settings screen (main menu > Settings, and Settings in the Paused menu of a map), two tabs:
## - Keys: every key of the game with what it does ("Row left: A, Left"). Click a key, then press
##   the new key for it (Esc keeps the old key). Two actions of the boat cannot share a key: the
##   action that had the new key gets the old key instead (they swap).
## - Audio: sliders for the master volume (all the sound), the sound effects (SFX: rowing, the
##   line, the bite, the reel; since 2026-11-24) and the music volume of the main menu and of
##   every map, and the sound output device (res://scripts/audio_settings.gd). A change is heard
##   at once (moving the SFX slider plays a short sound effect at the new volume). Opened from the
##   Paused menu of a map it shows only the master volume, the SFX and that map's music
##   (open(track)).
## The changes are kept only with Save settings:
## - Save settings: save the keys and the sound (user://settings.cfg) and go back to the main menu
##   (or to "Paused"). The game uses them at once.
## - Return to default settings: put the default keys and sound back and save them (stays open).
## - Cancel: forget the changes (also the sound you were trying) and go back.
## - Esc: asks "Save settings" or "Return to default settings" (Esc again: back to the settings).

## The screen has closed (the main menu or "Paused" shows its buttons again). `saved`: Save settings.
signal closed(saved: bool)

const Keys = preload("res://scripts/keys.gd")
const AudioSettings = preload("res://scripts/audio_settings.gd")

const MusicPlayer = preload("res://scripts/music_player.gd")

const FOCUS_COLOR := Color(1, 0.843137, 0.411765)
const KEYS_HELP := "Keys: click a key, then press the new key for it."
const AUDIO_HELP := "Audio: drag a slider (or Left / Right). Up / Down: the next slider."
## Played when the SFX slider is moved, so the new volume can be heard (also while paused).
const SFX_PREVIEW := preload("res://Sounds/SFX/bite.wav")
## Seconds between two of those sounds while the slider is being dragged.
const SFX_PREVIEW_GAP := 0.3
## The rows of the Audio tab before the music: [id, name shown].
const SOUND_ROWS := [["master", "Master volume"], ["sfx", "Sound effects (SFX)"]]

@onready var tab_keys: Button = %TabKeys
@onready var tab_audio: Button = %TabAudio
@onready var help: Label = %Help
@onready var keys_grid: GridContainer = %Keys
@onready var keys_info: Label = %Info
@onready var audio_page: Control = %AudioPage
@onready var audio_grid: GridContainer = %Audio
@onready var device_button: OptionButton = %Device
@onready var status: Label = %Status
@onready var save_button: Button = %SaveSettings
@onready var default_button: Button = %DefaultSettings
@onready var cancel_button: Button = %Cancel
@onready var esc_dialog: Control = %EscDialog
@onready var dialog_save_button: Button = %DialogSave
@onready var dialog_default_button: Button = %DialogDefault

## The keys being edited: action -> [key, key]. Used by the game only after Save settings.
var binds := {}
## The sound being edited: {"master": 0..1, "sfx": 0..1, "menu": 0..1, "map1": ..., "device": "Default"}.
## Heard at once (AudioSettings.apply), kept only after Save settings.
var audio := {}
## How many times moving the SFX slider played its sound (also counted with no sound device).
var sfx_previews := 0

var _key_buttons := {}   # action -> [Button, Button]
var _waiting := {}       # {"action": ..., "slot": 0 or 1} while waiting for a new key
var _sliders := {}       # "master" / track id -> HSlider
var _audio_rows := {}    # "master" / track id -> [Label, HSlider, Label]
var _audio_at_open := {} # the sound when the screen was opened (Cancel puts it back)
var _only_track := ""    # opened from a map: only the master volume, the SFX and this map's music
var _filling := false    # setting the sliders from code (no "changed" message)
var _preview: AudioStreamPlayer   # the SFX slider's sound
var _preview_wait := 0.0          # seconds until the SFX slider may play it again


func _ready() -> void:
	Keys.ensure()
	AudioSettings.ensure()
	save_button.pressed.connect(save_settings)
	default_button.pressed.connect(return_to_default)
	cancel_button.pressed.connect(cancel)
	dialog_save_button.pressed.connect(save_settings)
	dialog_default_button.pressed.connect(return_to_default)
	var tabs := ButtonGroup.new()
	tab_keys.button_group = tabs
	tab_audio.button_group = tabs
	tab_keys.pressed.connect(show_tab.bind("keys"))
	tab_audio.pressed.connect(show_tab.bind("audio"))
	device_button.item_selected.connect(_on_device_selected)
	_preview = AudioStreamPlayer.new()
	_preview.name = "SfxPreview"
	_preview.stream = SFX_PREVIEW
	_preview.bus = AudioSettings.SFX_BUS
	_preview.process_mode = Node.PROCESS_MODE_ALWAYS   # heard in the Paused menu too
	_preview.add_to_group("sfx_players")   # stopped before the game quits (MusicPlayer.quit_game)
	add_child(_preview)
	_build_rows()
	_build_audio_rows()
	binds = Keys.current()
	audio = AudioSettings.current()
	_refresh()
	esc_dialog.hide()
	# While the Esc question is open the keyboard focus stays on its two buttons (the arrow
	# keys or Tab must not reach Cancel behind it).
	_keep_focus_between(dialog_save_button, dialog_default_button)


func _process(delta: float) -> void:
	_preview_wait = maxf(0.0, _preview_wait - delta)


func _keep_focus_between(top: Button, bottom: Button) -> void:
	for b in [top, bottom]:
		var other: Button = bottom if b == top else top
		b.focus_neighbor_left = b.get_path_to(b)
		b.focus_neighbor_right = b.get_path_to(b)
		b.focus_neighbor_top = b.get_path_to(top)
		b.focus_neighbor_bottom = b.get_path_to(bottom)
		b.focus_next = b.get_path_to(other)
		b.focus_previous = b.get_path_to(other)


## Show the screen with the keys and the sound the game uses now, on the Keys tab.
## only_track: opened from a map ("map1"...): the Audio tab shows only the master volume, the
## sound effects and that map's music. "" = everything (the main menu).
func open(only_track := "") -> void:
	binds = Keys.current()
	audio = AudioSettings.current()
	_audio_at_open = audio.duplicate()
	_only_track = only_track
	_waiting = {}
	esc_dialog.hide()
	status.text = ""
	for id in _audio_rows:
		var shown: bool = only_track == "" or id == "master" or id == "sfx" or id == only_track
		for c in _audio_rows[id]:
			(c as Control).visible = shown
	_fill_devices()
	_refresh()
	show()
	show_tab("keys")


## Show the Keys tab ("keys") or the Audio tab ("audio").
func show_tab(tab: String) -> void:
	var on_audio := tab == "audio"
	if not _waiting.is_empty():
		_waiting = {}   # it was waiting for a new key: that key is not changed
		status.text = "Not changed."
		_refresh()
	tab_keys.set_pressed_no_signal(not on_audio)
	tab_audio.set_pressed_no_signal(on_audio)
	keys_grid.visible = not on_audio
	keys_info.visible = not on_audio
	audio_page.visible = on_audio
	help.text = AUDIO_HELP if on_audio else KEYS_HELP
	if not visible:
		return
	if on_audio:
		(_sliders["master"] as HSlider).grab_focus()
	else:
		(_key_buttons[Keys.ACTIONS[0]["action"]][0] as Button).grab_focus()


## The tab shown now: "keys" or "audio".
func current_tab() -> String:
	return "audio" if audio_page.visible else "keys"


## The slider of "master", "sfx" or of a music track ("menu", "map1"...).
func slider(id: String) -> HSlider:
	return _sliders.get(id)


## The button of an action's key (slot 0 = first key, 1 = second key).
func key_button(action: StringName, slot: int) -> Button:
	return _key_buttons[action][slot]


## True while it waits for the new key of an action.
func is_waiting() -> bool:
	return not _waiting.is_empty()


## Start changing a key: the next key pressed becomes the key of this action.
func start_waiting(action: StringName, slot: int) -> void:
	_waiting = {"action": action, "slot": slot}
	_refresh()
	key_button(action, slot).text = "Press a key..."
	status.text = "Press the new key for \"%s\"   (Esc: keep the old key)" % Keys.label_of(action)


## Give an action a new key (slot 0 or 1). An action of the same group that had this key gets
## the old key instead. Returns false (and says why) if that would leave it with no key at all.
func set_key(action: StringName, slot: int, code: int) -> bool:
	_waiting = {}
	if Keys.RESERVED.has(code):
		status.text = "Esc cannot be used: it pauses the game."
		_refresh()
		return false
	var old: int = binds[action][slot]
	var group := Keys.group_of(action)
	var swapped := ""
	for a in binds:
		if Keys.group_of(a) != group:
			continue
		for s in 2:
			if (a == action and s == slot) or binds[a][s] != code:
				continue
			binds[a][s] = old
			if a != action and binds[a][0] == KEY_NONE and binds[a][1] == KEY_NONE:
				binds[a][s] = code   # undo: that action would have no key left
				status.text = "%s is the only key of \"%s\". Pick another key." \
					% [Keys.key_name(code), Keys.label_of(a)]
				_refresh()
				return false
			if a != action:
				swapped = "   \"%s\" now has %s." % [Keys.label_of(a), Keys.key_name(old)]
	binds[action][slot] = code
	status.text = "\"%s\": %s.%s   (Save settings to keep it)" % [Keys.label_of(action), Keys.key_name(code), swapped]
	_refresh()
	return true


## Set a volume (0..1) of "master", "sfx" or a music track: heard at once, kept with Save settings.
## The SFX volume also plays a short sound effect so it can be heard (at most every 0.3 s).
func set_volume(id: String, value: float) -> void:
	audio[id] = clampf(value, 0.0, 1.0)
	AudioSettings.apply(audio)
	_refresh_audio()
	if not _filling:
		status.text = "%s: %d%%   (Save settings to keep it)" % [_audio_name(id), roundi(audio[id] * 100.0)]
		if id == "sfx" and _preview_wait <= 0.0:
			_preview_wait = SFX_PREVIEW_GAP
			sfx_previews += 1
			if MusicPlayer.has_sound_device():
				_preview.play()


## Choose the sound output device by its name ("Default"...).
func set_device(device: String) -> void:
	audio["device"] = device
	AudioSettings.apply(audio)
	_refresh_audio()
	status.text = "Output device: %s   (Save settings to keep it)" % device


## Save settings: save and use the keys and the sound, then go back to the main menu.
func save_settings() -> void:
	_waiting = {}
	Keys.save(binds)
	AudioSettings.save(audio)
	_audio_at_open = audio.duplicate()
	esc_dialog.hide()
	hide()
	closed.emit(true)


## Return to default settings: the default keys and sound, saved and used at once. The screen
## stays open. Opened from a map (open(track)), only the sound it shows goes back to default
## (master volume, sound effects, that map's music, the output device): the other music volumes
## stay.
func return_to_default() -> void:
	_waiting = {}
	binds = Keys.defaults()
	Keys.save(binds)
	var d := AudioSettings.defaults()
	if _only_track == "":
		audio = d
	else:
		for id in ["master", "sfx", _only_track, "device"]:
			audio[id] = d[id]
	AudioSettings.save(audio)
	_audio_at_open = audio.duplicate()
	esc_dialog.hide()
	_fill_devices()
	_refresh()
	status.text = "The default keys and sound are back (saved)."
	save_button.grab_focus()


## Cancel: forget the changes (the sound goes back to how it was) and go back to the main menu.
func cancel() -> void:
	_waiting = {}
	binds = Keys.current()
	if not _audio_at_open.is_empty():
		AudioSettings.apply(_audio_at_open)
	audio = AudioSettings.current()
	esc_dialog.hide()
	hide()
	closed.emit(false)


func _input(event: InputEvent) -> void:
	# Waiting for a new key: the next key press is the new key (before the buttons see it).
	if not visible or _waiting.is_empty():
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	get_viewport().set_input_as_handled()
	var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if code == KEY_ESCAPE:
		_waiting = {}
		status.text = "Not changed."
		_refresh()
		return
	set_key(_waiting["action"], _waiting["slot"], code)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if esc_dialog.visible:
		esc_dialog.hide()   # back to the settings
		show_tab(current_tab())
	else:
		esc_dialog.show()
		dialog_save_button.grab_focus()


func _build_rows() -> void:
	for header in ["", "Key", "Other key"]:
		var label := Label.new()
		label.text = header
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 14)
		label.modulate = Color(1, 1, 1, 0.7)
		keys_grid.add_child(label)
	for a in Keys.ACTIONS:
		var action: StringName = a["action"]
		var label := Label.new()
		label.name = String(action)
		label.text = a["label"]
		label.custom_minimum_size = Vector2(250, 0)
		label.add_theme_font_size_override("font_size", 20)
		label.add_theme_constant_override("outline_size", 4)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		keys_grid.add_child(label)
		var buttons := []
		for slot in 2:
			var button := Button.new()
			button.name = "%s_%d" % [action, slot + 1]
			button.custom_minimum_size = Vector2(170, 40)
			button.add_theme_font_size_override("font_size", 20)
			button.pressed.connect(start_waiting.bind(action, slot))
			keys_grid.add_child(button)
			buttons.append(button)
		_key_buttons[action] = buttons


# One row per volume: its name, a slider (0..100 %) and the value.
func _build_audio_rows() -> void:
	var rows := SOUND_ROWS.duplicate()
	rows.append_array(AudioSettings.tracks())
	for r in rows:
		var id: String = r[0]
		var label := Label.new()
		label.name = "%s_label" % id
		label.text = r[1]
		label.custom_minimum_size = Vector2(220, 0)
		label.add_theme_font_size_override("font_size", 20)
		label.add_theme_constant_override("outline_size", 4)
		var s := HSlider.new()
		s.name = "%s_slider" % id
		s.min_value = 0
		s.max_value = 100
		s.step = 1
		s.custom_minimum_size = Vector2(320, 32)
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		s.value_changed.connect(func(v: float): set_volume(id, v / 100.0))
		# The slider that Left / Right changes: its name turns gold (and the slider gets a frame).
		s.focus_entered.connect(func(): label.add_theme_color_override("font_color", FOCUS_COLOR))
		s.focus_exited.connect(func(): label.remove_theme_color_override("font_color"))
		var value := Label.new()
		value.name = "%s_value" % id
		value.custom_minimum_size = Vector2(64, 0)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.add_theme_font_size_override("font_size", 20)
		value.add_theme_constant_override("outline_size", 4)
		audio_grid.add_child(label)
		audio_grid.add_child(s)
		audio_grid.add_child(value)
		_sliders[id] = s
		_audio_rows[id] = [label, s, value]


func _fill_devices() -> void:
	device_button.clear()
	var devices := AudioSettings.device_list()
	for d in devices:
		device_button.add_item(d)
	var at := devices.find(String(audio.get("device", "Default")))
	device_button.select(maxi(at, 0))


func _on_device_selected(index: int) -> void:
	set_device(device_button.get_item_text(index))


func _audio_name(id: String) -> String:
	return (_audio_rows[id][0] as Label).text if _audio_rows.has(id) else id


func _refresh() -> void:
	for action in _key_buttons:
		for slot in 2:
			var code: int = binds.get(action, [KEY_NONE, KEY_NONE])[slot]
			(_key_buttons[action][slot] as Button).text = Keys.key_name(code)
	_refresh_audio()


func _refresh_audio() -> void:
	_filling = true
	for id in _sliders:
		var v := clampf(float(audio.get(id, AudioSettings.DEFAULT_MUSIC)), 0.0, 1.0)
		(_sliders[id] as HSlider).set_value_no_signal(roundf(v * 100.0))
		(_audio_rows[id][2] as Label).text = "%d%%" % roundi(v * 100.0)
	_filling = false
