extends CanvasLayer

## Collection screen, one page per map (tabs at the top: Map 1, Map 2, Map 3). Each page shows
## the kinds of fish of that map (Map 1 10, Map 2 and Map 3 15) with their icon, name and how
## many you have caught there.
## Kinds you have not caught yet show as a dark shape with "Not caught". The 5 rare kinds of
## the map (`rare` on in their fish type) have a gold "Rare" tag. A map that is not open yet says
## "Locked"; a finished map says "Finished".
## Open/close with the "collection" key (C by default) or the Collection button in the top-left
## counter; Esc also closes. It opens on the map being played. The game is paused while it is
## open. It does not open while another notice is shown (Paused, Time's Up, map finished) or
## while the Fishing action pop-up is open.

const FishTypes = preload("res://Fish/fish_types.gd")
const Maps = preload("res://Maps/maps.gd")
const Keys = preload("res://scripts/keys.gd")

@onready var summary: Label = $Panel/VBox/Summary
@onready var grid: GridContainer = $Panel/VBox/Grid
@onready var close_button: Button = $Panel/VBox/Header/Close
@onready var map_tabs: HBoxContainer = $Panel/VBox/Maps
@onready var hint: Label = $Panel/VBox/Hint

## Map id of the page that is shown ("map1"...).
var shown_map := ""

var _card_style: StyleBoxFlat
var _tab_group := ButtonGroup.new()
var _tabs := {}   # map id -> Button


## The keys were changed (Settings in the Paused menu): the help line shows the new key.
func refresh_keys() -> void:
	var minutes := int(round(Maps.current(get_tree()).rare_start_time / 60.0))
	hint.text = "Gold tag = rare fish (they come after %d minute%s).   Press %s or Esc to close" \
		% [minutes, "" if minutes == 1 else "s", Keys.keys_text(&"collection", " or ")]


func _ready() -> void:
	add_to_group("fish_collection_menu")
	add_to_group("key_hints")
	Keys.ensure()
	hide()
	close_button.pressed.connect(close)
	refresh_keys()
	_card_style = StyleBoxFlat.new()
	_card_style.bg_color = Color(0.13, 0.21, 0.36, 1)
	_card_style.set_corner_radius_all(6)
	_card_style.set_content_margin_all(6)
	for m in Maps.ALL:
		var tab := Button.new()
		tab.name = m.map_id
		tab.text = m.display_name
		tab.toggle_mode = true
		tab.button_group = _tab_group
		tab.focus_mode = Control.FOCUS_NONE
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(show_map.bind(m.map_id))
		map_tabs.add_child(tab)
		_tabs[m.map_id] = tab


func _unhandled_input(event: InputEvent) -> void:
	if _other_notice_open():
		return   # e.g. "Time's Up" or "Paused" is showing: leave the game paused under it
	if event.is_action_pressed(&"collection"):
		toggle()
		get_viewport().set_input_as_handled()
	elif visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


## Open the screen on the map being played. Not while a fish is on the line (the Fishing action
## pop-up is open): the pull key or a pull click on the Collection button must not open it.
func open() -> void:
	if _other_notice_open() or not get_tree().get_nodes_in_group("fishing_popup").is_empty():
		return
	var collection := _collection()
	show_map(collection.current_map_id() if collection else Maps.current(get_tree()).map_id)
	show()
	get_tree().paused = true


func close() -> void:
	hide()
	if not _other_notice_open():
		get_tree().paused = false


## Show the page of a map ("map1"...).
func show_map(map_id: String) -> void:
	shown_map = map_id
	if _tabs.has(map_id):
		(_tabs[map_id] as Button).button_pressed = true
	_build()


func _exit_tree() -> void:
	if visible:
		get_tree().paused = false


func _collection() -> Node:
	return get_tree().get_first_node_in_group("fish_collection")


# Another notice that keeps the game paused is open: the "Time's Up" notice (MapTimer), the
# "Paused" notice (PauseMenu) or the map-finished notice (MapComplete).
func _other_notice_open() -> bool:
	var timer := get_tree().get_first_node_in_group("map_timer")
	if timer != null and timer.has_method("is_over") and timer.is_over():
		return true
	for group in ["pause_menu", "map_complete"]:
		var node := get_tree().get_first_node_in_group(group)
		if node != null and node.has_method("is_open") and node.is_open():
			return true
	return false


func _build() -> void:
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	var collection := _collection()
	var m: Resource = Maps.by_id(shown_map)
	var kinds: Array = m.fish_types if m else FishTypes.ALL
	var locked: bool = collection != null and not collection.is_unlocked(shown_map)
	for fish in kinds:
		var count: int = collection.get_count(fish, shown_map) if collection and not locked else 0
		grid.add_child(_make_card(fish, count, FishTypes.is_rare(fish)))
	if locked:
		var before := ""
		var i := Maps.ALL.find(m)
		if i > 0:
			before = Maps.ALL[i - 1].display_name
		summary.text = "Locked: finish %s to open this map." % before
		return
	var kinds_caught: int = collection.get_kinds_caught(shown_map) if collection else 0
	var total: int = collection.get_total(shown_map) if collection else 0
	summary.text = "Kinds caught: %d / %d      Fish caught: %d" % [kinds_caught, kinds.size(), total]
	if collection and collection.is_completed(shown_map):
		summary.text += "      Finished!"


func _make_card(fish: ItemData, count: int, rare: bool) -> PanelContainer:
	var caught := count > 0
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _card_style)
	card.custom_minimum_size = Vector2(116, 0)
	card.tooltip_text = fish.description if caught else "Not caught yet"
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 1)
	var icon := TextureRect.new()
	icon.texture = fish.icon
	icon.custom_minimum_size = Vector2(56, 56)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not caught:
		icon.modulate = Color(0, 0, 0, 0.55)   # dark shape until you catch one
	var name_label := Label.new()
	name_label.text = fish.item_name
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", 14)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not caught:
		name_label.modulate = Color(1, 1, 1, 0.5)
	var count_label := Label.new()
	count_label.name = "Count"
	count_label.text = "x%d" % count if caught else "Not caught"
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count_label.add_theme_font_size_override("font_size", 18 if caught else 13)
	count_label.add_theme_color_override("font_color", Color(1, 0.84, 0.41) if caught else Color(0.7, 0.7, 0.7))
	count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(icon)
	box.add_child(name_label)
	box.add_child(count_label)
	if rare:
		var tag := Label.new()
		tag.name = "OnlyHere"
		tag.text = "Rare"
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag.add_theme_font_size_override("font_size", 11)
		tag.add_theme_color_override("font_color", Color(1, 0.84, 0.22))
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(tag)
	card.add_child(box)
	return card
