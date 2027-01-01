extends Control

## Forge Screen (Sanctuary UI Story 005's Room Hosting scope, epic-10;
## restructured 2026-08-12, Building Upgrade Story 003, into a 3-tab Forge:
## Craft / Imbue / Upgrade Buildings).
##
## GDD source: design/gdd/equipment-forge.md — UI Requirements section
## (Craft/Imbue tab toggle; Craft reuses Crafting's own recipe-list panel;
## Imbue is a sequential item -> slot -> rune selection with a
## Menagerie-sacrifice-style two-step confirmation, since a consumed rune is
## non-fungible and unique) plus design/gdd/building-upgrade.md (Upgrade tab,
## Rule 2a's per-requirement legibility).
## ADR: docs/architecture/adr-0011-ui-dual-focus-handling.md (focus/hover),
##      docs/architecture/adr-0025-equipment-forge-cross-system-aggregation.md
##      (data side — EquipmentForge is scene-instanced, not an Autoload; this
##      screen discovers the shell-owned instance via the "equipment_forge"
##      group, see equipment_forge.gd's own doc comment). BuildingUpgrade is
##      discovered the identical way, via its own "building_upgrade" group —
##      same shell-instancing reason (RoomHost's generic mount mechanism has
##      no room-specific injection seam).
##
## Tower Assembly tab, MOVED OUT (2026-08-21, player-requested): this screen
## briefly hosted a 4th "Assemble Towers" tab (design/quick-specs/tower-
## assembly-2026-08-11.md) — relocated to the Crafting panel (inventory_
## screen.gd) instead, since TowerAssembly.assemble_tower() consumes items
## Crafting itself produces (Foundation/Weapon/Focus/Power components), not
## anything Forge-specific (equipment, runes, sacrifices). Its placement here
## had no architectural justification beyond "Forge already had a tabbed
## recipe-list UI to reuse" — see inventory_screen.gd's own "Assemble Towers
## tab" section for the relocated implementation.
##
## Scope, honestly bounded:
## - "Reuses Crafting's own recipe-list panel wholesale" (GDD) is not
##   literally possible — no Crafting screen/panel exists anywhere in this
##   project yet (InventoryScreen's own Crafting-side panel is still an
##   explicit placeholder, per inventory_screen.gd's own doc comment). This
##   screen implements its own equivalent equipment-recipe list instead,
##   matching the same single-confirm convention Crafting's own GDD
##   specifies — not a placeholder, a real independent implementation of the
##   same interaction shape.
## - The GDD's 3-way Imbue selection (item -> rune SLOT -> rune) is
##   implemented as a 2-way selection (item -> rune): Inventory.
##   apply_rune_to_item() itself has no parameter for choosing a SPECIFIC
##   slot index — it fills the item's next free slot internally — so an
##   explicit slot-selection UI step would have nothing real to bind to.
##   This is not a shortcut around a real mechanic; the underlying system
##   genuinely has no per-slot targeting to select.
## - Center diorama (anvil/workbench staging visual) does not exist — no
##   diorama/equipment-sprite art exists anywhere in this project, matching
##   Sanctuary UI's own diorama gap (Story 013).
##
## Root is a plain Control. No class_name — matches the other room screens'
## TD-workflow-001 precedent.

const FOCUS_RING_COLOR: Color = FocusRingFactory.FOCUS_RING_COLOR  ## HD-2D skin gold

const TAB_CRAFT: int = 0
const TAB_IMBUE: int = 1
const TAB_UPGRADE: int = 2

## Non-color-safe, distinct-shape textual tags per requirement category
## (Rule 2a/AC-6b) — this project has no authored icon set for these 4
## categories yet, so a bracketed text tag (matching this screen's own
## existing "[CRAFTABLE]"/"[MISSING_MATERIALS]" tag convention) is used
## instead of a graphical icon. Revisit once real icon assets exist.
const REQUIREMENT_CATEGORY_TAGS: Dictionary[String, String] = {
	"building": "[Bldg]",
	"equipment": "[Equip]",
	"tarot": "[Tarot]",
	"creature": "[Creature]",
}

## Injectable for tests; defaults to the shell-owned instances discovered via
## the "equipment_forge"/"building_upgrade" groups (see each system's own doc
## comment for why these can't be direct Autoload references).
@export var equipment_forge: EquipmentForge
@export var building_upgrade: BuildingUpgrade

@onready var _input_mode_tracker: InputModeTracker = $InputModeTracker
@onready var _craft_tab_button: Button = $MainLayout/HeaderRow/CraftTabButton
@onready var _imbue_tab_button: Button = $MainLayout/HeaderRow/ImbueTabButton
@onready var _upgrade_tab_button: Button = $MainLayout/HeaderRow/UpgradeTabButton
@onready var _craft_view: Control = $MainLayout/CraftView
@onready var _recipe_list: VBoxContainer = $MainLayout/CraftView/RecipeList
@onready var _imbue_view: Control = $MainLayout/ImbueView
@onready var _item_list: VBoxContainer = $MainLayout/ImbueView/ItemColumn/ItemScroll/ItemList
@onready var _rune_list: VBoxContainer = $MainLayout/ImbueView/RuneColumn/RuneScroll/RuneList
@onready var _anvil: ForgeAnvil = $MainLayout/ImbueView/Anvil
@onready var _imbue_cancel_button: Button = $MainLayout/ImbueView/ItemColumn/CancelSelectionButton
@onready var _imbue_confirm_dialog: ConfirmationDialog = $ImbueConfirmDialog
@onready var _upgrade_view: Control = $MainLayout/UpgradeView
@onready var _upgrade_list: VBoxContainer = $MainLayout/UpgradeView/UpgradeList
@onready var _upgrade_confirm_dialog: ConfirmationDialog = $UpgradeConfirmDialog

## Gap between the rune sockets on an item's row and its right edge, in px.
const SOCKET_ROW_INSET: float = 14.0
const EquipmentInfoPanel := preload("res://src/gameplay/ui/inventory_screen/equipment_info_panel.gd")
const RUNE_ROW_HEIGHT: float = 52.0
const RUNE_ROW_FRAME_SIZE: Vector2 = Vector2(30.0, 36.0)

var _recipe_buttons: Dictionary[StringName, Button] = {}
## recipe_id -> its row in the "Next recipes" section (see _add_next_recipes()).
var _locked_rows: Dictionary[StringName, Control] = {}
var _item_buttons: Dictionary[int, Button] = {}
var _rune_buttons: Dictionary[StringName, Button] = {}
var _upgrade_buttons: Dictionary[StringName, Button] = {}      ## upgrade_id -> the row's purchase Button
var _upgrade_chip_rows: Dictionary[StringName, Control] = {}   ## upgrade_id -> its per-requirement chip HBoxContainer

var _active_tab: int = TAB_CRAFT
var _selected_instance_id: int = -1
var _pending_imbue_rune_id: StringName = &""
## The item a rune is being struck into on the anvil, or -1. Its row keeps
## showing it without that rune until the mark lights there.
var _striking_instance_id: int = -1
var _pending_upgrade_id: StringName = &""
## Ascension reward (2026-11-03): buys one more rune slot on the selected item
## with Ascendant Shards. Built in code under the Cancel button.
var _add_rune_slot_button: Button
var _add_rune_slot_dialog: ConfirmationDialog


func _ready() -> void:
	if equipment_forge == null:
		equipment_forge = get_tree().get_first_node_in_group(&"equipment_forge") as EquipmentForge
	if building_upgrade == null:
		building_upgrade = get_tree().get_first_node_in_group(&"building_upgrade") as BuildingUpgrade

	_craft_tab_button.pressed.connect(_on_tab_button_pressed.bind(TAB_CRAFT))
	_imbue_tab_button.pressed.connect(_on_tab_button_pressed.bind(TAB_IMBUE))
	_upgrade_tab_button.pressed.connect(_on_tab_button_pressed.bind(TAB_UPGRADE))
	_imbue_cancel_button.pressed.connect(_on_cancel_item_selection_pressed)
	_imbue_cancel_button.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CANCEL)
	_imbue_confirm_dialog.confirmed.connect(_on_imbue_confirmed)
	_imbue_confirm_dialog.canceled.connect(_on_imbue_canceled)
	_anvil.rune_set.connect(_on_rune_set)
	_imbue_confirm_dialog.get_cancel_button().set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CANCEL)
	_imbue_confirm_dialog.get_ok_button().set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CONFIRM)
	_upgrade_confirm_dialog.confirmed.connect(_on_upgrade_confirmed)
	_upgrade_confirm_dialog.get_cancel_button().set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CANCEL)
	_upgrade_confirm_dialog.get_ok_button().set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_NONE)
	_input_mode_tracker.input_mode_changed.connect(_on_input_mode_changed)

	GEventBus.recipe_discovered.connect(_on_forge_state_changed)
	GEventBus.hero_equipment_crafted.connect(_on_forge_state_changed)
	GEventBus.item_rune_imbued.connect(_on_forge_state_changed)
	GEventBus.constellation_rune_discovered.connect(_on_forge_state_changed)
	GEventBus.tarot_rune_discovered.connect(_on_forge_state_changed)
	GEventBus.structure_upgraded.connect(_on_forge_state_changed)
	GEventBus.item_added.connect(_on_forge_state_changed)
	GEventBus.item_removed.connect(_on_forge_state_changed)
	GEventBus.item_rune_slot_added.connect(_on_forge_state_changed)
	GEventBus.sanctuary_gold_changed.connect(_on_forge_state_changed)

	_build_add_rune_slot_controls()
	_rebuild_recipe_list()
	_rebuild_item_list()
	_rebuild_rune_list()
	_rebuild_upgrade_list()
	_refresh_anvil_hint()
	_apply_view_visibility()


func disconnect_own_subscriptions() -> void:
	GEventBus.recipe_discovered.disconnect(_on_forge_state_changed)
	GEventBus.hero_equipment_crafted.disconnect(_on_forge_state_changed)
	GEventBus.item_rune_imbued.disconnect(_on_forge_state_changed)
	GEventBus.constellation_rune_discovered.disconnect(_on_forge_state_changed)
	GEventBus.tarot_rune_discovered.disconnect(_on_forge_state_changed)
	GEventBus.structure_upgraded.disconnect(_on_forge_state_changed)
	GEventBus.item_added.disconnect(_on_forge_state_changed)
	GEventBus.item_removed.disconnect(_on_forge_state_changed)
	GEventBus.item_rune_slot_added.disconnect(_on_forge_state_changed)
	GEventBus.sanctuary_gold_changed.disconnect(_on_forge_state_changed)


func _on_forge_state_changed(_a: Variant = null, _b: Variant = null, _c: Variant = null) -> void:
	_rebuild_recipe_list()
	_rebuild_item_list()
	_rebuild_rune_list()
	_rebuild_upgrade_list()
	_refresh_add_rune_slot_button()
	_refresh_anvil_hint()


# ---------------------------------------------------------------------------
# 3-way tab strip (Craft / Imbue / Upgrade Buildings)
# ---------------------------------------------------------------------------

func _on_tab_button_pressed(tab: int) -> void:
	_active_tab = tab
	_anvil.finish()
	_apply_view_visibility()


func _apply_view_visibility() -> void:
	_craft_view.visible = _active_tab == TAB_CRAFT
	_imbue_view.visible = _active_tab == TAB_IMBUE
	_upgrade_view.visible = _active_tab == TAB_UPGRADE
	_style_tab_strip()


## 2026-10-10 UI pass: the three tabs were bare default buttons sized to
## their text with no active-tab state. Now equal-width, with the active tab
## filled (filled-vs-outline, never color-only), and the list views sit on a
## padded dark panel like every other room.
func _style_tab_strip() -> void:
	var tabs: Dictionary[int, Button] = {TAB_CRAFT: _craft_tab_button, TAB_IMBUE: _imbue_tab_button, TAB_UPGRADE: _upgrade_tab_button}
	for tab: int in tabs:
		var button: Button = tabs[tab]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0, 40)
		var box: StyleBoxFlat = ShellChromeStyle.chrome_button_stylebox(tab == _active_tab)
		button.add_theme_stylebox_override("normal", box)
		button.add_theme_stylebox_override("hover", box)
	for view: Control in [_craft_view, _upgrade_view]:
		if view is PanelContainer and not view.has_theme_stylebox_override("panel"):
			var panel_box: StyleBoxFlat = ShellChromeStyle.chrome_panel_stylebox()
			panel_box.bg_color = ShellChromeStyle.UI_CHROME.darkened(0.25)
			panel_box.set_content_margin_all(16.0)
			view.add_theme_stylebox_override("panel", panel_box)


func get_active_tab() -> int:
	return _active_tab


## Back-compat accessor — Craft was tab 0 both before and after this
## restructure, so this still reads correctly for any existing caller.
func is_showing_craft() -> bool:
	return _active_tab == TAB_CRAFT


# ---------------------------------------------------------------------------
# Craft tab — equipment recipe list (see class doc comment for why this is
# not literally Crafting's own reused panel)
# ---------------------------------------------------------------------------

func _rebuild_recipe_list() -> void:
	for child: Node in _recipe_list.get_children():
		child.queue_free()
	_recipe_buttons.clear()
	_locked_rows.clear()

	if equipment_forge == null:
		return
	var all_recipes: Dictionary[StringName, EquipmentRecipeResource] = GGameDataRegistry.get_all_equipment_recipes()
	var recipe_ids: Array = all_recipes.keys()
	IdSort.by_name(recipe_ids)

	for recipe_id: StringName in recipe_ids:
		if not equipment_forge.is_discovered(recipe_id):
			continue  # undiscovered recipes are not shown -- matches Crafting's own discovery-gated visibility
		var recipe: EquipmentRecipeResource = all_recipes[recipe_id]
		var button: Button = _create_recipe_button(recipe)
		_recipe_list.add_child(button)
		_recipe_buttons[recipe_id] = button
	if _recipe_buttons.is_empty():
		_add_empty_label(_recipe_list, tr("FORGE_RECIPES_EMPTY"), tr("FORGE_EMPTY_CTA_DEFENSE"), &"ROOM_DEFENSE_BUILDING")
	_add_next_recipes()


# ---------------------------------------------------------------------------
# Next recipes (2026-11-02): gear is priced across the whole campaign and a
# recipe only appears above once it is affordable, so the player needs to see
# what they are saving toward. Up to NEXT_RECIPE_COUNT undiscovered recipes
# (EquipmentForge.get_next_locked_recipes()), each with have/need per input
# and, when its tech is not researched yet, which tech it needs. Read-only
# rows: not focusable, nothing to press.
# ---------------------------------------------------------------------------

const NEXT_RECIPE_COUNT: int = 3
const LOCKED_TEXT_ALPHA: float = 0.75
## Display keys for cost axes that are not a specific material id.
const COST_KEY_LABELS: Dictionary[StringName, String] = {
	&"Material": "FORGE_COST_MATERIAL",
	&"Common": "FORGE_COST_COMMON",
	&"Uncommon": "FORGE_COST_UNCOMMON",
	&"Rare": "FORGE_COST_RARE",
}


func _add_next_recipes() -> void:
	var locked: Array[EquipmentRecipeResource] = equipment_forge.get_next_locked_recipes(NEXT_RECIPE_COUNT)
	if locked.is_empty():
		return
	var header := Label.new()
	header.name = "NextRecipesHeader"
	header.text = tr("FORGE_NEXT_RECIPES_HEADER")
	header.uppercase = true
	header.add_theme_color_override("font_color", ShellChromeStyle.UI_ACCENT)
	_recipe_list.add_child(header)
	for recipe: EquipmentRecipeResource in locked:
		var row: Control = _create_locked_row(recipe)
		_recipe_list.add_child(row)
		_locked_rows[recipe.recipe_id] = row


func _create_locked_row(recipe: EquipmentRecipeResource) -> Control:
	var row := HBoxContainer.new()
	row.name = "Locked_%s" % String(recipe.recipe_id)
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lock := PixelLockGlyph.new()
	lock.custom_minimum_size = Vector2(20, 24)
	lock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lock.color = Color(ShellChromeStyle.UI_PARCHMENT, 0.45)
	row.add_child(lock)
	var label := Label.new()
	label.name = "Text"
	label.text = locked_recipe_text(recipe)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_color_override("font_color", Color(ShellChromeStyle.UI_PARCHMENT, LOCKED_TEXT_ALPHA))
	row.add_child(label)
	return row


## "Steelwrought Helm  ·  34/130 Common, 2/16 Uncommon, 0/12 Iron Ore", plus a
## second line "Needs Production II" while the recipe's tech is not researched.
func locked_recipe_text(recipe: EquipmentRecipeResource) -> String:
	var parts: PackedStringArray = []
	for entry: Dictionary in EquipmentForge.get_input_progress(recipe):
		parts.append(tr("FORGE_COST_PROGRESS") % [entry["have"], entry["need"], _cost_key_label(entry["key"])])
	var text: String = "%s  ·  %s" % [_item_display_name(recipe.output_item_id), ", ".join(parts)]
	if not equipment_forge.is_tech_gate_open(recipe):
		var node: TechNodeResource = GGameDataRegistry.get_tech_node(recipe.tech_prerequisite)
		var tech_name: String = TechNodeLabel.display_name(node) if node != null else String(recipe.tech_prerequisite)
		text += "\n" + tr("FORGE_NEXT_RECIPE_NEEDS_TECH") % tech_name
	return text


func _cost_key_label(key: StringName) -> String:
	if COST_KEY_LABELS.has(key):
		return tr(COST_KEY_LABELS[key])
	return _item_display_name(key)


func _create_recipe_button(recipe: EquipmentRecipeResource) -> Button:
	var button := Button.new()
	button.name = "Recipe_%s" % String(recipe.recipe_id)
	button.focus_mode = Control.FOCUS_ALL
	button.clip_text = true
	button.text = _recipe_entry_text(recipe)
	if _is_blocked_by_full_bag(recipe.recipe_id):
		button.tooltip_text = tr("FORGE_RECIPE_BAG_FULL_TOOLTIP")
	# Recipes that can't be crafted right now (materials, gold or bag room
	# short) read dimmed, so the craftable ones stand out at a glance
	# (2026-12-05 live check: every row looked the same). Still focusable,
	# so the tag stays readable and gamepad focus keeps its order.
	if not can_craft_now(recipe.recipe_id):
		var dim := Color(ShellChromeStyle.UI_PARCHMENT, UNAVAILABLE_RECIPE_ALPHA)
		for color_name: StringName in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color"]:
			button.add_theme_color_override(color_name, dim)
	button.pressed.connect(_on_recipe_pressed.bind(recipe.recipe_id))
	_wire_focus_ring(button)
	return button


## Display name from the output item, localized craftable tag (2026-10-04
## smoke check -- previously "iron_sword_recipe [MISSING_MATERIALS]").
func _recipe_entry_text(recipe: EquipmentRecipeResource) -> String:
	var gold_cost: int = equipment_forge.craft_gold_cost(recipe.recipe_id)
	var craftable_tag: String = tr("FORGE_RECIPE_MISSING")
	if equipment_forge.has_recipe_materials(recipe.recipe_id):
		craftable_tag = tr("FORGE_RECIPE_CRAFTABLE") if GSanctuaryGold.can_afford(gold_cost) else tr("FORGE_NOT_ENOUGH_GOLD")
	if _is_blocked_by_full_bag(recipe.recipe_id):
		craftable_tag = tr("FORGE_RECIPE_BAG_FULL")
	return "%s  ·  %s  ·  %s" % [_item_display_name(recipe.output_item_id), tr("FORGE_GOLD_COST") % gold_cost, craftable_tag]


## Text alpha of a recipe row that can't be crafted right now.
const UNAVAILABLE_RECIPE_ALPHA: float = 0.5


## True when pressing recipe_id's row would craft it now: materials, gold and
## a free bag slot all in hand. Drives the row's dimmed look.
func can_craft_now(recipe_id: StringName) -> bool:
	return equipment_forge != null and equipment_forge.is_craftable(recipe_id) \
		and equipment_forge.has_room_for_output(recipe_id)


## Materials ready but resolve_craft() would reject for lack of a free slot
## -- tagged so the press doesn't read as a silent no-op (2026-10-10).
func _is_blocked_by_full_bag(recipe_id: StringName) -> bool:
	return equipment_forge.is_craftable(recipe_id) and not equipment_forge.has_room_for_output(recipe_id)


static func _item_display_name(item_id: StringName) -> String:
	var definition: ItemDefinitionResource = GGameDataRegistry.get_item_definition(item_id)
	return definition.display_name if definition != null and definition.display_name != "" else String(item_id).capitalize()


## Empty list: say why instead of a silent blank column.
## Empty state (2026-10-25 AAA UI pass): the Forge's anvil glyph, the
## explanation, and -- when the way forward is another room -- a button that
## takes the player there (GEventBus.sanctuary_room_requested), instead of one
## line of text floating in an empty panel. Centered in its list's panel.
const EMPTY_STATE_GLYPH: Texture2D = preload("res://assets/art/ui/tab_equipment_forge.png")


static func _add_empty_label(list: VBoxContainer, text: String, cta_text: String = "", cta_target: StringName = &"") -> void:
	var state := VBoxContainer.new()
	state.name = "EmptyState"
	state.alignment = BoxContainer.ALIGNMENT_CENTER
	state.size_flags_vertical = Control.SIZE_EXPAND_FILL
	state.add_theme_constant_override("separation", 14)

	var glyph := TextureRect.new()
	glyph.texture = EMPTY_STATE_GLYPH
	glyph.custom_minimum_size = Vector2(88, 88)
	glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	glyph.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	glyph.modulate = Color(1, 1, 1, 0.35)
	state.add_child(glyph)

	var label := Label.new()
	label.name = "EmptyLabel"
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(240, 0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_color_override("font_color", Color(ShellChromeStyle.UI_PARCHMENT, 0.8))
	state.add_child(label)

	if not cta_text.is_empty() and cta_target != &"":
		var cta := Button.new()
		cta.name = "EmptyStateCta"
		cta.text = cta_text
		cta.focus_mode = Control.FOCUS_ALL
		cta.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cta.custom_minimum_size = Vector2(0, 44)
		cta.add_theme_stylebox_override("normal", ShellChromeStyle.skin_launch())
		cta.add_theme_stylebox_override("hover", ShellChromeStyle.skin_launch())
		cta.add_theme_stylebox_override("pressed", ShellChromeStyle.skin_launch(&"pressed"))
		cta.add_theme_color_override("font_color", ShellChromeStyle.UI_PARCHMENT)
		cta.pressed.connect(func() -> void: GEventBus.sanctuary_room_requested.emit(cta_target))
		state.add_child(cta)
	list.add_child(state)


## GDD: single-confirm, matching Crafting's own convention. resolve_craft()
## is itself already a safe no-op on an ineligible target.
func _on_recipe_pressed(recipe_id: StringName) -> void:
	equipment_forge.resolve_craft(recipe_id)


# ---------------------------------------------------------------------------
# Imbue tab — item selection (step 1 of 2, see class doc comment for the
# 3-way -> 2-way scoping note)
# ---------------------------------------------------------------------------

func _rebuild_item_list() -> void:
	var focused: int = _focused_row(_item_buttons)
	for child: Node in _item_list.get_children():
		child.queue_free()
	_item_buttons.clear()

	for i: int in range(GInventory.get_slot_count()):
		var contents: Dictionary = _contents_on_show(GInventory.get_slot_contents(i))
		if contents.is_empty():
			continue
		var rune_slot_count: int = contents.get("rune_slot_count", 0) as int
		var imbued_runes: Array = contents.get("imbued_runes", [])
		var instance_id: int = contents["instance_id"] as int
		if rune_slot_count <= 0:
			continue  # not an imbuable item
		if imbued_runes.size() >= rune_slot_count and (equipment_forge == null or equipment_forge.add_rune_slot_cost(instance_id) < 0):
			continue  # full, and cannot buy another slot (2026-11-03)
		var button: Button = _create_item_button(instance_id, contents)
		_item_list.add_child(button)
		_item_buttons[instance_id] = button
	if _item_buttons.is_empty():
		_add_empty_label(_item_list, tr("FORGE_IMBUE_ITEMS_EMPTY"))
	_refocus_row(_item_buttons, focused)


## Which row of a list has the focus, or -1.
func _focused_row(buttons: Dictionary) -> int:
	return buttons.values().find(get_viewport().gui_get_focus_owner())


## Gives the focus back after a rebuild: to the same place in the list, or the
## last row when that one is gone. Keyboard and gamepad would lose it otherwise.
func _refocus_row(buttons: Dictionary, row: int) -> void:
	if row != -1 and not buttons.is_empty():
		(buttons.values()[mini(row, buttons.size() - 1)] as Button).grab_focus()


## An item as its row shows it: while a rune is being struck into it, still
## without that rune.
func _contents_on_show(contents: Dictionary) -> Dictionary:
	if contents.is_empty() or _striking_instance_id == -1 or contents["instance_id"] != _striking_instance_id:
		return contents
	var before: Dictionary = contents.duplicate()
	var runes: Array = (contents.get("imbued_runes", []) as Array).duplicate()
	runes.pop_back()
	before["imbued_runes"] = runes
	return before


func _create_item_button(instance_id: int, contents: Dictionary) -> Button:
	var button := Button.new()
	button.name = "Item_%d" % instance_id
	button.focus_mode = Control.FOCUS_ALL
	button.clip_text = true
	var rune_slot_count: int = contents.get("rune_slot_count", 0) as int
	var imbued_count: int = (contents.get("imbued_runes", []) as Array).size()
	button.text = tr("FORGE_ITEM_SLOTS_FREE") % [_item_display_name(StringName(contents["item_id"])), rune_slot_count - imbued_count, rune_slot_count]
	var sockets := RuneSocketRow.new()
	sockets.show_contents(contents)
	sockets.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	sockets.offset_right = -SOCKET_ROW_INSET
	sockets.offset_left = -SOCKET_ROW_INSET - sockets.row_width()
	button.add_child(sockets)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_style_imbue_row(button, 14.0, SOCKET_ROW_INSET * 2.0 + sockets.row_width(), instance_id == _selected_instance_id)
	button.pressed.connect(_on_item_pressed.bind(instance_id))
	_wire_focus_ring(button)
	return button


## Room for a row's sockets or rune, and a filled look for the chosen item.
func _style_imbue_row(button: Button, left: float, right: float, chosen: bool) -> void:
	for state: StringName in [&"normal", &"hover", &"pressed", &"disabled"]:
		var box: StyleBoxTexture = ShellChromeStyle.skin_button(&"active" if chosen else state)
		box.content_margin_left = left
		box.content_margin_right = right
		button.add_theme_stylebox_override(state, box)


func _on_item_pressed(instance_id: int) -> void:
	_select_item(instance_id)


func _on_cancel_item_selection_pressed() -> void:
	_select_item(-1)


## Puts an item on the anvil and marks its row; -1 clears both.
func _select_item(instance_id: int) -> void:
	_selected_instance_id = instance_id
	_anvil.show_item(GInventory.get_slot_contents_by_instance_id(instance_id) if instance_id != -1 else {})
	_imbue_cancel_button.visible = instance_id != -1
	_rebuild_item_list()
	_refresh_add_rune_slot_button()
	_refresh_anvil_hint()


func _has_free_rune_slot(contents: Dictionary) -> bool:
	return (contents.get("imbued_runes", []) as Array).size() < int(contents.get("rune_slot_count", 0))


## What to do next, under the anvil.
func _refresh_anvil_hint() -> void:
	var key: String = "FORGE_ANVIL_CHOOSE_ITEM"
	if _selected_instance_id != -1:
		if not _has_free_rune_slot(GInventory.get_slot_contents_by_instance_id(_selected_instance_id)):
			key = "FORGE_ANVIL_FULL"
		elif _rune_buttons.is_empty():
			key = "FORGE_ANVIL_NO_RUNES"
		else:
			key = "FORGE_ANVIL_CHOOSE_RUNE"
	_anvil.set_hint(tr(key) % SanctuaryGold.IMBUE_COST if key == "FORGE_ANVIL_CHOOSE_RUNE" else tr(key))


# ---------------------------------------------------------------------------
# Extra rune slot (Ascension reward, design/quick-specs/
# ascension-rewards-2026-11-03.md)
# ---------------------------------------------------------------------------

func _build_add_rune_slot_controls() -> void:
	_add_rune_slot_button = Button.new()
	_add_rune_slot_button.name = "AddRuneSlotButton"
	_add_rune_slot_button.focus_mode = Control.FOCUS_ALL
	_add_rune_slot_button.visible = false
	_add_rune_slot_button.pressed.connect(_on_add_rune_slot_pressed)
	_wire_focus_ring(_add_rune_slot_button)
	var column: Node = _imbue_cancel_button.get_parent()
	column.add_child(_add_rune_slot_button)
	column.move_child(_add_rune_slot_button, _imbue_cancel_button.get_index() + 1)
	_add_rune_slot_dialog = ConfirmationDialog.new()
	_add_rune_slot_dialog.name = "AddRuneSlotConfirmDialog"
	_add_rune_slot_dialog.confirmed.connect(_on_add_rune_slot_confirmed)
	_add_rune_slot_dialog.get_cancel_button().set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CANCEL)
	_add_rune_slot_dialog.get_ok_button().set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CONFIRM)
	add_child(_add_rune_slot_dialog)


## Hidden with no item selected; "Rune slots maxed" at the cap; otherwise the
## shard price, disabled while the player has too few shards.
func _refresh_add_rune_slot_button() -> void:
	if _add_rune_slot_button == null:
		return
	_add_rune_slot_button.visible = _selected_instance_id != -1 and equipment_forge != null
	if not _add_rune_slot_button.visible:
		return
	var cost: int = equipment_forge.add_rune_slot_cost(_selected_instance_id)
	if cost < 0:
		_add_rune_slot_button.text = tr("FORGE_ADD_RUNE_SLOT_MAXED")
		_add_rune_slot_button.disabled = true
		return
	var gold_cost: int = equipment_forge.add_rune_slot_gold_cost(_selected_instance_id)
	_add_rune_slot_button.text = tr("FORGE_ADD_RUNE_SLOT") % [cost, gold_cost]
	_add_rune_slot_button.disabled = GInventory.count_by_material_id(AscensionRewards.SHARD_ITEM_ID) < cost 			or not GSanctuaryGold.can_afford(gold_cost)


func _on_add_rune_slot_pressed() -> void:
	if _selected_instance_id == -1:
		return
	var cost: int = equipment_forge.add_rune_slot_cost(_selected_instance_id)
	if cost < 0:
		return
	var contents: Dictionary = GInventory.get_slot_contents_by_instance_id(_selected_instance_id)
	_add_rune_slot_dialog.dialog_text = tr("FORGE_ADD_RUNE_SLOT_CONFIRM") % [cost, equipment_forge.add_rune_slot_gold_cost(_selected_instance_id), _item_display_name(StringName(contents.get("item_id", "")))]
	_add_rune_slot_dialog.popup_centered()


func _on_add_rune_slot_confirmed() -> void:
	if _selected_instance_id == -1:
		return
	equipment_forge.resolve_add_rune_slot(_selected_instance_id)
	_select_item(_selected_instance_id)


func get_add_rune_slot_button() -> Button:
	return _add_rune_slot_button


func get_selected_instance_id() -> int:
	return _selected_instance_id


# ---------------------------------------------------------------------------
# Imbue tab — rune pool (step 2 of 2) + two-step confirmation
# ---------------------------------------------------------------------------

func _rebuild_rune_list() -> void:
	var focused: int = _focused_row(_rune_buttons)
	for child: Node in _rune_list.get_children():
		child.queue_free()
	_rune_buttons.clear()

	if equipment_forge == null:
		return
	var all_runes: Dictionary[StringName, Dictionary] = equipment_forge.get_all_available_runes()
	var rune_ids: Array = all_runes.keys()
	IdSort.by_name(rune_ids)

	for rune_id: StringName in rune_ids:
		var entry: Dictionary = all_runes[rune_id]
		if not (entry.get("is_known", true) as bool):
			continue  # orphaned rune -- retained but unselectable (Story 015 AC-25)
		var button: Button = _create_rune_button(rune_id, entry)
		_rune_list.add_child(button)
		_rune_buttons[rune_id] = button
	if _rune_buttons.is_empty():
		_add_empty_label(_rune_list, tr("FORGE_RUNES_EMPTY"))
	_refocus_row(_rune_buttons, focused)


## A rune's row: its frame (which tells the source by shape), its name, where it
## came from and what it does.
func _create_rune_button(rune_id: StringName, entry: Dictionary) -> Button:
	var button := Button.new()
	button.name = "Rune_%s" % String(rune_id)
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size.y = RUNE_ROW_HEIGHT
	button.disabled = not GSanctuaryGold.can_afford(SanctuaryGold.IMBUE_COST)
	_style_imbue_row(button, 0.0, 0.0, false)

	var row := HBoxContainer.new()
	row.name = "Row"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 12.0
	row.offset_right = -14.0
	row.add_theme_constant_override("separation", 10)
	row.modulate.a = UNAVAILABLE_RECIPE_ALPHA if button.disabled else 1.0
	button.add_child(row)

	var frame := RuneFrame.new()
	frame.name = "Frame"
	frame.source = String(entry.get("rune_source", ""))
	frame.custom_minimum_size = RUNE_ROW_FRAME_SIZE
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(frame)

	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.add_theme_constant_override("separation", -3)
	row.add_child(lines)
	var title := HBoxContainer.new()
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(title)
	_add_rune_label(title, "RuneName", _rune_display_name(rune_id), 17, 1.0).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_rune_label(title, "Source", frame.source.capitalize(), 13, 0.65)
	_add_rune_label(lines, "Effect", _rune_effect_text(rune_id), 14, 0.8)

	button.pressed.connect(_on_rune_pressed.bind(rune_id))
	_wire_focus_ring(button)
	return button


func _add_rune_label(parent: Control, label_name: String, text: String, font_size: int, alpha: float) -> Label:
	var label := Label.new()
	label.name = label_name
	label.text = text
	if label_name != "Source":
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color(ShellChromeStyle.UI_PARCHMENT, alpha))
	parent.add_child(label)
	return label


## "rune_apex_predator" -> "Apex Predator"; a constellation's rune bears its name.
func _rune_display_name(rune_id: StringName) -> String:
	var id: String = String(rune_id).trim_prefix("rune_")
	return Constellation.name_of(id) if Constellation.SHAPE_N.has(id) else id.capitalize()


func _rune_effect_text(rune_id: StringName) -> String:
	return EquipmentInfoPanel.delta_text(EquipmentForge.resolve_rune_stat_delta(rune_id))


## GDD: selecting a rune (step 3 of the original 3-way flow, step 2 here)
## brings it to the anvil and opens the two-step confirmation modal -- never
## imbues directly on this press. Without an item that can take it, the hint
## under the anvil says what is missing instead.
func _on_rune_pressed(rune_id: StringName) -> void:
	var contents: Dictionary = GInventory.get_slot_contents_by_instance_id(_selected_instance_id) if _selected_instance_id != -1 else {}
	if not _has_free_rune_slot(contents):
		_anvil.nudge_hint()
		return
	_pending_imbue_rune_id = rune_id
	var button: Button = _rune_buttons[rune_id]
	_anvil.stage_rune(String(equipment_forge.get_available_rune(rune_id).get("rune_source", "")), button.global_position + Vector2(27.0, button.size.y / 2.0))
	button.modulate.a = UNAVAILABLE_RECIPE_ALPHA
	_imbue_confirm_dialog.dialog_text = tr("EQUIPFORGE_IMBUE_CONFIRM_TEXT") % [_rune_display_name(rune_id), _rune_effect_text(rune_id),
			_item_display_name(StringName(contents["item_id"])), SanctuaryGold.IMBUE_COST]
	_imbue_confirm_dialog.reset_size()  # or it stays as wide as the longest text so far
	_imbue_confirm_dialog.popup_centered()
	_place_under_the_item(_imbue_confirm_dialog)


## Moves the dialog down so that it leaves the item and its rune in view.
func _place_under_the_item(dialog: Window) -> void:
	var room: Vector2 = get_viewport_rect().size
	var left: float = _anvil.global_position.x + (_anvil.size.x - float(dialog.size.x)) / 2.0
	dialog.position = Vector2i(roundi(clampf(left, 0.0, maxf(room.x - float(dialog.size.x), 0.0))),
			roundi(maxf(room.y - float(dialog.size.y) - DIALOG_BOTTOM_GAP, 0.0)))


const DIALOG_BOTTOM_GAP: float = 12.0


func _on_imbue_canceled() -> void:
	if _rune_buttons.has(_pending_imbue_rune_id):
		_rune_buttons[_pending_imbue_rune_id].modulate.a = 1.0
	_pending_imbue_rune_id = &""
	_anvil.unstage_rune()


## The rune is spent here and now; the anvil then plays how it goes in.
func _on_imbue_confirmed() -> void:
	if _selected_instance_id == -1 or _pending_imbue_rune_id == &"":
		return
	_striking_instance_id = _selected_instance_id
	if equipment_forge.resolve_imbue(_selected_instance_id, _pending_imbue_rune_id):
		_pending_imbue_rune_id = &""
		_anvil.strike(GInventory.get_slot_contents_by_instance_id(_selected_instance_id))
	else:
		_striking_instance_id = -1
		_on_imbue_canceled()


## The mark is lit: the item's row catches up. An item that can still take a
## rune stays chosen; a finished one leaves the list and only stays on the anvil.
func _on_rune_set() -> void:
	var instance_id: int = _striking_instance_id
	_striking_instance_id = -1
	_rebuild_item_list()
	if _selected_instance_id == instance_id and not _item_buttons.has(instance_id):
		_selected_instance_id = -1
		_imbue_cancel_button.visible = false
		_refresh_add_rune_slot_button()
		_refresh_anvil_hint()


# ---------------------------------------------------------------------------
# Upgrade Buildings tab — Defense Building structures gated on a
# recipe-style combination of building/equipment/tarot/creature requirements.
# See design/gdd/building-upgrade.md Rule 2/2a/6a.
# ---------------------------------------------------------------------------

func _rebuild_upgrade_list() -> void:
	for child: Node in _upgrade_list.get_children():
		child.queue_free()
	_upgrade_buttons.clear()
	_upgrade_chip_rows.clear()

	if building_upgrade == null:
		return
	var all_upgrades: Dictionary[StringName, BuildingUpgradeResource] = GGameDataRegistry.get_all_building_upgrades()
	var upgrade_ids: Array = all_upgrades.keys()
	IdSort.by_name(upgrade_ids)

	for upgrade_id: StringName in upgrade_ids:
		if not building_upgrade.is_visible(upgrade_id):
			continue  # target structure not yet built -- Rule 3
		var upgrade: BuildingUpgradeResource = all_upgrades[upgrade_id]
		var row: VBoxContainer = _create_upgrade_row(upgrade)
		_upgrade_list.add_child(row)
	if _upgrade_list.get_children().all(func(c: Node) -> bool: return c.is_queued_for_deletion()):
		_add_empty_label(_upgrade_list, tr("FORGE_UPGRADES_EMPTY"), tr("FORGE_EMPTY_CTA_DEFENSE"), &"ROOM_DEFENSE_BUILDING")


## Rule 2a/AC-6/AC-6b: each upgrade renders as a header purchase Button
## (unchanged single-confirm interaction) plus one chip row beneath it with
## an independent Label per requirements entry -- category tag, resolved
## display name, and satisfied/unmet state, never a single collapsed
## pass/fail flag for the whole upgrade (the previous READY/
## REQUIREMENTS_UNMET binary tag this replaces).
func _create_upgrade_row(upgrade: BuildingUpgradeResource) -> VBoxContainer:
	var row := VBoxContainer.new()
	row.name = "UpgradeRow_%s" % String(upgrade.upgrade_id)

	var header := Button.new()
	header.name = "Header"
	header.focus_mode = Control.FOCUS_ALL
	header.clip_text = true
	header.text = _upgrade_header_text(upgrade)
	header.disabled = building_upgrade.is_purchased(upgrade.upgrade_id)
	header.pressed.connect(_on_upgrade_pressed.bind(upgrade.upgrade_id))
	_wire_focus_ring(header)
	row.add_child(header)
	_upgrade_buttons[upgrade.upgrade_id] = header

	var chip_row := HBoxContainer.new()
	chip_row.name = "RequirementChips"
	var status: Dictionary[String, bool] = building_upgrade.get_requirement_status(upgrade.upgrade_id)
	for category: String in upgrade.requirements:
		var identifier: StringName = upgrade.requirements[category]
		var satisfied: bool = status.get(category, false)
		var chip := Label.new()
		chip.name = "Chip_%s" % category
		chip.text = _requirement_chip_text(category, identifier, satisfied)
		chip_row.add_child(chip)
	row.add_child(chip_row)
	_upgrade_chip_rows[upgrade.upgrade_id] = chip_row

	return row


func _upgrade_header_text(upgrade: BuildingUpgradeResource) -> String:
	if building_upgrade.is_purchased(upgrade.upgrade_id):
		return "%s [PURCHASED]" % String(upgrade.upgrade_id)
	var tag: String = "PURCHASABLE" if building_upgrade.can_purchase(upgrade.upgrade_id) else "VISIBLE_LOCKED"
	return "%s [%s]" % [String(upgrade.upgrade_id), tag]


## AC-6: satisfied (checkmark) vs unmet (cross), non-color-safe by symbol
## alone. AC-6b: REQUIREMENT_CATEGORY_TAGS gives each category its own
## distinct bracketed text tag (no icon assets exist for these 4 categories
## yet -- see the const's own doc comment), so a colorblind player can tell
## categories apart without relying on color.
func _requirement_chip_text(category: String, identifier: StringName, satisfied: bool) -> String:
	var state_glyph: String = "✓" if satisfied else "✗"  # checkmark / cross
	var category_tag: String = REQUIREMENT_CATEGORY_TAGS.get(category, "[%s]" % category)
	return "%s %s %s" % [state_glyph, category_tag, _resolve_requirement_display_name(category, identifier)]


## AC-6: resolves the specific target's player-facing name, never a raw
## StringName id. Only ItemDefinitionResource ("equipment") has a real
## display_name field in this project today -- StructureResource,
## SpeciesResource, and TarotCardResource carry no display-name field at
## all (confirmed by reading each Resource script directly, not assumed).
## Adding one to any of those 3 is a data-model change outside this UI
## story's own scope, so a title-cased id is used as an honest fallback for
## those categories -- still player-facing text, not the flat internal id,
## but not a genuinely authored name either. Flagged here, not silently
## passed off as equivalent to the equipment case.
func _resolve_requirement_display_name(category: String, identifier: StringName) -> String:
	match category:
		"building":
			return _title_case(String(identifier))
		"equipment":
			var definition: ItemDefinitionResource = GGameDataRegistry.get_item_definition(identifier)
			return definition.display_name if definition != null else _title_case(String(identifier))
		"tarot":
			return _title_case(String(identifier))
		"creature":
			return _title_case(String(identifier))
		_:
			return String(identifier)


func _title_case(raw_id: String) -> String:
	var words: PackedStringArray = raw_id.replace("_", " ").split(" ", false)
	var titled: PackedStringArray = []
	for word: String in words:
		titled.append(word.capitalize())
	return " ".join(titled)


func _on_upgrade_pressed(upgrade_id: StringName) -> void:
	if not building_upgrade.can_purchase(upgrade_id):
		return
	_pending_upgrade_id = upgrade_id
	_upgrade_confirm_dialog.dialog_text = tr("FORGE_UPGRADE_CONFIRM_TEXT")
	_upgrade_confirm_dialog.popup_centered()


func _on_upgrade_confirmed() -> void:
	if _pending_upgrade_id == &"":
		return
	building_upgrade.resolve_upgrade(_pending_upgrade_id)
	_pending_upgrade_id = &""


func get_upgrade_button(upgrade_id: StringName) -> Button:
	return _upgrade_buttons.get(upgrade_id)


## Test/inspection accessor (Story 003, AC-6/AC-6b) -- the HBoxContainer
## holding one Label chip per requirements entry for this upgrade, or null
## if the upgrade isn't currently listed (e.g. HIDDEN, Rule 3).
func get_upgrade_chip_row(upgrade_id: StringName) -> Control:
	return _upgrade_chip_rows.get(upgrade_id)


# ---------------------------------------------------------------------------
# Focus ring (ADR-0011, matches the other room screens)
# ---------------------------------------------------------------------------

func _wire_focus_ring(button: Button) -> void:
	var focus_ring := Panel.new()
	focus_ring.name = "FocusRing"
	var ring_style := StyleBoxFlat.new()
	ring_style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	ring_style.border_width_left = 2
	ring_style.border_width_right = 2
	ring_style.border_width_top = 2
	ring_style.border_width_bottom = 2
	ring_style.border_color = FOCUS_RING_COLOR
	focus_ring.add_theme_stylebox_override("panel", ring_style)
	focus_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_ring.visible = false
	focus_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	button.add_child(focus_ring)
	button.focus_entered.connect(_on_button_focus_changed.bind(button, focus_ring))
	button.focus_exited.connect(_on_button_focus_changed.bind(button, focus_ring))


func _on_button_focus_changed(button: Button, ring: Panel) -> void:
	ring.visible = button.has_focus() and _input_mode_tracker.is_focus_ring_visible()


func _on_input_mode_changed(_mode: InputModeTracker.InputMode) -> void:
	for buttons: Dictionary in [_recipe_buttons, _item_buttons, _rune_buttons, _upgrade_buttons]:
		for key: Variant in buttons.keys():
			var button: Button = buttons[key]
			var ring: Panel = button.get_node_or_null("FocusRing") as Panel
			if ring != null:
				ring.visible = button.has_focus() and _input_mode_tracker.is_focus_ring_visible()


# ---------------------------------------------------------------------------
# Test/inspection accessors
# ---------------------------------------------------------------------------

func get_recipe_button(recipe_id: StringName) -> Button:
	return _recipe_buttons.get(recipe_id)


func get_item_button(instance_id: int) -> Button:
	return _item_buttons.get(instance_id)


func get_rune_button(rune_id: StringName) -> Button:
	return _rune_buttons.get(rune_id)


## Test/inspection accessor: the "Next recipes" row for `recipe_id`, or null
## when it is not one of the shown locked recipes.
func get_locked_recipe_row(recipe_id: StringName) -> Control:
	return _locked_rows.get(recipe_id)
