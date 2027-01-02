class_name DiscoveriesPage
extends HBoxContainer

## The Discoveries tab of the Hall of Deeds (2027-01-02): what the Encyclopedia has
## logged besides the map stories. Runes, recipes, creatures and hero skills on the left,
## the picked one on the right with its picture and what it does. What is not found yet
## stays nameless, but for the constellations: their charts are there to be learned. HallOfDeedsPanel owns the page and fills it each time the tab is shown.
##
## Example:
##   var page := DiscoveriesPage.new()
##   column.add_child(page)
##   page.fill()

const ICON_PX: float = 150.0
const MenagerieScreen: Script = preload("res://src/gameplay/ui/menagerie_screen/menagerie_screen.gd")
const EquipmentInfoPanel: Script = preload("res://src/gameplay/ui/inventory_screen/equipment_info_panel.gd")
const KINDS: Array[String] = ["constellation", "rune", "recipe", "creature", "skill"]

## Defaults to the GEncyclopedia autoload.
var encyclopedia: Encyclopedia = null

var _entries: Array[Dictionary] = []
var _picked: String = ""
var _rows: Dictionary[String, Button] = {}
var _stage: PanelContainer = null
var _title: Label = null
var _kind: Label = null
var _text: Label = null


func _init() -> void:
	name = "DiscoveriesPage"
	custom_minimum_size = Vector2(LorePage.PAGE_WIDTH, LorePage.PAGE_HEIGHT)
	add_theme_constant_override("separation", 12)


func _ready() -> void:
	if encyclopedia == null:
		encyclopedia = GEncyclopedia


## Everything there is to find: {kind, category, id, name, text: Callable, icon: Texture2D},
## sorted by name within each kind.
static func all_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for shape: String in Constellation.SHAPE_N:
		var rune_id := StringName("rune_%s" % shape)
		out.append(_entry("constellation", "constellation_rune", rune_id, Constellation.name_of(shape), _constellation_text.bind(shape), null))
	for card: TarotCardResource in GGameDataRegistry.get_all_tarot_cards().values():
		if card.linked_rune_id != &"":
			out.append(_entry("rune", "tarot_rune", card.linked_rune_id,
					String(card.linked_rune_id).trim_prefix("rune_").capitalize(), _rune_text.bind(card.linked_rune_id), card.icon))
	for recipe: Resource in GGameDataRegistry.get_all_recipes().values() + GGameDataRegistry.get_all_equipment_recipes().values():
		var item: ItemDefinitionResource = GGameDataRegistry.get_item_definition(recipe.output_item_id)
		if item != null:
			out.append(_entry("recipe", "recipe", recipe.recipe_id, item.display_name, _recipe_text.bind(recipe), item.icon))
	for species: SpeciesResource in GGameDataRegistry.get_all_species().values():
		out.append(_entry("creature", "creature", species.species_id, String(species.species_id).capitalize(),
				_translated.bind("COMPANION_DESC_%s" % String(species.species_id).to_upper()),
				MenagerieScreen.SPECIES_TEXTURES.get(species.species_id)))
	for skill: SkillDefinitionResource in GGameDataRegistry.get_all_skill_definitions().values():
		out.append(_entry("skill", "skill", skill.skill_id, skill.display_name,
				SkillEffectText.describe_skill.bind(skill), skill.icon))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var order: int = KINDS.find(a["kind"]) - KINDS.find(b["kind"])
		return order < 0 or (order == 0 and (a["name"] as String).naturalnocasecmp_to(b["name"]) < 0))
	return out


## Drops everything.
func clear() -> void:
	_rows.clear()
	_entries.clear()
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()


## Builds the page and opens the entry last read, else the first one found.
func fill() -> void:
	clear()
	_entries = all_entries()
	add_child(_shelf())
	add_child(_book())
	var found: Array[Dictionary] = _entries.filter(_is_found)
	if not _rows.has(_picked) or not _is_found(_entry_for(_picked)):
		_picked = _key(found[0] if not found.is_empty() else _entries[0])
	show_entry(_picked)


## Turns the book to one entry, by "category:id".
## Example: page.show_entry("creature:aurora_stag")
func show_entry(key: String) -> void:
	_picked = key
	var entry: Dictionary = _entry_for(key)
	var found: bool = _is_found(entry)
	for other: String in _rows:
		TowerLooksPage._mark(_rows[other], other == key)
	for child: Node in _stage.get_children():
		_stage.remove_child(child)
		child.queue_free()
	var chart: bool = entry["kind"] == "constellation"
	_title.text = entry["name"] if found or chart else tr("DISCOVERY_UNKNOWN")
	_kind.text = tr("DISCOVERY_KIND_%s" % (entry["kind"] as String).to_upper())
	_text.text = (entry["text"] as Callable).call() if found or chart else tr("DISCOVERY_HOW_%s" % (entry["category"] as String).to_upper())
	if chart and not found:
		_text.text += "\n\n" + tr("DISCOVERY_HOW_CONSTELLATION_RUNE")
	_text.modulate.a = 1.0 if found or chart else 0.7
	if chart:
		var sky := ConstellationChart.new()
		sky.show_shape((entry["id"] as String).trim_prefix("rune_"), found)
		_stage.add_child(sky)
	elif found and entry["icon"] != null:
		_stage.add_child(TownPanel._icon(entry["icon"], ICON_PX))
	else:
		var mark: Label = TownPanel._label("?" if not found else "✦", 96, Color(TownPanel.INK, 0.25), TownPanel.HEADING_FONT)
		mark.autowrap_mode = TextServer.AUTOWRAP_OFF
		_stage.add_child(mark)


## The row of an entry (for tests and live checks).
func get_row(key: String) -> Button:
	return _rows.get(key)


func get_title() -> String:
	return _title.text


func get_text() -> String:
	return _text.text


static func _entry(kind: String, category: String, id: StringName, label: String, text: Callable, icon: Texture2D) -> Dictionary:
	return {"kind": kind, "category": category, "id": String(id), "name": label, "text": text, "icon": icon}


static func _key(entry: Dictionary) -> String:
	return "%s:%s" % [entry["category"], entry["id"]]


func _entry_for(key: String) -> Dictionary:
	for entry: Dictionary in _entries:
		if _key(entry) == key:
			return entry
	return {}


func _is_found(entry: Dictionary) -> bool:
	return encyclopedia.is_discovered(entry["category"], entry["id"])


static func _translated(key: String) -> String:
	return TranslationServer.translate(key)


static func _rune_text(rune_id: StringName) -> String:
	return _translated("DISCOVERY_RUNE_GIVES") % EquipmentInfoPanel.delta_text(EquipmentForge.resolve_rune_stat_delta(rune_id))


## What a shape asks for, gives its towers, and what its rune gives.
static func _constellation_text(shape_id: String) -> String:
	var mixed: bool = Constellation.MIXED_SHAPES.has(shape_id)
	return "%s\n\n%s\n\n%s" % [
			_translated("DISCOVERY_STARS_MIXED" if mixed else "DISCOVERY_STARS_SAME") % Constellation.SHAPE_N[shape_id],
			_translated("DISCOVERY_STARS_GIVE") % Constellation.bonus_text(Constellation.SHAPE_BONUS_TYPE[shape_id], Constellation._compute_bonus_value(shape_id)),
			_rune_text(StringName("rune_%s" % shape_id))]


## "Needs: 3 Goblin Hide, 1 Iron Ore".
static func _recipe_text(recipe: Resource) -> String:
	var parts: PackedStringArray = []
	for item_id: StringName in recipe.inputs:
		var item: ItemDefinitionResource = GGameDataRegistry.get_item_definition(item_id)
		parts.append("%d %s" % [recipe.inputs[item_id], item.display_name if item != null else String(item_id).capitalize()])
	return _translated("DISCOVERY_RECIPE_NEEDS") % ", ".join(parts)


func _shelf() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "Shelf"
	scroll.custom_minimum_size.x = BestiaryPage.LIST_WIDTH
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 3)
	scroll.add_child(list)
	for kind: String in KINDS:
		var of_kind: Array[Dictionary] = _entries.filter(func(entry: Dictionary) -> bool: return entry["kind"] == kind)
		var head: Label = TownPanel._label(tr("DISCOVERY_COUNT_%s" % kind.to_upper())
				% [of_kind.filter(_is_found).size(), of_kind.size()], 15, TownPanel.PAPER)
		list.add_child(head)
		for entry: Dictionary in of_kind:
			var key: String = _key(entry)
			var row := Button.new()
			row.name = "Entry_%s_%s" % [entry["category"], entry["id"]]
			row.custom_minimum_size.y = BestiaryPage.ROW_HEIGHT
			row.clip_text = true
			row.text = entry["name"] if _is_found(entry) or kind == "constellation" else "?"
			row.add_theme_font_size_override("font_size", 14)
			row.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_PAGE)
			row.pressed.connect(show_entry.bind(key))
			list.add_child(row)
			_rows[key] = row
	return scroll


func _book() -> Control:
	var book := PanelContainer.new()
	book.name = "Book"
	book.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	book.add_theme_stylebox_override("panel", TownPanel._box(TownPanel.PAPER, LorePage.PAPER_EDGE, 3, 12))
	var spread := HBoxContainer.new()
	spread.add_theme_constant_override("separation", 20)
	book.add_child(spread)
	_stage = PanelContainer.new()
	_stage.name = "Picture"
	_stage.custom_minimum_size = BestiaryPage.PICTURE_SIZE
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.add_theme_stylebox_override("panel", TownPanel._box(TownPanel.PAPER_DARK, LorePage.PAPER_EDGE, 2, 2))
	spread.add_child(_stage)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	spread.add_child(right)
	_title = TownPanel._label("", 20, TownPanel.INK, TownPanel.HEADING_FONT)
	right.add_child(_title)
	_kind = TownPanel._label("", 14, TownPanel.INK.lightened(0.15))
	_kind.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	right.add_child(_kind)
	_text = TownPanel._label("", 18, TownPanel.INK)
	_text.name = "Text"
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_text)
	return book
