extends CanvasLayer

## Top-left counter for the map being played: a fish icon (the last fish you caught) with how
## many fish you have caught in this map ("Catches: 7"), how many of the map's kinds you have
## ("Kinds 5/10": catch them all to finish the map), and below it the icon of every kind of
## fish you have caught here with how many of it (x3), 5 per row. It updates and flashes when a
## fish is added to the collection (the FishCollection node in the level).
## The Collection button (or its key, C by default) opens the Collection screen.
##
## Also shows the "Rare fish spawn" notice at the top of the screen when a rare fish (one of the
## map's 5 rare kinds: `rare` on in its fish type) comes into the map
## (FishSpawner.rare_fish_appeared) - only for a rare kind you have not caught yet in this map
## (`wants_rare_notice()`, since 2026-11-24). An unfinished map starts every round with an empty
## collection, so there it is "not caught in this round"; a finished map keeps its catches, so
## it shows no rare notices any more.

const FishTypes = preload("res://Fish/fish_types.gd")
const Keys = preload("res://scripts/keys.gd")

## Shown before you have caught anything.
const NO_FISH_ICON := preload("res://1 Fisherman/fish icon/sprites/hook.png")

## Seconds the "Rare fish spawn" notice stays on screen.
@export var rare_notice_time := 3.0
## Seconds the "Your hook got stuck" notice stays on screen (the hook is stuck 2 s, then the line
## comes out).
@export var snag_notice_time := 3.0

@onready var icon: TextureRect = $Box/VBox/Top/Icon
@onready var total_label: Label = $Box/VBox/Top/Total
@onready var kinds_label: Label = $Box/VBox/Top/Kinds
@onready var collection_button: Button = $Box/VBox/Top/CollectionButton
@onready var fish_row: GridContainer = $Box/VBox/Fish
@onready var hint: Label = $Hint
@onready var rare_notice: PanelContainer = $RareNotice
@onready var rare_icon: TextureRect = $RareNotice/HBox/Icon
@onready var rare_name: Label = $RareNotice/HBox/VBox/Name
@onready var snag_notice: PanelContainer = $SnagNotice
@onready var snag_icon: TextureRect = $SnagNotice/HBox/Icon
@onready var snag_title: Label = $SnagNotice/HBox/VBox/Title
@onready var snag_text: Label = $SnagNotice/HBox/VBox/Text

var _collection: Node
var _entries := {}   # kind id -> HBoxContainer (icon + count)
var _compact := false
var _rare_tween: Tween
var _snag_tween: Tween


## Compact: show only the top line ("Catches: N"), not the rows of fish icons. The Fishing
## action pop-up turns this on while it is open so nothing overlaps.
func set_compact(on: bool) -> void:
	_compact = on
	fish_row.visible = not _entries.is_empty() and not _compact


func _enter_tree() -> void:
	add_to_group("fish_hud")


## Show a line of help at the top of the screen ("" hides it).
func set_hint(text: String) -> void:
	hint.text = text
	hint.visible = text != ""


## The keys were changed (Settings in the Paused menu): the Collection button shows the new key.
func refresh_keys() -> void:
	collection_button.text = "Collection (%s)" % Keys.first_key(&"collection")


func _ready() -> void:
	Keys.ensure()
	add_to_group("key_hints")
	refresh_keys()
	collection_button.pressed.connect(_open_collection)
	_collection = get_tree().get_first_node_in_group("fish_collection")
	if _collection:
		_collection.changed.connect(_on_collection_changed)
	rare_notice.hide()
	snag_notice.hide()
	var spawner := get_tree().get_first_node_in_group("fish_spawner")
	if spawner and spawner.has_signal("rare_fish_appeared"):
		spawner.rare_fish_appeared.connect(show_rare_fish)
		# The map starts with rare fish already in the water (the spawner's start fish): one
		# notice with their names.
		show_rare_in_water(spawner.get_fish())
	_rebuild()
	icon.texture = _most_caught_icon()


## The "Rare fish spawn" notice: the rare fish's icon, name and the side it comes in from.
## Not for a kind you have already caught in this map.
func show_rare_fish(kind: ItemData, from_left: bool) -> void:
	if not wants_rare_notice(kind):
		return
	_show_rare(kind.icon, "%s - from the %s" % [kind.item_name, "left" if from_left else "right"])


## One notice for the rare fish already in the water (swimming fish nodes, e.g. start fish):
## "Tuna, Oarfish - in the water". Kinds already caught in this map are left out; none left: no
## notice.
func show_rare_in_water(fish_nodes: Array) -> void:
	var rare_now: Array = fish_nodes.filter(func(f): return f.rare and wants_rare_notice(f.fish_data))
	if rare_now.is_empty():
		return
	var names := rare_now.map(func(f): return String(f.fish_data.item_name))
	_show_rare(rare_now[0].fish_data.icon, "%s - in the water" % ", ".join(names))


## The hook got stuck on an obstacle (PlayerRow): "Your hook got stuck on an old tire!" /
## "Wait 2 seconds, then cast again." with the obstacle's picture, at the top (where the fishing
## help line is, which is hidden meanwhile).
func show_snag(obstacle: Node, wait_seconds: float) -> void:
	var what := "something"
	snag_icon.texture = null
	if obstacle and obstacle.has_method("display_name"):
		what = "an " + obstacle.display_name()   # "old boot", "old shoe", "old tire"
		snag_icon.texture = obstacle.get_node("Sprite2D").texture
	snag_title.text = "Your hook got stuck on %s!" % what
	var secs := roundi(wait_seconds)
	snag_text.text = "Wait %d second%s, then cast again." % [secs, "" if secs == 1 else "s"]
	if _snag_tween:
		_snag_tween.kill()
	snag_notice.modulate.a = 0.0
	snag_notice.show()
	_snag_tween = create_tween()
	_snag_tween.tween_property(snag_notice, "modulate:a", 1.0, 0.15)
	_snag_tween.tween_interval(maxf(snag_notice_time - 0.65, 0.1))
	_snag_tween.tween_property(snag_notice, "modulate:a", 0.0, 0.5)
	_snag_tween.tween_callback(snag_notice.hide)


## True if a rare fish of this kind gets the "Rare fish spawn" notice: you have not caught that
## kind yet in this map.
func wants_rare_notice(kind: ItemData) -> bool:
	return kind != null and (_collection == null or _collection.get_count(kind) == 0)


func _show_rare(fish_icon: Texture2D, text: String) -> void:
	rare_icon.texture = fish_icon
	rare_name.text = text
	if _rare_tween:
		_rare_tween.kill()
	rare_notice.modulate.a = 0.0
	rare_notice.show()
	_rare_tween = create_tween()
	_rare_tween.tween_property(rare_notice, "modulate:a", 1.0, 0.25)
	_rare_tween.tween_interval(maxf(rare_notice_time - 0.75, 0.1))
	_rare_tween.tween_property(rare_notice, "modulate:a", 0.0, 0.5)
	_rare_tween.tween_callback(rare_notice.hide)


func _rebuild() -> void:
	for child in fish_row.get_children():
		fish_row.remove_child(child)
		child.queue_free()
	_entries.clear()
	for fish in _kinds():
		var count: int = _collection.get_count(fish) if _collection else 0
		if count > 0:
			_entries[FishTypes.id_of(fish)] = _make_entry(fish, count)
	fish_row.visible = not _entries.is_empty() and not _compact
	total_label.text = "Catches: %d" % (_collection.get_total() if _collection else 0)
	kinds_label.text = "Kinds %d/%d" % [_collection.get_kinds_caught() if _collection else 0, _kinds().size()]


func _make_entry(fish: ItemData, count: int) -> HBoxContainer:
	var entry := HBoxContainer.new()
	entry.add_theme_constant_override("separation", 2)
	entry.tooltip_text = fish.item_name
	var entry_icon := TextureRect.new()
	entry_icon.texture = fish.icon
	entry_icon.custom_minimum_size = Vector2(32, 32)
	entry_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	entry_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	entry_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	entry_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := Label.new()
	label.name = "Count"
	label.text = "x%d" % count
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	entry.add_child(entry_icon)
	entry.add_child(label)
	fish_row.add_child(entry)
	return entry


func _on_collection_changed(fish: ItemData, _count: int) -> void:
	_rebuild()
	icon.texture = fish.icon   # the fish you just caught
	_flash(total_label)
	_flash(kinds_label)
	_flash(icon)
	var entry: Control = _entries.get(FishTypes.id_of(fish))
	if entry:
		_flash(entry)


# Icon of the kind you have the most of (or the hook if you have none yet).
func _most_caught_icon() -> Texture2D:
	var best: ItemData = null
	var best_count := 0
	for fish in _kinds():
		var count: int = _collection.get_count(fish) if _collection else 0
		if count > best_count:
			best = fish
			best_count = count
	return best.icon if best else NO_FISH_ICON


# The kinds of fish of the map being played.
func _kinds() -> Array:
	return _collection.all_fish() if _collection else FishTypes.ALL


# A short gold flash so you notice what changed. Colour only, so nothing moves or overlaps,
# and it keeps running even if the game is paused right away (Collection screen opened).
func _flash(control: CanvasItem) -> void:
	if not is_instance_valid(control):
		return
	control.modulate = Color(1.0, 0.85, 0.3)
	var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(control, "modulate", Color.WHITE, 0.6)


func _open_collection() -> void:
	var menu := get_tree().get_first_node_in_group("fish_collection_menu")
	if menu:
		menu.toggle()
