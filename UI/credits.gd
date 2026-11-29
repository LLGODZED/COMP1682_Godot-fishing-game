extends Control

## The Credits screen of the main menu (UI/Credits.tscn, the node %Credits in main.tscn).
## Two tabs:
## - "Credits": who made the game and where every picture, music track and sound comes from
##   (the list ENTRIES below).
## - "Licences": the licence texts the game must show: the Godot Engine's MIT licence, the
##   Godot logo's licence (the game's icon) and the licences of the parts of Godot made by
##   others (read from the engine itself, so they always match the Godot version).
## Up / Down, Page Up / Page Down, Home / End and the mouse wheel scroll the text; Left / Right
## switch the tab; Esc or Back closes it (signal `closed`).
## A new picture, music track or sound in the game needs an entry here: tests/test_credits.gd
## checks that every picture and sound the game uses is in the folder or file of an entry.

signal closed

## Scroll step of Up / Down, in pixels.
const SCROLL_STEP := 48.0

const GAME_TITLE := "Fishing Game"
const MADE_BY := "LLGODZED"

## Sections of the "Credits" tab after the game's own lines, in order, each with a line under its
## heading ("" = none).
const SECTIONS := {
	"Pictures": "",
	"Music": "All music is from pixabay.com (Pixabay Content License: free to use, credit not required).",
	"Sound effects": "All from pixabay.com (Pixabay Content License), cut and edited for this game.",
	"Engine and font": "",
}

## One entry per thing to credit: "section" (one of SECTIONS), "what" it is, "by" whom,
## "source" (website), "licence", an optional "note" (how it was changed for this game) and
## "files": the res:// folders (ending in "/") or files it covers (the Pictures, Music and Sound
## effects entries must have files; tests/test_credits.gd checks that they exist).
## Where each one comes from was checked on 2026-11-26 (the pack pages, their licence texts and
## the original downloads in the owner's Downloads folder). The asset packs' licences do not ask
## for credit, but the Godot logo (CC BY 4.0) must be credited, and Godot (MIT) and Open Sans
## (OFL 1.1) need their notices shown (the Licences tab). Every author is credited.
const ENTRIES := [
	{"section": "Pictures", "what": "Map tiles, skies, towers, domes and buildings (\"Ocean View\")",
		"by": "Luis Zuno (ansimuz)", "source": "ansimuz.com", "licence": "CC0 (public domain)",
		"note": "Map 2's sea-floor plants were cut out to stand in front of the ship.",
		"files": ["res://1 Fisherman/background 2/Ocean View Files/"]},
	{"section": "Pictures", "what": "The fisherman's rowing and fishing animations, and the boat (\"Free Fishing Game Assets Pixel Art Pack\")",
		"by": "CraftPix.net", "source": "craftpix.net", "licence": "CraftPix free licence",
		"note": "The oar and the fishing line in front of the boat were cut out of the animations.",
		"files": ["res://2 Character animation/", "res://3 Objects/Boat.png"]},
	{"section": "Pictures", "what": "The sunken ships (\"Free Underwater World Pixel Art Backgrounds\")",
		"by": "CraftPix.net", "source": "craftpix.net", "licence": "CraftPix free licence",
		"note": "Map 1's ship without its day sky, Map 2's ship without the sand on it.",
		"files": ["res://1 Fisherman/background 4/"]},
	{"section": "Pictures", "what": "Map 1 fish and the hook (\"Pixel Fishing\", free sample)",
		"by": "onepixelmore", "source": "onepixelmore.itch.io/fishing", "licence": "onepixelmore's licence (free for games)",
		"files": ["res://1 Fisherman/fish icon/sprites/"]},
	{"section": "Pictures", "what": "Map 2 and Map 3 fish (\"Critters of Yonder - Gone Fishing!\")",
		"by": "Ajiyuu", "source": "ajiyuu.itch.io", "licence": "Ajiyuu's licence (free for games)",
		"files": ["res://4 Icons/Freshwater Fish/", "res://4 Icons/Saltwater Fish/"]},
	{"section": "Pictures", "what": "Main menu background (\"PixelFX Parallax Worlds - Free Sample\", Under the sea)",
		"by": "AkiseZ", "source": "akisez.itch.io", "licence": "AkiseZ's licence (free for games)",
		"note": "Drawn 4 times bigger, its layers moving slowly.",
		"files": ["res://1 Fisherman/background 1/Mainmenubackground/"]},
	{"section": "Pictures", "what": "Fishing action: the bar, the green bar, the meter and the fish",
		"by": MADE_BY, "source": "", "licence": "Made for this game",
		"note": "Drawn by a small program in the project (tools/make_minigame_art.gd).",
		"files": ["res://Fishing action/"]},
	{"section": "Pictures", "what": "Old boot, shoe and tire under the water",
		"by": MADE_BY + ", with Google Gemini (AI)", "source": "gemini.google.com", "licence": "Google's Gemini terms",
		"note": "Cut out of a picture made with Google Gemini and made smaller.",
		"files": ["res://3 Objects/Obstacles/", "res://3 Objects/Catch/Gemini_Generated_Image_2wdwmq2wdwmq2wdw.png"]},
	{"section": "Pictures", "what": "Game icon (the Godot logo)",
		"by": "Andrea Calabró", "source": "godotengine.org", "licence": "CC BY 4.0",
		"note": "Godot Engine logo © 2017 Andrea Calabró, creativecommons.org/licenses/by/4.0",
		"files": ["res://icon.svg"]},
	{"section": "Music", "what": "Main menu: \"The Fishing - Free Game Music\"",
		"by": "AmmitMusics", "source": "pixabay.com", "licence": "Pixabay Content License",
		"files": ["res://Sounds/Music/ammitmusics-the-fishing-free-game-music-551206.mp3"]},
	{"section": "Music", "what": "Map 1: \"calm lake\"",
		"by": "ALLmedia2024", "source": "pixabay.com", "licence": "Pixabay Content License",
		"files": ["res://Sounds/Music/allmedia2024-calm-lake-226295.mp3"]},
	{"section": "Music", "what": "Map 2: \"Chillwave Drops - Loop\"",
		"by": "MusicInMedia", "source": "pixabay.com", "licence": "Pixabay Content License",
		"files": ["res://Sounds/Music/musicinmedia-chillwave-drops-loop-223409.mp3"]},
	{"section": "Music", "what": "Map 3: \"Fishing\"",
		"by": "folk_acoustic_music", "source": "pixabay.com", "licence": "Pixabay Content License",
		"files": ["res://Sounds/Music/folk_acoustic_music-fishing-145933.mp3"]},
	{"section": "Sound effects", "what": "Rowing: \"Footsteps in Water - Nature Sounds\"",
		"by": "JuliusH", "source": "pixabay.com", "licence": "Pixabay Content License",
		"files": ["res://Sounds/Action sounds/juliush-footsteps-in-water-nature-sounds-8185.mp3",
			"res://Sounds/SFX/row_1.wav", "res://Sounds/SFX/row_2.wav", "res://Sounds/SFX/row_3.wav", "res://Sounds/SFX/row_4.wav"]},
	{"section": "Sound effects", "what": "Moving the line: \"Spinning reel\"",
		"by": "tosha73 (Freesound)", "source": "pixabay.com (freesound_community)", "licence": "Pixabay Content License",
		"files": ["res://Sounds/Action sounds/freesound_community-spinning-reel-27903.mp3", "res://Sounds/SFX/line_loop.wav"]},
	{"section": "Sound effects", "what": "Casting: \"Fishing rod whoosh\"",
		"by": "spinopel", "source": "pixabay.com", "licence": "Pixabay Content License",
		"files": ["res://Sounds/Action sounds/spinopel-fishing-rod-whoosh-411640.mp3", "res://Sounds/SFX/cast.wav"]},
	{"section": "Sound effects", "what": "A fish bites: \"CATCH\"",
		"by": "Stu9", "source": "pixabay.com", "licence": "Pixabay Content License",
		"files": ["res://Sounds/Action sounds/stu9-catch-357083.mp3", "res://Sounds/SFX/bite.wav"]},
	{"section": "Sound effects", "what": "Pulling the fish: \"Fishing reel\"",
		"by": "AudioPapkin", "source": "pixabay.com", "licence": "Pixabay Content License",
		"files": ["res://Sounds/Action sounds/audiopapkin-fishing-reel-302355.mp3", "res://Sounds/SFX/reel_loop.wav"]},
	{"section": "Sound effects", "what": "A caught fish leaves the water: \"Fish Jumping Splash 2\"",
		"by": "paulprit (Freesound)", "source": "pixabay.com (freesound_community)", "licence": "Pixabay Content License",
		"files": ["res://Sounds/Action sounds/freesound_community-fish-jumping-splash-2-96871.mp3", "res://Sounds/SFX/fish_out.wav"]},
	{"section": "Engine and font", "what": "Godot Engine 4.7",
		"by": "Juan Linietsky, Ariel Manzur and the Godot Engine contributors", "source": "godotengine.org",
		"licence": "MIT licence (see the Licences tab)", "files": []},
	{"section": "Engine and font", "what": "Font: Open Sans SemiBold (Godot's default font)",
		"by": "The Open Sans Project Authors", "source": "fonts.google.com",
		"licence": "SIL Open Font License 1.1 (see the Licences tab)", "files": []},
]

const GOLD := Color(1, 0.843137, 0.411765)
const SOFT := Color(0.72, 0.8, 0.95)
const DIM := Color(0.62, 0.68, 0.8)

@onready var tab_credits: Button = %TabCredits
@onready var tab_licences: Button = %TabLicences
@onready var credits_text: RichTextLabel = %CreditsText
@onready var licences_text: RichTextLabel = %LicencesText
@onready var back_button: Button = %Back

var _licences_built := false


func _ready() -> void:
	tab_credits.pressed.connect(show_tab.bind("credits"))
	tab_licences.pressed.connect(show_tab.bind("licences"))
	back_button.pressed.connect(close)
	_fill_credits()
	show_tab("credits")


## Show the screen on the "Credits" tab, at the top (the Licences too), with the focus on Back.
func open() -> void:
	show()
	show_tab("credits")
	credits_text.scroll_to_line(0)
	licences_text.scroll_to_line(0)
	back_button.grab_focus()


func close() -> void:
	hide()
	closed.emit()


## "credits" or "licences". The licences are written the first time their tab is shown.
func show_tab(tab: String) -> void:
	var licences := tab == "licences"
	if licences and not _licences_built:
		_fill_licences()
	tab_credits.set_pressed_no_signal(not licences)
	tab_licences.set_pressed_no_signal(licences)
	credits_text.visible = not licences
	licences_text.visible = licences
	if back_button.is_visible_in_tree():
		back_button.grab_focus()   # a click on a tab must not leave the focus nowhere


func current_tab() -> String:
	return "licences" if licences_text.visible else "credits"


## The text box of the tab that is shown.
func current_text() -> RichTextLabel:
	return licences_text if licences_text.visible else credits_text


## Scroll the text that is shown by `pixels` (down if > 0).
func scroll_by(pixels: float) -> void:
	var bar := current_text().get_v_scroll_bar()
	bar.value = clampf(bar.value + pixels, bar.min_value, bar.max_value)


func scroll_position() -> float:
	return current_text().get_v_scroll_bar().value


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey or event is InputEventJoypadButton):
		return
	var page := maxf(current_text().size.y - 60.0, SCROLL_STEP)
	if event.is_action_pressed("ui_cancel"):
		close()
	elif event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		show_tab("credits" if current_tab() == "licences" else "licences")
	elif event.is_action_pressed("ui_up", true):
		scroll_by(-SCROLL_STEP)
	elif event.is_action_pressed("ui_down", true):
		scroll_by(SCROLL_STEP)
	elif event.is_action_pressed("ui_page_up", true):
		scroll_by(-page)
	elif event.is_action_pressed("ui_page_down", true):
		scroll_by(page)
	elif event.is_action_pressed("ui_home"):
		scroll_by(-INF)
	elif event.is_action_pressed("ui_end"):
		scroll_by(INF)
	else:
		return
	get_viewport().set_input_as_handled()


func _fill_credits() -> void:
	var t := credits_text
	t.clear()
	t.push_font_size(30)
	t.push_color(GOLD)
	t.add_text(GAME_TITLE + "\n")
	t.pop()
	t.pop()
	t.add_text("Made by " + MADE_BY + "\n\n")
	for section in SECTIONS:
		_heading(t, section, 24)
		if SECTIONS[section] != "":
			t.push_font_size(16)
			t.push_color(DIM)
			t.add_text(SECTIONS[section] + "\n\n")
			t.pop()
			t.pop()
		for e in ENTRIES:
			if e["section"] != section:
				continue
			t.add_text(e["what"] + "\n")
			t.push_indent(1)
			t.push_font_size(16)
			t.push_color(SOFT)
			var parts: Array[String] = []
			for k in ["by", "source", "licence"]:
				if e.get(k, "") != "":
					parts.append(e[k])
			t.add_text("  ·  ".join(parts) + "\n")
			t.pop()
			if e.get("note", "") != "":
				t.push_color(DIM)
				t.add_text(e["note"] + "\n")
				t.pop()
			t.pop()
			t.pop()
			t.add_text("\n")


func _fill_licences() -> void:
	_licences_built = true
	var t := licences_text
	t.clear()
	_heading(t, "Godot Engine", 22)
	t.add_text("This game uses Godot Engine, available under the following license:\n\n")
	t.add_text(Engine.get_license_text().strip_edges() + "\n\n")
	_heading(t, "Godot logo (the game's icon)", 22)
	t.add_text(LOGO_LICENCE + "\n\n")
	_heading(t, "Parts of the Godot Engine made by others", 22)
	t.add_text("The Godot Engine contains these parts. Their licence texts are below.\n\n")
	for component in Engine.get_copyright_info():
		if component["name"] == "Godot Engine":
			continue
		t.push_color(GOLD)
		t.add_text(component["name"] + "\n")
		t.pop()
		t.push_indent(1)
		for part in component["parts"]:
			for line in part["copyright"]:
				t.add_text("© " + line + "\n")
			t.push_color(SOFT)
			t.add_text("Licence: " + part["license"] + "\n")
			t.pop()
		t.pop()
	t.add_text("\n")
	_heading(t, "Licence texts", 22)
	var texts: Dictionary = Engine.get_license_info()
	for licence_name in texts:
		t.push_color(GOLD)
		t.push_font_size(18)
		t.add_text(licence_name + "\n")
		t.pop()
		t.pop()
		t.add_text(String(texts[licence_name]).strip_edges() + "\n\n")


## The game's icon (res://icon.svg) is Godot's default project icon, a version of the Godot logo
## (misc/logo/LICENSE.txt in Godot's source).
const LOGO_LICENCE := "Godot Engine Logo\nCopyright (c) 2017 Andrea Calabró\nThis work is licensed under the Creative Commons Attribution 4.0 International license (CC BY 4.0 International): https://creativecommons.org/licenses/by/4.0/"


func _heading(t: RichTextLabel, title: String, font_size: int) -> void:
	t.push_font_size(font_size)
	t.push_color(GOLD)
	t.add_text(title + "\n")
	t.pop()
	t.pop()
