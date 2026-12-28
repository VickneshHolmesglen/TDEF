extends Control

## Menagerie Screen (Sanctuary UI Story 005's Room Hosting scope, epic-10).
##
## GDD source: design/gdd/menagerie.md — UI Requirements section (roster
## strip, tend interaction, breeding-pen multi-select-then-confirm, sacrifice
## two-step confirmation).
## ADR: docs/architecture/adr-0011-ui-dual-focus-handling.md (focus/hover),
##      docs/architecture/adr-0026-menagerie-creature-lifecycle.md (data side)
##
## Scope, honestly bounded: the GDD's own "habitat diorama as primary view"
## layout requires real creature/diorama art that doesn't exist anywhere in
## this project (matches Sanctuary UI's own diorama gap, Story 013). This
## screen implements every INTERACTION the GDD specifies (roster review,
## tend, breeding multi-select, sacrifice confirmation) against a roster-list
## primary view instead of a habitat-diorama primary view — a real, honest
## simplification, not a placeholder. Re-skin around real art once it exists;
## no interaction logic here should need to change.
##
## Root is a plain Control, matching inventory_screen.gd's precedent (no
## pause-while-open requirement). No class_name — matches inventory_screen.gd/
## pause_menu.gd's TD-workflow-001 precedent (headless class-cache fragility).
##
## Gamepad model deviation, flagged: the GDD specifies one context-sensitive
## confirm button (tend / add-to-breeding-selection / open sacrifice) whose
## meaning depends on current mode. This screen instead exposes 3 explicit
## per-creature actions (Tend, Select for Breeding, Sacrifice) as separate
## buttons — functionally equivalent and fully gamepad-navigable (each is a
## normal focusable Button), but not literally "single confirm, mode-
## dependent." Simpler to implement and test correctly; revisit if a UX
## pass specifically requires the single-button variant.
##
## Tending is feeding and petting (design/quick-specs/creature-care-2026-12-28.md):
## three treats and a Pet button under the 3D figure, for HABITAT creatures
## only. Neither has a cooldown; the bond line says when a creature is content,
## which means no more bond until the next mission.

const EquipmentInfoPanel = preload("res://src/gameplay/ui/inventory_screen/equipment_info_panel.gd")
const FOCUS_RING_COLOR: Color = FocusRingFactory.FOCUS_RING_COLOR  ## HD-2D skin gold

## species_id -> art lookup. All 5 species generated this session have art.
## Closes this screen's own flagged "no real creature art" simplification —
## surfaced as each roster button's built-in Button.icon (Godot's own
## text+icon layout) rather than a bespoke child Control, since Menagerie's
## CreatureInstance (unlike MonsterEntity) is a plain RefCounted with no
## scene-tree presence of its own to hang a dedicated presentation node off.
const ROSTER_ICON_MAX_WIDTH: int = 32

const SPECIES_TEXTURES: Dictionary[StringName, Texture2D] = {
	&"glimmer_hare": preload("res://assets/art/species/glimmer_hare.png"),
	&"mossback_toad": preload("res://assets/art/species/mossback_toad.png"),
	&"emberwing_moth": preload("res://assets/art/species/emberwing_moth.png"),
	&"duskfang_fox": preload("res://assets/art/species/duskfang_fox.png"),
	&"aurora_stag": preload("res://assets/art/species/aurora_stag.png"),
}

## Injectable for tests; defaults to the real GMenagerie Autoload in normal use.
@export var menagerie: Menagerie

@onready var _input_mode_tracker: InputModeTracker = $InputModeTracker
@onready var _roster_panel: PanelContainer = $MainLayout/RosterPanel
@onready var _roster_list: GridContainer = $MainLayout/RosterPanel/RosterList

## 2026-10-10 UI pass: the roster was one thin text row per creature with a
## 32 px icon, leaving most of the room empty. It is now a 4-column grid of
## portrait cards (species art + name + state/happiness), padded with
## placeholders up to Menagerie.HABITAT_MAX_CAPACITY: "empty" for open
## habitat slots, "locked" past the player's current capacity -- a full 3x4
## grid that shows both free room and room still to unlock.
const CARD_MIN_SIZE: Vector2 = Vector2(0, 110)
## Columns of the roster card grid (matches RosterList in the scene). An empty
## roster drops to one column so its hint can use the whole panel. Three, not
## four: at 720p a four-wide card was ~77 px inside, so "Glimmer Hare" and the
## state line wrapped to six lines and the stars ran out of the card (live
## 2026-12-05).
const ROSTER_COLUMNS: int = 3
const CARD_FONT_SIZE: int = 14
@onready var _detail_species_label: Label = $MainLayout/DetailPanel/SpeciesLabel
@onready var _detail_state_label: Label = $MainLayout/DetailPanel/StateLabel
@onready var _detail_happiness_label: Label = $MainLayout/DetailPanel/HappinessLabel
@onready var _breed_select_button: Button = $MainLayout/DetailPanel/ActionRow/BreedSelectButton
@onready var _sacrifice_button: Button = $MainLayout/DetailPanel/ActionRow/SacrificeButton
@onready var _confirm_breeding_button: Button = $MainLayout/DetailPanel/BreedRow/ConfirmBreedingButton
@onready var _cancel_selection_button: Button = $MainLayout/DetailPanel/BreedRow/CancelSelectionButton
@onready var _sacrifice_confirm_dialog: ConfirmationDialog = $SacrificeConfirmDialog

var _roster_buttons: Dictionary[int, Button] = {}
var _roster_focus_rings: Dictionary[int, Panel] = {}
var _focused_creature_id: int = -1
## GDD UI Requirements: selection (queued for breeding) is visually and
## semantically distinct from mere focus/highlight.
var _breeding_selection: Array[int] = []
var _pending_sacrifice_id: int = -1
## Lure panel + roster empty state (2026-10-04 smoke check): the Lure action
## (menagerie.md Core Rule 2) had a tested backend but no UI caller anywhere,
## so a player could never acquire a creature. Built in code, not the .tscn.
var _lure_count_label: Label
var _lure_buttons: Dictionary[StringName, Button] = {}
## The lowest star grade to lure for: more stars cost more lures.
var _lure_stars: int = 1
var _lure_stars_label: Label
## Wide enough for four stars, so the buttons stay put.
const LURE_STARS_SIZE: Vector2 = Vector2(124, 0)
var _fewer_stars_button: Button
var _more_stars_button: Button
var _roster_empty_label: Label
## Menagerie Rehoming (design/quick-specs/menagerie-rehoming-2026-11-05.md):
## temperament line, Rehome button and its confirmation, built in code.
var _detail_temperament_label: Label
var _rehome_button: Button
var _rehome_confirm_dialog: ConfirmationDialog
var _pending_rehome_id: int = -1
## The focused creature's rigged 3D model on a slow turntable (ADR-0045
## creatures amendment), at the top of the detail panel. Hidden when nothing
## is focused or the species has no model.
const FIGURE_SIZE: Vector2 = Vector2(0, 162)
const FIGURE_SPIN_DEG: float = 25.0
## Room above the figure for its happy hops (CreatureMotions).
const FIGURE_MARGIN: float = 1.28
var _figure_holder: SubViewportContainer
var _figure_view: UnitViewport3D
var _figure_species: StringName = &""


func _ready() -> void:
	if menagerie == null:
		menagerie = GMenagerie

	_breed_select_button.pressed.connect(_on_breed_select_pressed)
	_sacrifice_button.pressed.connect(_on_sacrifice_pressed)
	_confirm_breeding_button.pressed.connect(_on_confirm_breeding_pressed)
	_cancel_selection_button.pressed.connect(_on_cancel_selection_pressed)
	_cancel_selection_button.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CANCEL)
	_sacrifice_confirm_dialog.confirmed.connect(_on_sacrifice_confirmed)
	_sacrifice_confirm_dialog.get_cancel_button().set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CANCEL)
	_sacrifice_confirm_dialog.get_ok_button().set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CONFIRM)
	_sacrifice_confirm_dialog.ok_button_text = tr("MENAGERIE_SACRIFICE")
	_input_mode_tracker.input_mode_changed.connect(_on_input_mode_changed)
	_detail_state_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_build_rehome_controls()
	_build_companion_controls()
	_build_figure_view()
	_build_care_controls()
	_apply_room_styles()

	GEventBus.creature_acquired.connect(_on_roster_changed)
	GEventBus.creature_happiness_changed.connect(_on_roster_changed)
	GEventBus.creature_bred.connect(_on_roster_changed)
	GEventBus.creature_sacrificed.connect(_on_roster_changed)
	GEventBus.creature_moved_to_breeding_pen.connect(_on_roster_changed)
	GEventBus.creature_returned_from_breeding_pen.connect(_on_roster_changed)
	GEventBus.creature_rehomed.connect(_on_creature_rehomed)
	GEventBus.creature_bond_rank_up.connect(_on_bond_rank_up)
	GEventBus.creature_companion_changed.connect(_on_roster_changed)
	GEventBus.sanctuary_gold_changed.connect(_on_roster_changed)

	_build_lure_panel()
	_rebuild_roster()
	_refresh_detail_panel()


func disconnect_own_subscriptions() -> void:
	GEventBus.creature_acquired.disconnect(_on_roster_changed)
	GEventBus.creature_happiness_changed.disconnect(_on_roster_changed)
	GEventBus.creature_bred.disconnect(_on_roster_changed)
	GEventBus.creature_sacrificed.disconnect(_on_roster_changed)
	GEventBus.creature_moved_to_breeding_pen.disconnect(_on_roster_changed)
	GEventBus.creature_returned_from_breeding_pen.disconnect(_on_roster_changed)
	GEventBus.creature_rehomed.disconnect(_on_creature_rehomed)
	GEventBus.creature_bond_rank_up.disconnect(_on_bond_rank_up)
	GEventBus.creature_companion_changed.disconnect(_on_roster_changed)
	GEventBus.sanctuary_gold_changed.disconnect(_on_roster_changed)


# ---------------------------------------------------------------------------
# Roster strip
# ---------------------------------------------------------------------------

## Rebuilds the whole roster strip from Menagerie's current live state.
## Simple full-rebuild rather than incremental diffing — the roster is small
## (HABITAT_MAX_CAPACITY=12 plus RESERVE/BREEDING_PEN/SACRIFICED history),
## matching this project's own precedent (structural_model rebuilds are cheap
## at this scale, and this only runs on real EventBus-driven state changes,
## never per-frame).
func _rebuild_roster() -> void:
	for child: Node in _roster_list.get_children():
		_roster_list.remove_child(child)
		child.queue_free()
	_roster_buttons.clear()
	_roster_focus_rings.clear()

	var creatures: Array[CreatureInstance] = menagerie.get_all_creatures()
	for creature: CreatureInstance in creatures:
		if creature.state == CreatureInstance.CreatureState.SACRIFICED:
			continue  # terminal state — no longer a roster entry to act on
		var button: Button = _create_roster_button(creature)
		_roster_list.add_child(button)
		_roster_buttons[creature.creature_id] = button

	if _focused_creature_id != -1 and not _roster_buttons.has(_focused_creature_id):
		_focused_creature_id = -1
	_breeding_selection = _breeding_selection.filter(
		func(id: int) -> bool: return _roster_buttons.has(id)
	)

	# Empty roster: say why and what to do instead of a silent blank panel.
	# The hint spans the whole panel, centred, rather than wrapping inside one
	# narrow grid cell in the top-left corner (found live 2026-12-05).
	if _roster_buttons.is_empty():
		_roster_list.columns = 1
		_roster_empty_label = Label.new()
		_roster_empty_label.name = "RosterEmptyLabel"
		_roster_empty_label.text = tr("MENAGERIE_ROSTER_EMPTY")
		_roster_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_roster_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_roster_empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_roster_empty_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_roster_empty_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_roster_empty_label.add_theme_color_override("font_color", Color(ShellChromeStyle.UI_PARCHMENT, 0.7))
		_roster_list.add_child(_roster_empty_label)
	else:
		_roster_list.columns = ROSTER_COLUMNS
		for i: int in range(_roster_buttons.size(), maxi(Menagerie.HABITAT_MAX_CAPACITY, _roster_buttons.size())):
			_roster_list.add_child(_create_empty_slot_card(i >= menagerie.get_habitat_capacity()))
	# Breeding needs a pair -- entering select mode with fewer than two
	# roster creatures could never be confirmed.
	_breed_select_button.disabled = _roster_buttons.size() < 2
	_refresh_lure_panel()


func _create_roster_button(creature: CreatureInstance) -> Button:
	var button := Button.new()
	button.name = "Creature%d" % creature.creature_id
	button.focus_mode = Control.FOCUS_ALL
	button.text = _roster_entry_text(creature)
	button.toggle_mode = false
	button.icon = _species_texture(creature.species)
	# Source art is native ChatGPT-generation resolution (~900-1200px) --
	# found live via Godot MCP that an unconstrained Button.icon balloons the
	# whole button to the icon's native size. expand_icon=true scales the
	# portrait into whatever the card leaves after its text (aspect kept).
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.custom_minimum_size = CARD_MIN_SIZE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", CARD_FONT_SIZE)
	var selected: bool = _breeding_selection.has(creature.creature_id)
	var card_box: StyleBoxFlat = ShellChromeStyle.chrome_button_stylebox(false)
	card_box.bg_color = ShellChromeStyle.UI_CHROME
	card_box.set_border_width_all(4 if selected else 1)
	card_box.border_color = ShellChromeStyle.UI_ACCENT if selected else Color(ShellChromeStyle.UI_PARCHMENT, 0.35)
	card_box.set_content_margin_all(8.0)
	button.add_theme_stylebox_override("normal", card_box)
	button.add_theme_stylebox_override("hover", card_box)
	button.add_theme_color_override("font_color", ShellChromeStyle.UI_PARCHMENT)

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
	_roster_focus_rings[creature.creature_id] = focus_ring

	var hearts := BondHearts.new()
	hearts.name = "BondHearts"
	hearts.custom_minimum_size = CARD_HEARTS_SIZE
	hearts.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 6)
	hearts.bond = creature.bond
	button.add_child(hearts)

	button.pressed.connect(_on_roster_entry_pressed.bind(creature.creature_id))
	button.focus_entered.connect(_on_roster_entry_focus_changed.bind(creature.creature_id, button, focus_ring))
	button.focus_exited.connect(_on_roster_entry_focus_changed.bind(creature.creature_id, button, focus_ring))

	return button


## GDD UI Requirements: species icon/name, happiness-state, tend-actionable
## indicator (filled-vs-outline convention, applied here via a bracketed
## "[ready]"/"[HABITAT]" text tag pending real iconography). Selection state
## (breeding queue) also surfaces here since this is the only visible surface
## a roster entry has today.
## Logs a warning and returns null (Button.icon accepts null -- no icon
## shown) for a species with no authored art yet, mirroring MonsterInstance's
## identical fallback.
func _species_texture(species_id: StringName) -> Texture2D:
	var texture: Texture2D = SPECIES_TEXTURES.get(species_id, null)
	if texture == null:
		push_warning("[MenagerieScreen] no art authored for species_id '%s'" % species_id)
	return texture


func _roster_entry_text(creature: CreatureInstance) -> String:
	var state_tag: String = String(CreatureInstance.CreatureState.keys()[creature.state]).capitalize()
	var selected_tag: String = " [selected]" if _breeding_selection.has(creature.creature_id) else ""
	if _is_companion(creature):
		state_tag = tr("MENAGERIE_COMPANION_TAG")
	return "%s\n%s  ·  H:%d%s\n%s" % [_species_display_name(creature.species), state_tag, int(creature.happiness), selected_tag,
			temperament_text(creature, true)]


## Dimmed outline placeholder for one unused habitat slot; `locked` marks a
## slot past the current capacity (needs a Habitat Expansion).
func _create_empty_slot_card(locked: bool) -> Control:
	var card := PanelContainer.new()
	card.name = "LockedSlot" if locked else "EmptySlot"
	card.custom_minimum_size = CARD_MIN_SIZE
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: StyleBoxFlat = ShellChromeStyle.chrome_panel_stylebox()
	box.bg_color = Color(ShellChromeStyle.UI_CHROME, 0.5)
	box.set_border_width_all(1)
	box.border_color = Color(ShellChromeStyle.UI_PARCHMENT, 0.15)
	card.add_theme_stylebox_override("panel", box)
	if locked:
		# 2026-10-25 AAA UI pass: a padlock instead of the same sentence repeated in
		# every locked cell (ten times over on a fresh save); the explanation moves
		# to the tooltip.
		card.mouse_filter = Control.MOUSE_FILTER_PASS
		card.tooltip_text = tr("MENAGERIE_LOCKED_SLOT")
		var lock := PixelLockGlyph.new()
		lock.custom_minimum_size = Vector2(30, 36)
		lock.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		lock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lock.color = Color(ShellChromeStyle.UI_PARCHMENT, 0.18)
		card.add_child(lock)
		return card
	var label := Label.new()
	label.text = tr("MENAGERIE_EMPTY_SLOT")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # keeps every grid column the same width
	label.custom_minimum_size = Vector2(40, 0)
	label.add_theme_color_override("font_color", Color(ShellChromeStyle.UI_PARCHMENT, 0.2 if locked else 0.35))
	card.add_child(label)
	return card


func _apply_room_styles() -> void:
	var box: StyleBoxFlat = ShellChromeStyle.chrome_panel_stylebox()
	box.bg_color = ShellChromeStyle.UI_CHROME.darkened(0.25)
	box.set_content_margin_all(16.0)
	_roster_panel.add_theme_stylebox_override("panel", box)
	for button: Button in [_breed_select_button, _sacrifice_button, _confirm_breeding_button, _cancel_selection_button]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0, 36)
		button.add_theme_stylebox_override("normal", ShellChromeStyle.skin_button_for(false))


## SpeciesResource carries no display name (menagerie.md Rule 1 names are
## placeholders), so derive one rather than showing the raw id.
static func _species_display_name(species_id: StringName) -> String:
	return String(species_id).capitalize()


# ---------------------------------------------------------------------------
# Lure panel -- menagerie.md Core Rule 2 / Formula 4
# ---------------------------------------------------------------------------

func _build_lure_panel() -> void:
	var detail_panel: VBoxContainer = $MainLayout/DetailPanel
	var header := Label.new()
	header.name = "LureHeader"
	header.text = tr("MENAGERIE_LURE_HEADER")
	header.add_theme_color_override("font_color", ShellChromeStyle.UI_PARCHMENT)
	var header_row := HBoxContainer.new()
	header_row.name = "LureHeaderRow"
	header_row.add_child(header)
	detail_panel.add_child(header_row)

	# On the header's own line: the panel has no height to spare at 720p.
	_fewer_stars_button = _make_stars_button(header_row, "FewerStarsButton", "−", -1)
	_lure_stars_label = Label.new()
	_lure_stars_label.name = "LureStarsLabel"
	_lure_stars_label.custom_minimum_size = LURE_STARS_SIZE
	_lure_stars_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lure_stars_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_lure_stars_label.tooltip_text = tr("MENAGERIE_LURE_STARS_HINT")
	header_row.add_child(_lure_stars_label)
	_more_stars_button = _make_stars_button(header_row, "MoreStarsButton", "+", 1)

	_lure_count_label = Label.new()
	_lure_count_label.name = "LureCountLabel"
	_lure_count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lure_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header_row.add_child(_lure_count_label)

	var registry_species: Dictionary[StringName, SpeciesResource] = GGameDataRegistry.get_all_species()
	var species_ids: Array[StringName] = registry_species.keys()
	# Cheapest first: tier, then id for a stable order within a tier.
	species_ids.sort_custom(func(a: StringName, b: StringName) -> bool:
		var ta: int = registry_species[a].species_tier
		var tb: int = registry_species[b].species_tier
		return ta < tb if ta != tb else String(a) < String(b))
	for species_id: StringName in species_ids:
		var button := Button.new()
		button.name = "Lure_%s" % species_id
		button.focus_mode = Control.FOCUS_ALL
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.icon = _species_texture(species_id)
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", ROSTER_ICON_MAX_WIDTH)
		button.pressed.connect(_on_lure_pressed.bind(species_id))
		detail_panel.add_child(button)
		_lure_buttons[species_id] = button
	_refresh_lure_panel()


func _make_stars_button(row: HBoxContainer, button_name: String, text: String, step: int) -> Button:
	var button := Button.new()
	button.name = button_name
	button.text = text
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size = Vector2(36, 0)
	button.tooltip_text = tr("MENAGERIE_LURE_STARS_HINT")
	button.pressed.connect(_on_lure_stars_pressed.bind(step))
	row.add_child(button)
	return button


func _on_lure_stars_pressed(step: int) -> void:
	_lure_stars = clampi(_lure_stars + step, 1, Menagerie.LURE_STAR_COST.size())
	_refresh_lure_panel()


func _refresh_lure_panel() -> void:
	if _lure_count_label == null:
		return  # _rebuild_roster() runs once before the panel exists
	var owned: int = _owned_lure_count()
	_lure_count_label.text = tr("MENAGERIE_LURE_OWNED") % owned
	_lure_stars_label.text = tr("MENAGERIE_LURE_STARS_ANY") if _lure_stars == 1 \
		else tr("MENAGERIE_LURE_STARS_MIN") % "★".repeat(_lure_stars)
	_fewer_stars_button.disabled = _lure_stars == 1
	_more_stars_button.disabled = _lure_stars == Menagerie.LURE_STAR_COST.size()
	for species_id: StringName in _lure_buttons.keys():
		var cost: int = Menagerie.lure_cost(GGameDataRegistry.get_species(species_id).species_tier, _lure_stars)
		_lure_buttons[species_id].text = tr("MENAGERIE_LURE_BUTTON") % [_species_display_name(species_id), cost]
		_lure_buttons[species_id].disabled = owned < cost


func _owned_lure_count() -> int:
	var total: int = 0
	for i: int in range(GInventory.get_slot_count()):
		var contents: Dictionary = GInventory.get_slot_contents(i)
		if contents.get("item_id", &"") == &"menagerie_lure":
			total += int(contents.get("quantity", 0))
	return total


func _on_lure_pressed(species_id: StringName) -> void:
	var creature_id: int = menagerie.lure_creature(species_id, _lure_stars)
	if creature_id != -1:
		_focused_creature_id = creature_id
	# creature_acquired already rebuilt the roster; the lure count changed
	# even if the press was rejected, so refresh explicitly either way.
	_refresh_lure_panel()
	_refresh_detail_panel()


func _on_roster_changed(_a: Variant = null, _b: Variant = null, _c: Variant = null) -> void:
	_rebuild_roster()
	_refresh_detail_panel()


# ---------------------------------------------------------------------------
# Selection / focus
# ---------------------------------------------------------------------------

## GDD UI Requirements: a roster entry press is context-dependent — while a
## breeding selection is in progress (_breed_select_button was pressed and at
## least a mode is active), pressing toggles that creature's queued-for-
## breeding membership; otherwise it sets the single detail-panel focus.
func _on_roster_entry_pressed(creature_id: int) -> void:
	if _breeding_select_mode_active():
		_toggle_breeding_selection(creature_id)
	else:
		_focused_creature_id = creature_id
		_refresh_detail_panel()


func _breeding_select_mode_active() -> bool:
	return _confirm_breeding_button.visible


func _toggle_breeding_selection(creature_id: int) -> void:
	if _breeding_selection.has(creature_id):
		_breeding_selection.erase(creature_id)
	else:
		_breeding_selection.append(creature_id)
	_rebuild_roster()
	_refresh_detail_panel()


func _on_roster_entry_focus_changed(creature_id: int, button: Button, ring: Panel) -> void:
	ring.visible = button.has_focus() and _input_mode_tracker.is_focus_ring_visible()
	if button.has_focus() and not _breeding_select_mode_active():
		_focused_creature_id = creature_id
		_refresh_detail_panel()


func _on_input_mode_changed(_mode: InputModeTracker.InputMode) -> void:
	for creature_id: int in _roster_buttons.keys():
		var button: Button = _roster_buttons[creature_id]
		var ring: Panel = _roster_focus_rings[creature_id]
		ring.visible = button.has_focus() and _input_mode_tracker.is_focus_ring_visible()


# ---------------------------------------------------------------------------
# Detail panel — tend / breed-select / sacrifice
# ---------------------------------------------------------------------------

func _refresh_detail_panel() -> void:
	var creature: CreatureInstance = menagerie.get_creature(_focused_creature_id) if _focused_creature_id != -1 else null

	if creature == null:
		_detail_species_label.text = tr("MENAGERIE_NO_SELECTION")
		_detail_state_label.text = ""
		_detail_happiness_label.text = ""
		_care_row.visible = false
		_bond_row.visible = false
		_sacrifice_button.disabled = true
		_sacrifice_button.tooltip_text = ""
		_detail_temperament_label.text = ""
		_rehome_button.visible = false
		_companion_label.visible = false
		_companion_button.visible = false
		_show_figure(&"")
		return

	_detail_species_label.text = _species_display_name(creature.species)
	_detail_state_label.text = state_text(creature.state)
	_detail_happiness_label.text = tr("MENAGERIE_HAPPINESS_SHORT") % int(creature.happiness)
	_refresh_care_controls(creature)
	_sacrifice_button.tooltip_text = _sacrifice_blocker(creature)
	_sacrifice_button.disabled = not _sacrifice_button.tooltip_text.is_empty()
	_detail_temperament_label.text = temperament_text(creature)
	_refresh_rehome_button(creature)
	_refresh_companion_controls(creature)
	_show_figure(creature.species)


## Player-facing name of a creature state ("In Habitat"), not the enum key
## ("HABITAT") the detail panel used to print.
static func state_text(state: CreatureInstance.CreatureState) -> String:
	var key: String = String(CreatureInstance.CreatureState.keys()[state])
	return TranslationServer.translate("MENAGERIE_STATE_" + key)


# ---------------------------------------------------------------------------
# Feeding and petting (design/quick-specs/creature-care-2026-12-28.md)
# ---------------------------------------------------------------------------

const CARE_BUTTON_SIZE: Vector2 = Vector2(48, 42)
const BOND_HEARTS_SIZE: Vector2 = Vector2(70, 20)
const CARD_HEARTS_SIZE: Vector2 = Vector2(48, 14)
var _care_row: HBoxContainer
var _treat_buttons: Dictionary[StringName, Button] = {}
var _treat_icons: Dictionary[StringName, TreatIcon] = {}
var _pet_button: Button
var _care_view: CreatureCareView
var _bond_row: HBoxContainer
var _bond_hearts: BondHearts
var _bond_label: Label


## The treats and the Pet button under the figure, the bond line under the
## happiness line, and the effects on top of the figure.
func _build_care_controls() -> void:
	_care_view = CreatureCareView.new()
	_care_view.view = _figure_view
	_care_view.tooltip_text = tr("MENAGERIE_STROKE_HINT")
	_care_view.stroked.connect(_on_stroked)
	_figure_holder.add_child(_care_view)
	var column: Node = _figure_holder.get_parent()
	_care_row = HBoxContainer.new()
	_care_row.name = &"CareRow"
	_care_row.add_theme_constant_override("separation", 8)
	column.add_child(_care_row)
	column.move_child(_care_row, _figure_holder.get_index() + 1)
	for treat: StringName in Menagerie.CARE.treats:
		var button: Button = _make_care_button("Feed_%s" % treat)
		button.pressed.connect(_on_feed_pressed.bind(treat))
		var icon := TreatIcon.new()
		icon.treat = treat
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 3)
		button.add_child(icon)
		_treat_buttons[treat] = button
		_treat_icons[treat] = icon
	_pet_button = _make_care_button("PetButton")
	_pet_button.text = tr("MENAGERIE_PET")
	_pet_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pet_button.pressed.connect(_on_pet_pressed)
	_bond_row = HBoxContainer.new()
	_bond_row.name = &"BondRow"
	_bond_hearts = BondHearts.new()
	_bond_hearts.custom_minimum_size = BOND_HEARTS_SIZE
	_bond_hearts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bond_row.add_child(_bond_hearts)
	_bond_label = Label.new()
	_bond_label.name = &"BondLabel"
	_bond_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bond_label.clip_text = true
	_bond_row.mouse_filter = Control.MOUSE_FILTER_PASS
	_bond_row.add_child(_bond_label)
	column.add_child(_bond_row)
	column.move_child(_bond_row, _detail_happiness_label.get_index() + 1)


func _make_care_button(button_name: String) -> Button:
	var button := Button.new()
	button.name = button_name
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size = CARE_BUTTON_SIZE
	button.add_theme_stylebox_override("normal", ShellChromeStyle.skin_button_for(false))
	_care_row.add_child(button)
	return button


## Only creatures in the HABITAT can be cared for; the bond shows for all.
func _refresh_care_controls(creature: CreatureInstance) -> void:
	_care_row.visible = creature.state == CreatureInstance.CreatureState.HABITAT
	_care_view.mouse_filter = Control.MOUSE_FILTER_STOP if _care_row.visible else Control.MOUSE_FILTER_IGNORE
	for treat: StringName in _treat_buttons:
		var loved: bool = creature.favourite_known and Menagerie.favourite_treat(creature) == treat
		_treat_icons[treat].loved = loved
		_treat_buttons[treat].tooltip_text = tr("MENAGERIE_FEED_LOVED" if loved else "MENAGERIE_FEED") \
				% tr("TREAT_" + String(treat).to_upper())
	_bond_row.visible = true
	_bond_hearts.bond = creature.bond
	_bond_label.text = bond_text(creature)
	_bond_row.tooltip_text = tr("MENAGERIE_BOND_HINT") % roundi(Menagerie.CARE.recharge_cut_per_rank * 100.0)


## "Friendly 8/18", without the count at the last rank; "Content" is added once
## nothing more can be earned before the next mission.
static func bond_text(creature: CreatureInstance) -> String:
	var rank: int = Menagerie.bond_rank(creature)
	var marks: PackedInt32Array = Menagerie.CARE.rank_marks
	var text: String = TranslationServer.translate("MENAGERIE_BOND_%d" % rank)
	if rank < marks.size():
		text += "  %d/%d" % [creature.bond, marks[rank]]
		if Menagerie.is_content(creature):
			text += "  ·  " + TranslationServer.translate("MENAGERIE_BOND_CONTENT")
	return text


func _on_feed_pressed(treat: StringName) -> void:
	var creature: CreatureInstance = menagerie.get_creature(_focused_creature_id)
	if creature != null and menagerie.feed_creature(_focused_creature_id, treat):
		_care_view.play_feed(creature.species, treat, Menagerie.favourite_treat(creature) == treat)
		_after_care(creature)


func _on_pet_pressed() -> void:
	var creature: CreatureInstance = menagerie.get_creature(_focused_creature_id)
	if creature != null and menagerie.pet_creature(_focused_creature_id):
		_care_view.play_pet(creature.species)
		_after_care(creature)


## Stroked with the mouse: the pointer is the hand, so no glove.
func _on_stroked() -> void:
	var creature: CreatureInstance = menagerie.get_creature(_focused_creature_id)
	if creature != null and menagerie.pet_creature(_focused_creature_id):
		_care_view.play_stroke_thanks(creature.species)
		_after_care(creature)


## Updates the panel and this one card in place: a full rebuild would drop the
## keyboard focus from the button just pressed.
func _after_care(creature: CreatureInstance) -> void:
	_refresh_detail_panel()
	var card: Button = _roster_buttons.get(creature.creature_id)
	if card != null:
		card.text = _roster_entry_text(creature)
		(card.get_node("BondHearts") as BondHearts).bond = creature.bond


func _on_bond_rank_up(creature_id: int, rank: int) -> void:
	var creature: CreatureInstance = menagerie.get_creature(creature_id)
	if creature != null and creature_id == _focused_creature_id:
		_care_view.play_rank_up(creature.species, tr("MENAGERIE_BOND_%d" % rank))


## The effects over the figure, for tests.
func get_care_view() -> CreatureCareView:
	return _care_view


func get_treat_button(treat: StringName) -> Button:
	return _treat_buttons.get(treat)


func get_pet_button() -> Button:
	return _pet_button


## Enters breeding-selection mode: the confirm/cancel row becomes visible,
## and subsequent roster presses toggle membership instead of changing focus
## (see _on_roster_entry_pressed()).
func _on_breed_select_pressed() -> void:
	_breeding_selection.clear()
	if _focused_creature_id != -1:
		_breeding_selection.append(_focused_creature_id)
	_confirm_breeding_button.visible = true
	_cancel_selection_button.visible = true
	_confirm_breeding_button.disabled = _breeding_selection.size() != 2
	_rebuild_roster()


func _on_confirm_breeding_pressed() -> void:
	if _breeding_selection.size() == 2:
		menagerie.pair_for_breeding(_breeding_selection[0], _breeding_selection[1])
	_exit_breeding_select_mode()


func _on_cancel_selection_pressed() -> void:
	_exit_breeding_select_mode()


func _exit_breeding_select_mode() -> void:
	_breeding_selection.clear()
	_confirm_breeding_button.visible = false
	_cancel_selection_button.visible = false
	_rebuild_roster()
	_refresh_detail_panel()


## Why `creature` cannot be sacrificed right now, or "" when it can.
func _sacrifice_blocker(creature: CreatureInstance) -> String:
	if creature.state == CreatureInstance.CreatureState.BREEDING_PEN:
		return tr("MENAGERIE_SACRIFICE_IN_PEN")
	var recipe: SacrificeRecipeResource = EquipmentForge.sacrifice_recipe_for(creature.species)
	if recipe == null or _equipment_forge() == null:
		return tr("MENAGERIE_SACRIFICE_NOTHING")
	if not GInventory.has_room_for(recipe.output_slot, 1):
		return tr("MENAGERIE_SACRIFICE_BAG_FULL")
	return ""


func _equipment_forge() -> EquipmentForge:
	return get_tree().get_first_node_in_group(EquipmentForge.GROUP_NAME) as EquipmentForge


## GDD Sacrifice interaction: two-step confirmation, never single-confirm.
## The dialog names the gear and the rune the creature turns into.
func _on_sacrifice_pressed() -> void:
	var creature: CreatureInstance = menagerie.get_creature(_focused_creature_id)
	if creature == null or not _sacrifice_blocker(creature).is_empty():
		return
	var recipe: SacrificeRecipeResource = EquipmentForge.sacrifice_recipe_for(creature.species)
	var item: ItemDefinitionResource = GGameDataRegistry.get_item_definition(recipe.output_base_item_id)
	_pending_sacrifice_id = _focused_creature_id
	_sacrifice_confirm_dialog.dialog_text = tr("MENAGERIE_SACRIFICE_CONFIRM_TEXT") % [
		_species_display_name(creature.species), temperament_text(creature), item.display_name,
		EquipmentInfoPanel.delta_text(item.base_stats),
		EquipmentInfoPanel.delta_text(EquipmentForge.resolve_rune_stat_delta(recipe.rune_id))]
	_sacrifice_confirm_dialog.reset_size()
	_sacrifice_confirm_dialog.popup_centered()


## The Equipment Forge owns the exchange: it takes the creature and adds the
## gear in one step, or does neither.
func _on_sacrifice_confirmed() -> void:
	var creature: CreatureInstance = menagerie.get_creature(_pending_sacrifice_id)
	_pending_sacrifice_id = -1
	if creature == null or not _sacrifice_blocker(creature).is_empty():
		_refresh_detail_panel()
		return
	var recipe: SacrificeRecipeResource = EquipmentForge.sacrifice_recipe_for(creature.species)
	if not _equipment_forge().resolve_sacrifice(recipe.sacrifice_recipe_id, creature.creature_id):
		_refresh_detail_panel()
		return
	_focused_creature_id = -1
	_refresh_detail_panel()
	_detail_state_label.text = tr("MENAGERIE_SACRIFICE_DONE") % GGameDataRegistry.get_item_definition(recipe.output_base_item_id).display_name


# ---------------------------------------------------------------------------
# Temperament and Rehoming
# ---------------------------------------------------------------------------

## "Scholar ★★★☆☆" (empty for a creature without a temperament). `short` (roster
## cards) drops the Forager rarity, which the species tier already implies.
static func temperament_text(creature: CreatureInstance, short: bool = false) -> String:
	if creature.trait_id == &"":
		return ""
	var stars: String = "★".repeat(creature.grade) + "☆".repeat(5 - creature.grade)
	var key: String = "TEMPERAMENT_" + String(creature.trait_id).to_upper()
	if short and String(creature.trait_id).begins_with("forager"):
		key = "TEMPERAMENT_FORAGER"
	return "%s %s" % [TranslationServer.translate(key), stars]


func _build_rehome_controls() -> void:
	_detail_temperament_label = Label.new()
	_detail_temperament_label.name = &"TemperamentLabel"
	_detail_happiness_label.get_parent().add_child(_detail_temperament_label)
	_detail_happiness_label.get_parent().move_child(_detail_temperament_label, _detail_happiness_label.get_index() + 1)
	_rehome_button = Button.new()
	_rehome_button.name = &"RehomeButton"
	_rehome_button.focus_mode = Control.FOCUS_ALL
	_rehome_button.visible = false
	_rehome_button.pressed.connect(_on_rehome_pressed)
	_sacrifice_button.get_parent().add_child(_rehome_button)
	_rehome_confirm_dialog = ConfirmationDialog.new()
	_rehome_confirm_dialog.name = &"RehomeConfirmDialog"
	_rehome_confirm_dialog.confirmed.connect(_on_rehome_confirmed)
	_rehome_confirm_dialog.get_cancel_button().set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CANCEL)
	_rehome_confirm_dialog.get_ok_button().set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CONFIRM)
	add_child(_rehome_confirm_dialog)


## Mission companion (GDD menagerie.md Rule 15): what the creature does in a
## mission, and a button that takes it along or leaves it at home.
var _companion_label: Label
var _companion_button: Button


func _build_companion_controls() -> void:
	_companion_label = Label.new()
	_companion_label.name = &"CompanionLabel"
	_companion_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_companion_label.visible = false
	_companion_button = Button.new()
	_companion_button.name = &"CompanionButton"
	_companion_button.focus_mode = Control.FOCUS_ALL
	_companion_button.visible = false
	_companion_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_companion_button.pressed.connect(_on_companion_pressed)
	var column: Node = _detail_temperament_label.get_parent()
	column.add_child(_companion_label)
	column.move_child(_companion_label, _detail_temperament_label.get_index() + 1)
	column.add_child(_companion_button)
	column.move_child(_companion_button, _companion_label.get_index() + 1)


func _refresh_companion_controls(creature: CreatureInstance) -> void:
	var known: bool = CompanionAbilityResource.for_species(creature.species) != null
	_companion_label.visible = known
	_companion_button.visible = known and creature.state == CreatureInstance.CreatureState.HABITAT
	_companion_label.text = tr("COMPANION_DESC_" + String(creature.species).to_upper())
	_companion_button.text = tr("MENAGERIE_COMPANION_STAY" if _is_companion(creature) else "MENAGERIE_COMPANION_TAKE")


func _is_companion(creature: CreatureInstance) -> bool:
	var companion: CreatureInstance = menagerie.get_companion()
	return companion != null and companion.creature_id == creature.creature_id


func _on_companion_pressed() -> void:
	var creature: CreatureInstance = menagerie.get_creature(_focused_creature_id)
	if creature != null:
		menagerie.set_companion(Menagerie.COMPANION_NONE if _is_companion(creature) else creature.creature_id)


func get_companion_button() -> Button:
	return _companion_button


func _build_figure_view() -> void:
	_figure_holder = SubViewportContainer.new()
	_figure_holder.name = &"Figure3D"
	_figure_holder.stretch = true
	_figure_holder.custom_minimum_size = FIGURE_SIZE
	_figure_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_figure_holder.visible = false
	_figure_view = UnitViewport3D.new()
	_figure_view.name = &"UnitViewport3D"
	_figure_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_figure_view.spin_speed_deg = FIGURE_SPIN_DEG
	_figure_view.fit_turn_width = true
	_figure_view.lively = true
	_figure_view.frame_margin = FIGURE_MARGIN
	_figure_holder.add_child(_figure_view)
	_detail_species_label.get_parent().add_child(_figure_holder)
	_detail_species_label.get_parent().move_child(_figure_holder, 0)


## Shows `species_id`'s 3D model, or hides the figure for an empty id or a
## species without a model. Keeps the turntable going if it is unchanged.
func _show_figure(species_id: StringName) -> void:
	if species_id == _figure_species:
		return
	_figure_species = species_id
	_care_view.clear()
	if species_id == &"" or _figure_view.show_model(species_id) == null:
		_figure_view.clear()
		_figure_holder.visible = false
		return
	var ability: CompanionAbilityResource = CompanionAbilityResource.for_species(species_id)
	_figure_view.model.set_flying(ability != null and ability.flies)
	_figure_holder.visible = true


## The 3D figure's viewport, for tests.
func get_figure_view() -> UnitViewport3D:
	return _figure_view


## Hidden for creatures that can never be rehomed (breeding pen, sacrificed);
## "unlocks at Ascension 1" before the unlock; otherwise the gold price,
## disabled while the player is short.
func _refresh_rehome_button(creature: CreatureInstance) -> void:
	var cost: int = menagerie.rehome_cost_for(creature.creature_id)
	_rehome_button.visible = cost >= 0
	if cost < 0:
		return
	if not menagerie.is_rehome_unlocked():
		_rehome_button.text = tr("MENAGERIE_REHOME_LOCKED") % Menagerie.REHOME_UNLOCK_RANK
		_rehome_button.disabled = true
		return
	_rehome_button.text = tr("MENAGERIE_REHOME") % cost
	_rehome_button.disabled = not menagerie.can_rehome(creature.creature_id)


func _on_rehome_pressed() -> void:
	var creature: CreatureInstance = menagerie.get_creature(_focused_creature_id) if _focused_creature_id != -1 else null
	if creature == null:
		return
	_pending_rehome_id = creature.creature_id
	_rehome_confirm_dialog.dialog_text = tr("MENAGERIE_REHOME_CONFIRM") % [
		_species_display_name(creature.species), temperament_text(creature), menagerie.rehome_cost_for(creature.creature_id)]
	_rehome_confirm_dialog.popup_centered()


func _on_rehome_confirmed() -> void:
	if _pending_rehome_id == -1:
		return
	var new_id: int = menagerie.rehome_creature(_pending_rehome_id)
	_pending_rehome_id = -1
	if new_id != -1:
		_focused_creature_id = new_id
	_rebuild_roster()
	_refresh_detail_panel()


func _on_creature_rehomed(_old_id: int, _new_id: int, _species: String, _trait: String, _grade: int) -> void:
	_on_roster_changed()


func get_rehome_button() -> Button:
	return _rehome_button


# ---------------------------------------------------------------------------
# Test/inspection accessors
# ---------------------------------------------------------------------------

func get_focused_creature_id() -> int:
	return _focused_creature_id


func get_breeding_selection() -> Array[int]:
	return _breeding_selection.duplicate()


func is_breed_select_mode_active() -> bool:
	return _breeding_select_mode_active()
