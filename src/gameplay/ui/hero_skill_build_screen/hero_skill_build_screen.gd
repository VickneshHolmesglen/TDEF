extends Control

## Hero Skill Build Loadout Screen (Tarot Deck UI Story 001's Room Hosting
## scope, epic-11).
##
## GDD source: design/gdd/hero-skill-build.md — UI Requirements section (one
## continuous screen: library + 4 active slots + nested passive sub-slots +
## Ultimate readout, single-confirm no-commit-step convention).
## ADR: no dedicated ADR yet (see hero-skill-build.md's own Dependencies) —
## data side is `src/core/hero_skill_build/hero_skill_build.gd`, a real
## Autoload (GHeroSkillBuild), unlike Tarot/EquipmentForge.
##
## Scope, honestly bounded:
## - The GDD's pick-up-then-place gamepad model (select a library skill ->
##   "picked up" -> select an active slot target -> placed, swapping any
##   occupant back to the library) is implemented as a direct single-action
##   model instead, mirroring tarot_screen.gd's own identical simplification
##   and for the identical reason: `set_active_slot(index, skill_id)` has no
##   pick-up/place primitive to bind a 2-step flow to. Pressing a library
##   skill assigns it to the first empty active slot; pressing an occupied
##   active slot clears it.
## - Skill modifiers (2026-12-29): the button beside an active slot shows its
##   sockets and lists the player's modifiers in the library's place. Pressing one
##   fits it to the next free socket (or in place of the last when all are taken),
##   pressing it again takes it out.
## - Skill icon rendering closed 2026-09-01 (Claude Code): all 32 catalogued
##   skills now have real, processed icon art (SkillDefinitionResource.icon —
##   see that session's art-processing/content-authoring commits). Active-
##   slot and library buttons show that icon plus each skill's
##   `display_name` instead of the raw `skill_id`. **Revised same day, live
##   Godot MCP verification**: initially used Godot's native `Button.icon`
##   (theme constant `icon_max_width`), but that only caps rendered WIDTH,
##   scaling height proportionally uncapped — confirmed via
##   get_ui_elements() that library row heights varied 31px-97px across the
##   32 skills' differing icon aspect ratios. Switched to
##   _build_button_content()'s manually-composed fixed-size TextureRect +
##   Label, matching inventory_screen.gd's own established icon-sizing
##   convention — every row is now a consistent height regardless of
##   source art.
## - Archetype color/glyph treatment closed 2026-09-01 (Claude Code), per
##   hero-skill-build.md UI Requirements' "Archetype identity per slot" and
##   "shape/glyph is the primary identifier, color is confirmatory only"
##   colorblind-safety rule. **Real gap found while implementing this**: that
##   GDD text claims this screen is "the fourth consumer... of the same
##   [glyph] visual vocabulary" established by Tower Info Panel/tower
##   base/projectile trails — false on inspection. Only a COLOR table exists
##   in code (`ProjectileVisual.ARCHETYPE_COLORS`, extended here with a new
##   "support" entry the GDD's own "Support warm gold" language calls for
##   but the table never had, since Support towers never fire a projectile);
##   no actual glyph/shape asset or convention exists anywhere in this
##   project for any of the 4 archetypes. Rather than block on that or
##   silently invent full bespoke iconography (against this project's own
##   discipline), the "shape" identifier here is a plain bold letter badge
##   (P/R/E/S) — colorblind-safe by construction (distinct letterforms, not
##   just distinct hues of the same shape) and consistent with this same
##   GDD's own "NEW-skill badge... text/glyph in addition to color" fallback
##   pattern elsewhere. A real illustrated glyph set remains open,
##   unscoped art-direction work if/when this project wants one.
## - Category-count pip tally (UI Requirements: "a deliberate pedagogical
##   surface... learn to read '3 Elemental + 1 Support -> Ultimate X' as a
##   pattern") added beneath the Ultimate readout, built from
##   HeroSkillBuild.get_category_count() (already existed, unused by any UI
##   until now) using the same letter-badge glyphs, one per occupied slot.
## - Not-yet-learned skills roadmap closed 2026-09-01 (Claude Code, player
##   decision via AskUserQuestion — see _rebuild_library()'s own doc
##   comment): the library now always lists the full 32-skill catalogue,
##   not just unlocked skills. A locked entry is disabled, dimmed, and
##   tagged "[LOCKED]" — matching tarot_screen.gd's REAL established
##   plain-text-tag convention, correcting the GDD's own inaccurate
##   "lock icon" description of it.
## - Connector-line visual closed 2026-09-01 (Claude Code, player-requested
##   after the earlier "genuinely unscoped art-direction work" assessment).
##   Implemented as plain geometric lines (Control.draw_line(), via the
##   `draw` signal on a dedicated ConnectorLines overlay Control — see that
##   node's own onready doc comment), not illustrated art: one line per
##   occupied active slot, from that slot's center to the Ultimate label's
##   center, tinted with the slot's own archetype accent. This is the "no
##   bespoke art invented" treatment, same discipline as the letter-badge
##   glyphs above — a real connector-art pass remains open, separate,
##   unscoped work if this project ever wants one.
##
## Root is a plain Control. No class_name — matches the other room/screen
## scripts' TD-workflow-001 precedent.

const FOCUS_RING_COLOR: Color = FocusRingFactory.FOCUS_RING_COLOR  ## HD-2D skin gold
const ACTIVE_SLOT_LABELS: Array[String] = ["A", "B", "C", "D"]
## Caps a skill icon's rendered box (both dimensions — see
## _build_button_content()'s own doc comment for why a fixed box, not
## Button's native icon_max_width, is required here) regardless of source
## resolution (the processed art in assets/art/items/ is a tight content
## crop, not a pre-sized icon sheet — sizes and aspect ratios vary widely
## across the 32 skills). Matches the project's existing "always verify/cap
## scale explicitly, never trust default sizing" lesson
## (design/art/codex-art-overhaul.md §5.5).
const ICON_MAX_WIDTH: int = 32

## Single-letter "shape" glyph per archetype — see class doc comment for why
## this is a plain letter badge rather than illustrated iconography. Keys
## match HeroSkillBuild.CATEGORIES exactly (reused directly for iteration
## order below, not re-declared here).
const ARCHETYPE_GLYPHS: Dictionary[String, String] = {
	"physical": "P", "ranged": "R", "elemental": "E", "support": "S",
}

## Injectable for tests; defaults to the real GHeroSkillBuild Autoload.
@export var hero_skill_build: HeroSkillBuild
## Injectable for tests; defaults to the real GHeroSkillTree Autoload. Read
## only for a locked skill's unlock conditions in the detail panel.
@export var hero_skill_tree: HeroSkillTree

@onready var _input_mode_tracker: InputModeTracker = $InputModeTracker
@onready var _ultimate_label: Label = $MainLayout/UltimateLabel
@onready var _pip_tally_row: HBoxContainer = $MainLayout/PipTallyRow
@onready var _active_slot_list: VBoxContainer = $MainLayout/AssemblyArea/ActiveSlotList
## Real gap found via live Godot MCP verification (2026-09-01): this list
## had no ScrollContainer, fine when only a handful of skills existed but
## broken once the not-yet-learned-skills roadmap (same-day change) made it
## always list all 32 -- content height (~1300px+) exceeded the window,
## and MainLayout's own grow_vertical=2 shifted the ENTIRE screen (Ultimate
## label, pip tally, active slots, connector lines, everything) symmetrically
## off-screen to accommodate it (confirmed via get_ui_elements: UltimateLabel
## at y=-535 instead of y=0). Fixed by wrapping this list in a
## LibraryScroll ScrollContainer, matching inventory_screen.gd's own
## RecipeScroll precedent -- Library's PanelContainer now scrolls its own
## overflow instead of pushing MainLayout's total height past the viewport.
@onready var _library_list: VBoxContainer = $MainLayout/LibraryRow/Library/LibraryScroll/LibraryList
## Connector-line visual (new 2026-09-01, player-requested — see this class's
## own doc comment for the earlier "genuinely unscoped art-direction work"
## assessment this supersedes). A plain Control drawn on via its own `draw`
## signal (Godot 4 — no dedicated subclass/script needed for a single
## _draw()-shaped need), full-rect over the whole screen, last sibling under
## root so lines render on top of the buttons/labels they connect —
## mirrors a tech-tree-style connector overlay, appropriate given this
## project's own "Path of Exile in complexity" framing for this system.
@onready var _connector_lines: Control = $ConnectorLines

## Skill detail panel (skill effect UI, 2026-10-07): shows the focused or
## hovered skill's type, cooldown, power and secondary effect. Built in code
## beside the library, in LibraryRow (2026-12-05: it used to sit between the
## active slots and the library, at a fixed 160 px, which left the library
## room for only two rows at 720p). Focus as well as hover, so gamepad players see it
## too (no hover-only information, per technical-preferences.md).
var _skill_detail_label: Label = null

## Empty assembly slots render dimmed (see _rebuild_active_slots()).
const EMPTY_SLOT_ALPHA: float = 0.7
const SOCKET_PX: float = 30.0
## Inner left/right padding of composed button content (_build_button_content()).
const CONTENT_PADDING: float = 10.0
var _active_slot_buttons: Dictionary[int, Button] = {}
var _modifier_buttons: Dictionary[int, Button] = {}
## The active slot whose modifiers are listed in the library's place; -1 = the library.
var _modifier_slot: int = -1
var _modifier_rows: Dictionary[String, Button] = {}
var _library_buttons: Dictionary[String, Button] = {}


func _ready() -> void:
	if hero_skill_build == null:
		hero_skill_build = GHeroSkillBuild
	if hero_skill_tree == null:
		hero_skill_tree = GHeroSkillTree

	_input_mode_tracker.input_mode_changed.connect(_on_input_mode_changed)
	GEventBus.active_skill_equipped.connect(_on_build_changed)
	GEventBus.ultimate_skill_changed.connect(_on_build_changed)
	_connector_lines.draw.connect(_on_connector_lines_draw)
	resized.connect(_queue_connector_redraw)
	_build_skill_detail_panel()

	_rebuild_everything()


func disconnect_own_subscriptions() -> void:
	GEventBus.active_skill_equipped.disconnect(_on_build_changed)
	GEventBus.ultimate_skill_changed.disconnect(_on_build_changed)


func _on_build_changed(_a: Variant = null, _b: Variant = null) -> void:
	_rebuild_everything()


func _rebuild_everything() -> void:
	_rebuild_ultimate_label()
	_rebuild_pip_tally()
	_rebuild_active_slots()
	_rebuild_library()
	_queue_connector_redraw()


## Deferred, not immediate: connector positions depend on the just-rebuilt
## buttons' final laid-out rects, which Godot's Container sort pass computes
## during this same frame's idle processing — calling queue_redraw()
## synchronously here would read stale (pre-layout) positions on the very
## first rebuild. The next frame starts after that sort pass; call_deferred()
## did not always (2026-12-29: lines hung in the air after a rebuild).
func _queue_connector_redraw() -> void:
	if not get_tree().process_frame.is_connected(_connector_lines.queue_redraw):
		get_tree().process_frame.connect(_connector_lines.queue_redraw, CONNECT_ONE_SHOT)


func _rebuild_ultimate_label() -> void:
	if hero_skill_build == null:
		_ultimate_label.text = tr("SKILL_BUILD_ULTIMATE_NONE")
		return
	# "EMPTY" is the data-layer sentinel, never player text (2026-10-04 smoke
	# check showed the raw sentinel on screen); a real id gets its display label.
	var ultimate_id: String = hero_skill_build.get_all_slot_bindings()["U"]
	_ultimate_label.text = tr("SKILL_BUILD_ULTIMATE_NONE") if ultimate_id == "EMPTY" or ultimate_id.is_empty() else tr("SKILL_BUILD_ULTIMATE") % _ultimate_display_name(ultimate_id)
	var does: String = GGameDataRegistry.get_ultimate_combo_table().describe(StringName(ultimate_id))
	_ultimate_label.tooltip_text = does
	_ultimate_label.mouse_filter = Control.MOUSE_FILTER_PASS
	if does != "":
		_ultimate_label.text += "\n" + does


## UI Requirements' "deliberate pedagogical surface": one letter-glyph badge
## per occupied active slot, grouped by category and repeated per occupant
## (e.g. 3 Elemental + 1 Support glyphs) — never colored dots alone, per the
## GDD's own colorblind-safety line. Built from get_category_count()
## (Story-001-scoped occupied-slot tally — deliberately the same looser tally
## the GDD's own pip-tally description uses, not Formula 1's stricter
## all-4-filled Ultimate-derivation precondition; a 2-of-4-filled build still
## gets a legible partial tally here).
func _rebuild_pip_tally() -> void:
	for child: Node in _pip_tally_row.get_children():
		child.queue_free()
	if hero_skill_build == null:
		return
	var counts: Dictionary[String, int] = hero_skill_build.get_category_count()
	for category: String in HeroSkillBuild.CATEGORIES:
		var count: int = counts.get(category, 0)
		for _i: int in count:
			_pip_tally_row.add_child(_make_glyph_badge(category, 18))


# ---------------------------------------------------------------------------
# Assembly area — 4 active slots, each with its modifier sockets
# ---------------------------------------------------------------------------

func _rebuild_active_slots() -> void:
	for child: Node in _active_slot_list.get_children():
		_active_slot_list.remove_child(child)
		child.queue_free()
	_active_slot_buttons.clear()
	_modifier_buttons.clear()

	if hero_skill_build == null:
		return
	var bindings: Array[String] = hero_skill_build.get_active_slots()
	for i: int in range(ACTIVE_SLOT_LABELS.size()):
		var row := HBoxContainer.new()
		row.name = "SlotRow_%s" % ACTIVE_SLOT_LABELS[i]

		var slot_button := Button.new()
		slot_button.name = "ActiveSlot_%s" % ACTIVE_SLOT_LABELS[i]
		slot_button.focus_mode = Control.FOCUS_ALL
		slot_button.clip_text = true
		# Real bug found via live Godot MCP verification (2026-09-01): neither
		# button in this row had a size_flags_horizontal set, so HBoxContainer
		# gave each only its own tiny minimum content size instead of sharing
		# the row's full width -- with clip_text=true, slot_button collapsed to
		# ~42px (icon-only), and its "A: Cleave [ACTIVE]" text was entirely
		# invisible, clipped away. EXPAND_FILL with a 3:1 stretch ratio against
		# the modifier button gives the skill name the majority of the row
		# while still leaving room for the sockets.
		slot_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_button.size_flags_stretch_ratio = 3.0
		var bound: String = bindings[i] if i < bindings.size() else ""
		var slot_text: String = "%s: %s" % [ACTIVE_SLOT_LABELS[i], _skill_label(bound) if not bound.is_empty() else tr("SKILL_BUILD_SLOT_EMPTY")]
		_build_button_content(slot_button, _skill_icon(bound), slot_text)
		_apply_archetype_style(slot_button, bound)
		if not bound.is_empty():
			_wire_skill_detail(slot_button, bound)
		slot_button.pressed.connect(_on_active_slot_pressed.bind(i))
		_wire_focus_ring(slot_button)
		row.add_child(slot_button)
		_active_slot_buttons[i] = slot_button

		var modifier_button: Button = _make_modifier_button(i, bound)
		if bound.is_empty():
			# 2026-10-25 AAA UI pass: an empty slot is a recessed socket asking to
			# be filled, not a row of placeholder text. The modifier
			# button keeps its place in the row (stable layout) but is not shown.
			for style_state: String in ["normal", "hover", "pressed", "focus"]:
				slot_button.add_theme_stylebox_override(style_state, ShellChromeStyle.skin_inset())
			slot_button.modulate = Color(1, 1, 1, EMPTY_SLOT_ALPHA)
			modifier_button.modulate.a = 0.0
			modifier_button.focus_mode = Control.FOCUS_NONE
		row.add_child(modifier_button)
		_modifier_buttons[i] = modifier_button

		_active_slot_list.add_child(row)


## Builds this button's icon+text content as manually-composed children
## (a fixed-size TextureRect + a Label) instead of Godot's native
## `Button.icon`/`Button.text`. Real bug found via live Godot MCP
## verification (2026-09-01): `Button`'s `icon_max_width` theme constant
## caps the icon's rendered WIDTH only — it scales the icon down preserving
## aspect ratio, with no independent height cap. The processed skill icons
## (assets/art/items/) are tight content crops with wildly varying aspect
## ratios (confirmed via get_ui_elements: library row heights ranged
## 31px-97px, "Ranger Totem" being the worst offender, a tall/narrow totem
## crop scaled to 32px wide but left to grow proportionally tall). This
## builder gives the icon a genuinely fixed 32x32 box (EXPAND_IGNORE_SIZE +
## STRETCH_KEEP_ASPECT_CENTERED, matching inventory_screen.gd's own
## established icon-sizing convention) so every row is a consistent height
## regardless of source art. `mouse_filter = MOUSE_FILTER_IGNORE` on every
## added child (and the wrapping HBoxContainer) so clicks still reach the
## Button underneath rather than being intercepted by its children.
func _build_button_content(button: Button, texture: Texture2D, label_text: String) -> void:
	button.text = ""
	button.icon = null
	# Real bug found via live Godot MCP verification (2026-09-01), same
	# session as the icon-aspect-ratio fix this function itself exists for:
	# with text/icon both cleared, Button's own computed minimum size
	# collapses to near-zero -- a plain Control (Button is not a Container)
	# never feeds an anchored child's size back into its own minimum-size
	# calculation, unlike a real Container. Every library/slot row
	# collapsed to a sliver and visibly overlapped its neighbors (confirmed
	# via screenshot) until this explicit minimum height was added.
	button.custom_minimum_size.y = ICON_MAX_WIDTH + 8.0

	var content := HBoxContainer.new()
	content.name = "Content"
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.add_theme_constant_override("separation", 6)

	if texture != null:
		var icon_rect := TextureRect.new()
		icon_rect.name = "Icon"
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_rect.custom_minimum_size = Vector2(ICON_MAX_WIDTH, ICON_MAX_WIDTH)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.texture = texture
		content.add_child(icon_rect)

	var label := Label.new()
	label.name = "Text"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = label_text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	content.add_child(label)

	button.add_child(content)
	# Inner padding: anchored flush, text and icons sat on the frame's border
	# (most visibly the slot letter on the empty-socket inset, 2026-10-25).
	content.offset_left = CONTENT_PADDING
	content.offset_right = -CONTENT_PADDING


## Display-name lookup for a skill_id, falling back to the raw skill_id
## itself if no SkillDefinitionResource resolves (an orphaned/unrecognized
## skill_id — see hero-skill-build.md's own AC-21/AC-22 orphan handling;
## this screen still needs to show SOMETHING for it, not a blank button).
## Ultimates have no SkillDefinitionResource, so _skill_label() would echo
## the raw id ("physical_ascendant") -- use the Ultimate's own name instead.
func _ultimate_display_name(ultimate_id: String) -> String:
	return UltimateComboTable.display_name(StringName(ultimate_id))


func _skill_label(skill_id: String) -> String:
	if skill_id.is_empty():
		return skill_id
	var definition: SkillDefinitionResource = GGameDataRegistry.get_skill_definition(StringName(skill_id))
	if definition == null or definition.display_name.is_empty():
		return skill_id
	return definition.display_name


## Icon lookup for a skill_id — null for an empty/orphaned skill_id or a
## skill whose content-authoring pass hasn't set an icon (renders as
## Button's own no-icon layout, same as before this feature landed).
func _skill_icon(skill_id: String) -> Texture2D:
	if skill_id.is_empty():
		return null
	var definition: SkillDefinitionResource = GGameDataRegistry.get_skill_definition(StringName(skill_id))
	if definition == null:
		return null
	return definition.icon


## Category lookup for a skill_id — "" for an empty/orphaned skill_id.
func _skill_category(skill_id: String) -> String:
	if skill_id.is_empty():
		return ""
	var definition: SkillDefinitionResource = GGameDataRegistry.get_skill_definition(StringName(skill_id))
	if definition == null:
		return ""
	return definition.category


## Applies UI Requirements' "slot frame's border takes the archetype's
## accent" (border only — the button's own bg/hover/pressed states are left
## at their Godot-default look, not fully re-skinned) plus a corner glyph
## badge (top-right, matching inventory_screen.gd's own corner-badge
## precedent for its quantity label). A no-op for an empty/orphaned
## skill_id — an empty active slot keeps its plain default look.
func _apply_archetype_style(button: Button, skill_id: String) -> void:
	var category: String = _skill_category(skill_id)
	if category.is_empty():
		return
	var accent: Color = ProjectileVisual.ARCHETYPE_COLORS.get(category, Color(0.5, 0.5, 0.5))
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.15, 0.15, 0.15, 0.6)
	style.border_width_left = 3
	style.border_width_right = 3
	style.border_width_top = 3
	style.border_width_bottom = 3
	style.border_color = accent
	button.add_theme_stylebox_override("normal", style)

	var badge: Label = _make_glyph_badge(category, 16)
	badge.name = "ArchetypeBadge"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	badge.offset_left = -18.0
	badge.offset_top = 2.0
	badge.offset_right = -2.0
	badge.offset_bottom = 18.0
	button.add_child(badge)


## Builds one letter-glyph badge (see class doc comment for why a plain
## letter, not illustrated iconography) — a small square Label, background-
## tinted with ProjectileVisual.ARCHETYPE_COLORS, text set to
## ARCHETYPE_GLYPHS. Falls back to a neutral grey "?" for an unrecognized
## category rather than omitting the badge entirely (shape/glyph presence
## itself, not just its specific letter, is what colorblind-safety needs).
func _make_glyph_badge(category: String, size: int) -> Label:
	var badge := Label.new()
	badge.text = ARCHETYPE_GLYPHS.get(category, "?")
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.custom_minimum_size = Vector2(size, size)
	badge.add_theme_font_size_override("font_size", int(size * 0.65))
	var accent: Color = ProjectileVisual.ARCHETYPE_COLORS.get(category, Color(0.5, 0.5, 0.5))
	var style := StyleBoxFlat.new()
	style.bg_color = accent
	style.set_corner_radius_all(int(size * 0.2))
	badge.add_theme_color_override("font_color", Color.BLACK if accent.get_luminance() > 0.5 else Color.WHITE)
	badge.add_theme_stylebox_override("normal", style)
	return badge


## Draws one line per occupied active slot, from that slot button's center
## to the Ultimate label's center, tinted with the slot's own archetype
## accent (ProjectileVisual.ARCHETYPE_COLORS) — a plain geometric line, not
## illustrated art, matching this project's existing "no bespoke art
## invented, compose from StyleBoxFlat/draw primitives" precedent elsewhere
## in this screen (the archetype border/badge treatment) and across the
## codebase (e.g. FocusRingFactory). An empty slot draws nothing.
func _on_connector_lines_draw() -> void:
	if hero_skill_build == null:
		return
	var ultimate_center: Vector2 = _global_center_in_local(_ultimate_label)
	var bindings: Array[String] = hero_skill_build.get_active_slots()
	for i: int in range(ACTIVE_SLOT_LABELS.size()):
		if i >= bindings.size() or bindings[i].is_empty():
			continue
		var button: Button = _active_slot_buttons.get(i)
		if button == null:
			continue
		var category: String = _skill_category(bindings[i])
		var accent: Color = ProjectileVisual.ARCHETYPE_COLORS.get(category, Color(0.7, 0.7, 0.7))
		var slot_center: Vector2 = _global_center_in_local(button)
		_connector_lines.draw_line(slot_center, ultimate_center, accent, 2.0, true)


## Converts `control`'s global-space rect center into _connector_lines' own
## local coordinate space — the two Controls don't share a common ancestor
## transform assumption otherwise (this screen applies no scale/rotation
## anywhere today, but this stays correct even if that ever changes).
func _global_center_in_local(control: Control) -> Vector2:
	var global_center: Vector2 = control.get_global_rect().get_center()
	return _connector_lines.get_global_transform().affine_inverse() * global_center


## The button beside an active slot: one socket per modifier the skill takes, each
## showing what is fitted. Pressing it lists the player's modifiers for the skill.
func _make_modifier_button(slot_index: int, skill_id: String) -> Button:
	var button := Button.new()
	button.name = "Modifiers_%s" % ACTIVE_SLOT_LABELS[slot_index]
	button.clip_text = true
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_stretch_ratio = 1.0
	button.disabled = skill_id.is_empty()
	button.pressed.connect(_on_modifiers_pressed.bind(slot_index))
	_build_button_content(button, null, tr("SKILL_MODS_BUTTON"))
	_wire_focus_ring(button)
	var skill: SkillDefinitionResource = GGameDataRegistry.get_skill_definition(StringName(skill_id))
	if skill == null:
		return button
	var content: Node = button.get_node(^"Content")
	var fitted: Array[String] = hero_skill_build.get_effective_passive_loadout(skill_id)
	for socket: int in skill.passive_slot_count:
		var item_id: String = fitted[socket] if socket < fitted.size() else ""
		var frame := PanelContainer.new()
		frame.name = "Socket%d" % socket
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.custom_minimum_size = Vector2(SOCKET_PX, SOCKET_PX)
		frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var hole := StyleBoxFlat.new()
		hole.bg_color = Color(0.05, 0.04, 0.05, 0.85)
		hole.border_color = FOCUS_RING_COLOR if item_id != "" else Color(0.5, 0.45, 0.4, 0.8)
		hole.set_border_width_all(1)
		hole.set_corner_radius_all(int(SOCKET_PX * 0.5))
		frame.add_theme_stylebox_override("panel", hole)
		if item_id != "":
			var art := TextureRect.new()
			art.mouse_filter = Control.MOUSE_FILTER_IGNORE
			art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			art.texture = GGameDataRegistry.get_item_definition(StringName(item_id)).icon
			frame.add_child(art)
		content.add_child(frame)
	button.tooltip_text = tr("SKILL_MODS_BUTTON_TIP") % [_fitted_count(skill_id), skill.passive_slot_count]
	_wire_skill_detail(button, skill_id)
	return button


func _fitted_count(skill_id: String) -> int:
	return hero_skill_build.get_effective_passive_loadout(skill_id).filter(func(item_id: String) -> bool: return item_id != "").size()


## GDD (simplified, see class doc comment): pressing an occupied active slot
## clears it; pressing an empty slot is a no-op here (assignment happens
## from the library side, matching tarot_screen.gd's "press the source item"
## model rather than "press the empty destination").
func _on_active_slot_pressed(slot_index: int) -> void:
	if hero_skill_build == null:
		return
	var bindings: Array[String] = hero_skill_build.get_active_slots()
	if slot_index >= bindings.size() or bindings[slot_index].is_empty():
		return
	hero_skill_build.set_active_slot(slot_index, "")


# ---------------------------------------------------------------------------
# Skill modifiers (hero-skill-build.md Rules 13 and 14)
# ---------------------------------------------------------------------------

## Lists the modifiers for the skill in `slot_index` in the library's place;
## pressing the same button again brings the library back.
func _on_modifiers_pressed(slot_index: int) -> void:
	_modifier_slot = -1 if _modifier_slot == slot_index else slot_index
	_rebuild_library()
	if _modifier_slot == -1:
		_modifier_buttons[slot_index].grab_focus.call_deferred()
	else:
		_library_list.get_child(-1 if _modifier_rows.is_empty() else 1).grab_focus.call_deferred()


## The skill whose modifiers are listed, or "" while the library is shown.
func _modifier_skill() -> String:
	return hero_skill_build.get_active_slots()[_modifier_slot] if _modifier_slot != -1 else ""


## A back button and one row per modifier the player owns: those that fit first.
func _rebuild_modifier_list(skill_id: String) -> void:
	var skill: SkillDefinitionResource = GGameDataRegistry.get_skill_definition(StringName(skill_id))
	var back := Button.new()
	back.name = "ModifiersBack"
	back.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CANCEL)
	_build_button_content(back, null, "%s · %s" % [tr("SKILL_MODS_BACK"),
			tr("SKILL_MODS_TITLE") % [_skill_label(skill_id), _fitted_count(skill_id), skill.passive_slot_count]])
	back.pressed.connect(func() -> void: _on_modifiers_pressed(_modifier_slot))
	_wire_focus_ring(back)
	_library_list.add_child(back)

	var owned: Array[String] = _owned_modifiers()
	if owned.is_empty():
		var note := Label.new()
		note.name = "NoModifiers"
		note.text = tr("SKILL_MODS_NONE")
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_library_list.add_child(note)
		_library_list.move_child(back, -1)
		return
	var fits: Callable = func(item_id: String) -> bool: return hero_skill_build.is_modifier_compatible(item_id, skill)
	for item_id: String in owned.filter(fits) + owned.filter(func(id: String) -> bool: return not fits.call(id)):
		var item: ItemDefinitionResource = GGameDataRegistry.get_item_definition(StringName(item_id))
		var home: String = hero_skill_build.get_modifier_home(item_id)
		var tag: String = ""
		if not fits.call(item_id):
			tag = tr("SKILL_MODS_NO_FIT")
		elif home == skill_id:
			tag = tr("SKILL_MODS_FITTED")
		elif home != "":
			tag = tr("SKILL_MODS_ELSEWHERE") % _skill_label(home)
		var button := Button.new()
		button.name = "Modifier_%s" % item_id
		button.focus_mode = Control.FOCUS_ALL
		_build_button_content(button, item.icon, ("%s %s" % [item.display_name, tag]).strip_edges())
		button.disabled = not fits.call(item_id)
		button.modulate.a = 0.45 if button.disabled else 1.0
		button.pressed.connect(_on_modifier_pressed.bind(item_id))
		button.focus_entered.connect(_show_modifier_detail.bind(item_id))
		button.mouse_entered.connect(_show_modifier_detail.bind(item_id))
		_wire_focus_ring(button)
		_library_list.add_child(button)
		_modifier_rows[item_id] = button


## In the bag or fitted to a skill.
func _owned_modifiers() -> Array[String]:
	var out: Array[String] = hero_skill_build.get_fitted_modifiers()
	for index: int in GInventory.get_slot_count():
		var item_id: String = GInventory.get_slot_contents(index).get("item_id", "")
		var item: ItemDefinitionResource = GGameDataRegistry.get_item_definition(StringName(item_id)) if item_id != "" else null
		if item != null and item.skill_modifier != null and not out.has(item_id):
			out.append(item_id)
	out.sort()
	return out


## Takes a fitted modifier out, or fits it (HeroSkillBuild.fit_modifier).
func _on_modifier_pressed(item_id: String) -> void:
	var skill_id: String = _modifier_skill()
	var done: bool = hero_skill_build.take_out_modifier(item_id) if hero_skill_build.get_modifier_home(item_id) == skill_id \
			else hero_skill_build.fit_modifier(skill_id, item_id)
	_rebuild_everything()  # a modifier change sends no event (AC-13)
	_modifier_rows[item_id].grab_focus()
	if not done:  # after the focus, which shows the detail
		_skill_detail_label.text = tr("SKILL_MODS_BAG_FULL")


## What the modifier does, over the skill as it is with everything fitted now.
func _show_modifier_detail(item_id: String) -> void:
	var item: ItemDefinitionResource = GGameDataRegistry.get_item_definition(StringName(item_id))
	var skill_id := StringName(_modifier_skill())
	_skill_detail_label.text = "%s\n%s\n%s\n\n%s" % [item.display_name, SkillEffectText.describe_modifier(item),
			SkillEffectText.describe_fit(item),
			SkillEffectText.describe_skill(GGameDataRegistry.get_skill_definition(skill_id), hero_skill_build.get_effect(skill_id))]


# ---------------------------------------------------------------------------
# Library panel — assignable skills
# ---------------------------------------------------------------------------

## Roadmap treatment resolved 2026-09-01 (player decision, AskUserQuestion —
## hero-skill-build.md's own Open Question: "does the library panel intend to
## show not-yet-learned (locked) skills... needs a decision before UI
## implementation"): yes — the FULL catalogue (GameDataRegistry.
## get_all_skill_definitions(), not just get_assignable_skills()) is always
## listed. A not-yet-learned skill is disabled, dimmed, and tagged
## "[LOCKED]". **Correction to that GDD's own wording, same category as this
## file's archetype-glyph finding**: it calls for "the existing grey-out-
## plus-lock-icon convention (same lock glyph as Inventory/Crafting/Tarot)"
## — false on inspection. tarot_screen.gd's own doc comment states its
## established convention is a plain-text bracketed tag
## ("[LOCKED]"/"[EQUIPPED]"/"[AVAILABLE]"/"[CONFLICT: ...]"), explicitly
## NOT a corner-anchored glyph, "since no card art/badge iconography exists
## anywhere in this project." This screen now matches that REAL convention
## (a "[LOCKED]" text tag + dimming), not the GDD's inaccurate "lock icon"
## description of it.
func _rebuild_library() -> void:
	for child: Node in _library_list.get_children():
		_library_list.remove_child(child)
		child.queue_free()
	_library_buttons.clear()
	_modifier_rows.clear()

	if hero_skill_build == null:
		return
	if _modifier_skill() != "":
		_rebuild_modifier_list(_modifier_skill())
		return
	_modifier_slot = -1  # its skill was taken off
	var assignable: Array[String] = hero_skill_build.get_assignable_skills()
	var assignable_set: Dictionary[String, bool] = {}
	for id: String in assignable:
		assignable_set[id] = true

	var all_ids: Array[String] = []
	for id: StringName in GGameDataRegistry.get_all_skill_definitions():
		all_ids.append(String(id))
	all_ids.sort()

	for skill_id: String in all_ids:
		var is_locked: bool = not assignable_set.has(skill_id)
		var button := Button.new()
		button.name = "Library_%s" % skill_id
		button.focus_mode = Control.FOCUS_ALL
		button.clip_text = true
		var is_active: bool = hero_skill_build.get_active_slots().has(skill_id)
		var suffix: String = tr("SKILL_BUILD_TAG_LOCKED") if is_locked else (tr("SKILL_BUILD_TAG_ACTIVE") if is_active else "")
		var library_text: String = "%s %s" % [_skill_label(skill_id), suffix] if not suffix.is_empty() else _skill_label(skill_id)
		_build_button_content(button, _skill_icon(skill_id), library_text)
		_apply_archetype_style(button, skill_id)
		if is_locked:
			button.disabled = true
			button.modulate = Color(1.0, 1.0, 1.0, 0.45)
		button.pressed.connect(_on_library_skill_pressed.bind(skill_id))
		_wire_skill_detail(button, skill_id)
		_wire_focus_ring(button)
		_library_list.add_child(button)
		_library_buttons[skill_id] = button


## GDD simplification (see class doc comment): assigns to the first empty
## active slot; a no-op if all 4 are already filled (matching
## set_active_slot()'s own LOCKED/out-of-range rejection shape -- zero
## mutation, no crash). Also rejects a not-yet-learned skill_id even if
## called directly (not through the UI's own `button.disabled` gate, which
## only blocks a real player click) -- defense in depth, matching this
## project's general "never trust a UI-only reject" discipline (e.g.
## HeroSkillBuild.is_locked()'s own data-layer gate, not just a disabled
## button elsewhere in this codebase).
func _on_library_skill_pressed(skill_id: String) -> void:
	if hero_skill_build == null:
		return
	if not hero_skill_build.get_assignable_skills().has(skill_id):
		return
	var bindings: Array[String] = hero_skill_build.get_active_slots()
	for i: int in range(bindings.size()):
		if bindings[i].is_empty():
			hero_skill_build.set_active_slot(i, skill_id)
			return


# ---------------------------------------------------------------------------
# Skill detail panel (skill effect UI, 2026-10-07)
# ---------------------------------------------------------------------------

func _build_skill_detail_panel() -> void:
	var panel := PanelContainer.new()
	panel.name = "SkillDetail"
	_skill_detail_label = Label.new()
	_skill_detail_label.name = "SkillDetailLabel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skill_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Top-aligned in a column as tall as the library, so the text never moves
	# the library as focus changes (the old fixed 160 px height did that job).
	_skill_detail_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_skill_detail_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_skill_detail_label.text = tr("SKILL_DETAIL_PROMPT")
	panel.add_child(_skill_detail_label)
	_library_list.get_parent().get_parent().get_parent().add_child(panel)


func _wire_skill_detail(button: Button, skill_id: String) -> void:
	button.focus_entered.connect(_show_skill_detail.bind(skill_id))
	button.mouse_entered.connect(_show_skill_detail.bind(skill_id))


func _show_skill_detail(skill_id: String) -> void:
	if _skill_detail_label == null:
		return
	var skill: SkillDefinitionResource = GGameDataRegistry.get_skill_definition(StringName(skill_id))
	if skill == null:
		_skill_detail_label.text = tr("SKILL_DETAIL_PROMPT")
		return
	var text: String = SkillEffectText.describe_skill(skill,
			hero_skill_build.get_effect(StringName(skill_id)) if hero_skill_build != null else null)
	if hero_skill_build != null and not hero_skill_build.get_assignable_skills().has(skill_id):
		var conditions: String = _unlock_conditions_text(skill)
		if not conditions.is_empty():
			text += "\n" + conditions
	_skill_detail_label.text = text


## Unlock conditions for a not-yet-learned skill. Skills are learned only by
## picking them at their archetype chain's Choice node in the Skill Tree
## (Tower Mastery just earns the points), so this reads that node: which one,
## whether an earlier node must come first, whether a point is available, or
## whether a sibling was already chosen (permanently locked out).
func _unlock_conditions_text(skill: SkillDefinitionResource) -> String:
	if hero_skill_tree == null:
		return ""
	var archetype: String = skill.category
	var node_index: int = -1
	for index: int in HeroSkillTree.TIER_FOR_CHOICE_NODE:
		if HeroSkillTree.TIER_FOR_CHOICE_NODE[index] == skill.tier:
			node_index = index
	if node_index < 0 or not HeroSkillTree.ARCHETYPES.has(archetype):
		return ""
	var archetype_name: String = tr("SKILL_TREE_ARCHETYPE_%s" % archetype.to_upper())
	var node_name: String = tr("SKILL_TREE_NODE_CHOICE_%d" % node_index)
	var state: Dictionary = hero_skill_tree.get_node_state(archetype, node_index)
	if state.get("unlocked", false) as bool:
		var chosen: String = state.get("chosen_skill_id", "") as String
		return tr("SKILL_UNLOCK_LOCKED_OUT") % [_skill_label(chosen), archetype_name, node_name]

	var lines: Array[String] = [tr("SKILL_UNLOCK_HEADER") % [archetype_name, node_name]]
	var first_locked: int = hero_skill_tree.get_first_locked_node_index(archetype)
	if first_locked >= 0 and first_locked < node_index:
		var prior_name: String = tr("SKILL_TREE_NODE_MINOR") if first_locked == 0 else tr("SKILL_TREE_NODE_CHOICE_%d" % first_locked)
		lines.append(tr("SKILL_UNLOCK_REQUIRES_NODE") % [archetype_name, prior_name])
	var points: int = hero_skill_tree.skill_tree_points.get(archetype, 0) + hero_skill_tree.overflow_points
	lines.append(tr("SKILL_UNLOCK_POINTS") % [archetype_name, points, archetype_name])
	return "\n".join(lines)


# ---------------------------------------------------------------------------
# Focus ring (ADR-0011)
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
	for button: Button in _active_slot_buttons.values():
		var ring: Panel = button.get_node_or_null("FocusRing") as Panel
		if ring != null:
			ring.visible = button.has_focus() and _input_mode_tracker.is_focus_ring_visible()
	for button: Button in _library_buttons.values() + _modifier_rows.values() + _modifier_buttons.values():
		var ring: Panel = button.get_node_or_null("FocusRing") as Panel
		if ring != null:
			ring.visible = button.has_focus() and _input_mode_tracker.is_focus_ring_visible()


# ---------------------------------------------------------------------------
# Test/inspection accessors
# ---------------------------------------------------------------------------

func get_active_slot_button(slot_index: int) -> Button:
	return _active_slot_buttons.get(slot_index)


func get_modifier_button(slot_index: int) -> Button:
	return _modifier_buttons.get(slot_index)


## The row of an owned modifier while the modifiers are listed.
func get_modifier_row(item_id: String) -> Button:
	return _modifier_rows.get(item_id)


func get_library_button(skill_id: String) -> Button:
	return _library_buttons.get(skill_id)


## Text currently shown in the skill detail panel.
func get_skill_detail_text() -> String:
	return _skill_detail_label.text if _skill_detail_label != null else ""


func get_ultimate_label_text() -> String:
	return _ultimate_label.text
