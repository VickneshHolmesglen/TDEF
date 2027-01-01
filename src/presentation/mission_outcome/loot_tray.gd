class_name LootTray
extends HFlowContainer

## What the hero carried home from a mission, one tile per kind of item, popping
## in one after the other on the mission outcome screen. Commonest first, so the
## best piece lands last. Rare materials and gear have a lit gold frame.
##
## Example:
##   tray.fill({&"goblin_hide": 12, &"menagerie_lure": 1}, 140)
##   tray.time = 0.3            # the first tiles have landed
##   tray.time = tray.length()  # all of them have

## A tile has just appeared; `item_id` is GOLD_ID for the gold.
signal tile_landed(item_id: StringName)

const GOLD_ICON: Texture2D = preload("res://assets/art/ui/gold_coin.png")
const GOLD_ID: StringName = &"gold"
const MORE_ID: StringName = &"more"
const RARITY_ORDER: Array[String] = ["", "Common", "Uncommon", "Rare"]
## Two rows of six; anything past them is counted on the last tile.
const MAX_TILES: int = 12
const TILE_SIZE: Vector2 = Vector2(92.0, 86.0)
const ICON_PX: float = 40.0
const POP_SECONDS: float = 0.26
const STAGGER_SECONDS: float = 0.2
## A big haul speeds up so the last tile never starts later than this.
const LONGEST_SECONDS: float = 1.8
## The gold on its tile counts up this long.
const GOLD_COUNT_SECONDS: float = 0.7

var _ids: Array[StringName] = []
var _landed: int = 0
var _gold: int = 0
var _gold_label: Label
## Seconds since the first tile started to pop.
var time: float = INF:
	set(value):
		time = value
		_pose()


func _init() -> void:
	name = "LootTray"
	alignment = FlowContainer.ALIGNMENT_CENTER
	add_theme_constant_override("h_separation", 6)
	add_theme_constant_override("v_separation", 6)


## Shows `items` (item id -> quantity) and `gold` in place of whatever was here.
## Everything stays out of sight until `time` is set.
func fill(items: Dictionary[StringName, int], gold: int) -> void:
	for tile: Node in get_children():
		remove_child(tile)
		tile.queue_free()
	_ids.clear()
	_landed = 0
	_gold = gold
	_gold_label = null
	var order: Array[StringName] = in_order(items)
	var room: int = MAX_TILES - (1 if gold > 0 else 0)
	var hidden_kinds: int = 0
	if order.size() > room:
		hidden_kinds = order.size() - (room - 1)
		order = order.slice(hidden_kinds)  # the commonest go uncounted, not the best
	if gold > 0:
		_add_tile(GOLD_ID, GOLD_ICON, gold, tr("OUTCOME_LOOT_GOLD"), false)
		_gold_label = get_child(-1).find_child("Count", true, false)
	if hidden_kinds > 0:
		_add_tile(MORE_ID, null, hidden_kinds, tr("OUTCOME_LOOT_MORE"), false)
	for item_id: StringName in order:
		var item: ItemDefinitionResource = GGameDataRegistry.get_item_definition(item_id)
		_add_tile(item_id, item.icon, items[item_id], item.display_name, is_special(item))
	visible = not _ids.is_empty()
	time = 0.0


## Ids on show, in the order they land.
func get_ids() -> Array[StringName]:
	return _ids


## Seconds until every tile is at rest.
func length() -> float:
	if _ids.is_empty():
		return 0.0
	return maxf(_stagger() * (_ids.size() - 1) + POP_SECONDS, GOLD_COUNT_SECONDS if _gold > 0 else 0.0)


## Known items, commonest first, gear last; same rank goes by name.
static func in_order(items: Dictionary[StringName, int]) -> Array[StringName]:
	var known: Array[StringName] = []
	for item_id: StringName in items:
		if items[item_id] > 0 and GGameDataRegistry.get_item_definition(item_id) != null:
			known.append(item_id)
	known.sort_custom(func(a: StringName, b: StringName) -> bool:
		var rank_a: int = _rank(GGameDataRegistry.get_item_definition(a))
		var rank_b: int = _rank(GGameDataRegistry.get_item_definition(b))
		return rank_a < rank_b if rank_a != rank_b else String(a) < String(b))
	return known


static func _rank(item: ItemDefinitionResource) -> int:
	return RARITY_ORDER.size() if item.is_unique_instance else RARITY_ORDER.find(item.rarity)


## Whether an item earns the lit frame: gear and rare materials.
static func is_special(item: ItemDefinitionResource) -> bool:
	return item.is_unique_instance or item.rarity == "Rare"


func _stagger() -> float:
	return minf(STAGGER_SECONDS, LONGEST_SECONDS / maxf(_ids.size() - 1, 1.0))


func _pose() -> void:
	if _gold_label != null:
		_gold_label.text = str(GoldCounter.value_at(0, _gold, time / GOLD_COUNT_SECONDS))
	for i: int in _ids.size():
		var tile: Control = get_child(i)
		var shown: float = StarRow.pop_scale((time - _stagger() * i) * StarRow.POP_SECONDS / POP_SECONDS)
		# Alpha as well: the container puts the scale back to 1 whenever it sorts.
		tile.modulate.a = 1.0 if shown > 0.0 else 0.0
		tile.scale = Vector2.ONE * maxf(shown, 0.01)
		if shown > 0.0 and i >= _landed:
			_landed = i + 1
			tile_landed.emit(_ids[i])


func _add_tile(id: StringName, icon: Texture2D, quantity: int, text: String, special: bool) -> void:
	_ids.append(id)
	var tile := PanelContainer.new()
	tile.name = "Tile_%s" % id
	tile.custom_minimum_size = TILE_SIZE
	tile.pivot_offset = TILE_SIZE * 0.5
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: StyleBoxFlat = ShellChromeStyle.chrome_button_stylebox(false)
	box.set_content_margin_all(5)
	if special:
		box.border_color = Color(1.0, 0.84, 0.4)
		box.bg_color = Color(0.33, 0.25, 0.13)
	tile.add_theme_stylebox_override("panel", box)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	tile.add_child(column)
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", 4)
	column.add_child(top)
	if icon != null:
		var picture := TextureRect.new()
		picture.texture = icon
		picture.custom_minimum_size = Vector2.ONE * ICON_PX
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		top.add_child(picture)
	var count: Label = _label("%s%d" % ["+" if icon == null else "", quantity], 18, ShellChromeStyle.UI_PARCHMENT)
	count.name = "Count"
	count.custom_minimum_size.y = ICON_PX
	top.add_child(count)
	var caption: Label = _label(text, 13, Color(1.0, 0.88, 0.56) if special else ShellChromeStyle.UI_PARCHMENT)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.max_lines_visible = 2
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(caption)
	add_child(tile)


static func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
