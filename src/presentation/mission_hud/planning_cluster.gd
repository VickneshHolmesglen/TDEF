class_name PlanningCluster
extends Control

## Planning Cluster scaffold (Story 002, TR-hud-000, ADR-0031).
##
## GDD source: design/gdd/mission-hud.md — Core Rules Group 2 (Rules 5-8).
## Instantiated fresh from PlanningCluster.tscn on every SCOUT/INTERMISSION
## mount, torn down (remove_child() then queue_free(), never queue_free()
## alone) on every WAVE_ACTIVE entry — owned by MissionHud (Story 002's own
## MissionHud extension).
##
## This story owns only the phase-gated interactivity toggle (Rule 6's
## PRE_WAVE partial-interactivity requirement, set_pre_wave_interactivity())
## and the empty scaffold structure. Stories 003-007 fill in the actual
## content of each element below (route-preview overlay, blocked-cell
## highlight, Tower Build Panel, boss-lane telegraph marker, wave-composition
## display) — none of that rendering logic belongs here.

## Story 003 (TR-hud-001, PC-1): fires whenever this instance recomputes its
## own route (in response to path_invalidated) — MissionHud (the outer root)
## listens so its "last-known route" cache (Rule 11) stays in sync for the
## NEXT Planning Cluster mount, without this node needing a reference back
## to its own parent.
signal route_updated(routes: Array)

@onready var _ready_button: Button = $ReadyButton
## Story 010: Sell has its own phase+selection-driven visibility (AC-52),
## decoupled from NonReadyControls' group-level disable — it must actually
## disappear during PRE_WAVE, not just become non-interactive, so it's a
## sibling of NonReadyControls rather than a child of it.
@onready var _sell_button: Button = $SellButton
## Build-phase undo (2026-12-14): takes back the newest tower placed since
## the last wave started, for its full price. Left of Ready.
@onready var _undo_button: Button = $UndoButton
## Cycles the inspected tower's targeting mode (First/Last/Strongest/...).
@onready var _target_button: Button = $TargetButton
## Everything except Ready/Sell — build list, cell overlay/cursor.
## During PRE_WAVE, every child of this container becomes non-interactive
## (Rule 6) without being destroyed or hidden.
@onready var _non_ready_controls: Control = $NonReadyControls
## Holds one Line2D per SPAWN cell's rendered route (Story 003, Rules 9-11).
@onready var _route_overlay_host: Node2D = $RouteOverlayHost
## Holds one marker per blocked cell from the most recent tower_placement_blocked (Story 004, Rule 12).
@onready var _blocked_cell_host: Node2D = $BlockedCellHost
## Holds the single boss-lane telegraph marker, if any (Story 006, Rule 11c).
## PC-1's own spec (mission-hud.md line 262): Scout Blue (Art Bible 2.2,
## #2D5F8A) at ~40-55% opacity, static, no glow/pulse. render_route() never
## applied this -- the Line2D was left at Godot's stock default_color (opaque
## white), which read fine against the old flat-color grid fill but stood out
## as an unstyled placeholder once real terrain art landed (2026-08-08's
## terrain pass). Fixed here; the GDD's other PC-1 requirements (dashed/
## painted stroke, directional chevrons at turn points) are still open --
## logged as TD-hud-002, a separate rendering-technique task, not bundled
## into this color/opacity fix.
const ROUTE_PREVIEW_COLOR: Color = Color(0x2D / 255.0, 0x5F / 255.0, 0x8A / 255.0, 0.48)
const ROUTE_PREVIEW_WIDTH: float = 3.0
## 2026-10-11 gameplay-graphics pass (closes TD-hud-002's dashed stroke and
## chevrons): the route is a soft dashed band scaled to the cell size instead
## of a hairline, with a chevron every ROUTE_CHEVRON_EVERY cells pointing the
## way monsters walk. ROUTE_PREVIEW_WIDTH stays the floor at tiny zooms.
const ROUTE_WIDTH_PER_CELL: float = 0.09
const ROUTE_DASH_COLOR: Color = Color(0.62, 0.84, 1.0, 0.55)
const ROUTE_CHEVRON_COLOR: Color = Color(0.85, 0.95, 1.0, 0.8)
const ROUTE_CHEVRON_EVERY: int = 2
@onready var _boss_telegraph_host: Node2D = $BossTelegraphHost
## Holds the wave-composition preview lines (Story 007, Rules 11f-11i).
@onready var _composition_preview_host: VBoxContainer = $CompositionPreviewHost

## Tower Build Panel (tower.md's Visual/Audio Requirements, mission-hud.md's
## Zone E) -- one tile per GGameDataRegistry.get_all_tower_blueprints() entry.
## Added 2026-08-10: this list was the one Planning Cluster element the GDD
## named but no prior story had implemented -- placement was previously a
## hardcoded single-blueprint debug click in mission_scene.gd/the_gap.gd.
## Redesigned 2026-08-11 from a vertical list of full-text rows to a row of
## square icon-only tiles (HBoxContainer) -- cost/footprint/DPS/perk details
## moved to each tile's tooltip_text, shown on hover, instead of always-on
## row text.
##
## Player-reported 2026-08-16: a single-row HBoxContainer ran off the right
## edge of the screen once the registry had more blueprints than fit in
## 1280px (the 6th tile was fully offscreen) -- redesigned to a 3-column
## GridContainer inside a fixed-size ScrollContainer (BuildListScroll),
## anchored top-left instead of bottom-right, so the list grows downward
## and scrolls instead of running off-screen sideways.
@onready var _build_list: GridContainer = $NonReadyControls/BuildListScroll/BuildList
const TILE_SIZE: Vector2 = Vector2(42, 42)  ## 3 columns fit the 160 px side panel (UX overhaul 2026-10-09)
## Icon inset inside a tile: 12 -> 4 (player-requested 2026-11-08, bigger
## tower icons; the 3D renders are framed tight, see TOWER_ICON_FRAME_MARGIN).
const TILE_ICON_MARGIN: float = 4.0
## Keys (F1 to F9) for the first tiles of the build list, in order.
const BUILD_ACTIONS: Array[StringName] = [&"build_1", &"build_2", &"build_3", &"build_4", &"build_5",
		&"build_6", &"build_7", &"build_8", &"build_9"]
## Player-reported 2026-08-16: default theme buttons read as too translucent
## against the busy rock-textured mission backdrop -- explicit near-opaque
## styleboxes per button state make the tile face read clearly regardless
## of what's rendered behind it.
const TILE_BG_HOVER: Color = Color(0.20, 0.22, 0.27, 0.98)
const TILE_BG_PRESSED: Color = Color(0.09, 0.10, 0.12, 0.98)
## Frame round the tile whose tower or trap is being placed.
const TILE_SELECTED_BORDER := Color(0.95, 0.78, 0.36)
const TILE_PRICE_COLOR: Color = Color(1.0, 0.86, 0.5)
const TILE_PRICE_SHORT_COLOR: Color = Color(1.0, 0.5, 0.42)  ## the purse can't cover it
## Grid Placement Cursor (design/ux/interaction-patterns.md's own pattern) --
## a single footprint-sized rect that follows the mouse while a blueprint is
## selected, colored by TowerSystem.get_placement_preview()'s own validity
## result. This node never calls TowerSystem itself (Mission HUD holds no
## direct gameplay-system reference anywhere else in this file either) --
## the mission scene computes the preview and forwards it via
## tower_placement_preview_updated, the same decoupling
## _on_tower_placement_blocked() already uses for the blocked-cell markers.
@onready var _placement_cursor: ColorRect = $NonReadyControls/PlacementCursor
var _placement_valid: bool = true
const PLACEMENT_VALID_COLOR: Color = Color(0.2, 0.85, 0.3, 0.35)
const PLACEMENT_INVALID_COLOR: Color = Color(0.9, 0.2, 0.2, 0.35)
## Free placement (2026-11-04): tint for cells an off-grid square only partly
## overlaps. They become non-walkable too, and without this a player sees a
## gap enemies cannot use (free-flow-options spec, option B risk).
const PLACEMENT_COVER_COLOR: Color = Color(1.0, 0.8, 0.2, 0.4)
const PLACEMENT_COVER_BORDER: Color = Color(1.0, 0.85, 0.3, 0.9)

## Holds one ColorRect per cell the placement ghost covers beyond its own
## square's grid block. Built in _ready(), drawn under the cursor.
var _cover_cell_host: Control = null

## Translucent drag-preview of the tower actually being placed (2026-08-10,
## player-requested addition) — layered on top of PlacementCursor's own
## valid/invalid tint so the cursor communicates both "which tower" and
## "would this placement succeed" at once. Uses the exact same per-archetype
## art and uniform-scale-by-height logic as TowerInstance.configure() so the
## preview matches what the tower will actually look like once placed.
@onready var _placement_preview_icon: TextureRect = $NonReadyControls/PlacementPreviewIcon
## Tracked locally (not read from mission_scene.gd/the_gap.gd) so this stays
## a pure EventBus-driven listener like every other host in this file —
## set the instant this cluster's own tile is pressed, cleared whenever the
## cursor hides (deselected or placement completes).
var _preview_blueprint_id: StringName = &""
## Terrain (ADR-0044): screen lift of the hovered spot (cover markers follow
## it) and the hovered spot's price, -1 = not hovering / base price.
var _cover_lift: float = 0.0
var _hover_cost: int = -1

var _build_buttons: Dictionary[StringName, Button] = {}
## Path traps (2026-12-13): trap kind -> its build tile, after the towers.
var _trap_buttons: Dictionary[StringName, Button] = {}
## Prices, role badges and trap pictures of every tile, in one node.
var _tile_marks := BuildTileMarks.new()
## One still 3D render per modelled blueprint (_tower_icon()), shared by its
## build tile and the placement ghost.
var _tower_views: Dictionary[StringName, TowerViewport3D] = {}
## Render size of each tower picture: big enough for the placement ghost at
## the closest mission zoom, so it never upscales.
const TOWER_ICON_RENDER_PX: int = 192
## Still pictures sit tight around the tower's outline (a small border so
## edges never touch the tile).
const TOWER_ICON_FRAME_MARGIN: float = 1.04
var _build_button_group := ButtonGroup.new()

## Art & Animation Pipeline Upgrade, vertical slice (design/art/animation-
## pipeline.md §2/§G7): this file previously had zero Tween usage despite
## sitting next to mission_hud.gd's 5 create_tween() sites (combat pulse,
## breach pulse/flash, damage numbers, toasts) — a real, audited
## inconsistency. This extends that same scale-pop idiom
## (_pulse_breach_counter()'s pattern in mission_hud.gd) to the Build Panel:
## the tile that was just successfully used to place a tower pops briefly,
## closing the "player pressed a tile, did it work?" feedback gap the tile
## itself never gave (only the world-space placement ripple + HUD gold
## deduction currently confirm a successful placement).
const PLACEMENT_PULSE_SCALE: float = 1.2
const PLACEMENT_PULSE_DURATION: float = 0.2

## MonsterResource.tier index -> display bucket name (matches MissionHud's
## BOSS_TIER=2 comment: 0=STANDARD 1=ELITE 2=BOSS). Fixed engine-side vocabulary,
## not game-balance data — not a gameplay-code-rules violation to keep local.
const TIER_NAMES: Array[String] = ["STANDARD", "ELITE", "BOSS"]

## cell_size is a fixed project-wide constant (mission-select.md's OQ-4
## resolution, registered in design/registry/entities.yaml) — not a local
## guess. Used only to size the blocked-cell highlight markers.
const CELL_SIZE_PX: float = 64.0

## Shared world->screen conversion for this file's 3 screen-space overlays
## (route-preview Line2D, blocked-cell markers, boss-lane telegraph marker).
## See render_route()'s own comment for the real timing bug found 2026-08-09
## in how this gets called on the very first render.
func _world_to_screen(world_pos: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform() * world_pos


## One grid cell's size on screen. The camera zoom is no longer 1.0 (it fits
## the map between the HUD side panels), so screen-space cell overlays scale
## by the canvas transform rather than assuming 64 screen pixels per cell.
func _screen_cell_size() -> Vector2:
	return Vector2(CELL_SIZE_PX, CELL_SIZE_PX) * get_viewport().get_canvas_transform().get_scale()


## The canvas transform each map overlay (route, blocked cells, boss lane) was
## last laid out with.
var _overlay_canvas: Dictionary[Node2D, Transform2D] = {}
## The routes render_route() showed last.
var _routes: Array = []


## Keeps the map overlays on their cells while the camera moves under them (a
## boss kill's zoom punch, the winning close-up, screen shake).
func _process(_delta: float) -> void:
	var canvas: Transform2D = get_viewport().get_canvas_transform()
	for host: Node2D in _overlay_canvas:
		host.transform = canvas * _overlay_canvas[host].affine_inverse()


## Notes the view `host` is being laid out with; call before filling it.
func _lay_out_on_map(host: Node2D) -> void:
	_overlay_canvas[host] = get_viewport().get_canvas_transform()
	host.transform = Transform2D.IDENTITY

## Test hook (AC-9/AC-12): true once _exit_tree() has actually run, proving
## the synchronous remove_child()-then-queue_free() teardown sequence
## disconnected this instance before a replacement could connect.
var _exit_tree_fired: bool = false

## Story 008 (ADR-0011): handed down by MissionHud right after instantiate()
## via set_input_mode_tracker() — not available yet inside this node's own
## _ready() (add_child() fires _ready() before the caller's next line runs),
## so the focus-ring's initial state/connection is established there instead.
var _input_mode_tracker: InputModeTracker = null
var _ready_focus_ring: Panel = null

const READY_LABEL: StringName = &"HUD_READY"
const EARLY_CALL_LABEL: StringName = &"HUD_READY_CALL_EARLY"
const SKIP_LABEL: StringName = &"HUD_SKIP_COUNTDOWN"  ## AC-42 — exact copy is a UX Spec concern, this is a placeholder

## Story 010: -1 = no tower currently inspected (sentinel, matches this
## story's own Implementation Notes). Tower Info Panel selection mechanics
## themselves are out of scope — this cluster only reads/holds the id.
var _inspected_tower_id: int = -1
var _is_pre_wave: bool = false
var _sell_focus_ring: Panel = null
## The inspected tower's current targeting mode, as the Target button shows it.
var _inspected_targeting_mode: String = ""
## Upgrade branch buttons (TowerSpecialization): one per path the inspected
## tower can still take, built in _ready() beside Target. Shown with Sell.
var _spec_buttons: Array[Button] = []
## Paths offered for the inspected tower (empty = none / already taken).
var _spec_paths: Array[StringName] = []
var _spec_cost: int = 0
## Branch the inspected tower already took (&"" when none) and the label
## that names it on the tower card, where the branch buttons were.
var _spec_taken: StringName = &""
var _spec_taken_label: Label = null
## Tower veterancy line on the tower card (stars, kills, bonus, next rank),
## above Target; fed by tower_veterancy_shown, shown with Sell.
var _veterancy_label: Label = null
var _constellation_label: Label = null
## What the picked tower holds now (eggs, spirits, heat), while a wave runs too.
var _holds_label: Label = null
var _veterancy_tower_id: int = -1
var _veterancy_rank: int = 0
var _veterancy_kills: int = 0
## Gold a sale of the inspected tower pays back (tower_sell_value_shown), -1 = unknown.
var _sell_refund: int = -1
## Tower Undo would take back and its refund (tower_undo_changed), -1 = none.
var _undo_tower_id: int = -1
var _undo_refund: int = 0

## Tower Stats Panel (player-requested 2026-08-16, "UI Changes.PNG" blue box):
## shows the selected Build Panel tile's full stats while it's armed for
## placement. Additive alongside the existing tooltip_text-on-hover (2026-08-11)
## rather than replacing it — a persistent panel is useful once a tile is
## already selected and the cursor has moved away from the build list itself.
@onready var _tower_stats_panel: PanelContainer = $TowerStatsPanel
@onready var _tower_stats_label: Label = $TowerStatsPanel/StatsLabel


func _ready() -> void:
	GEventBus.path_invalidated.connect(_on_path_invalidated)
	GEventBus.tower_placement_blocked.connect(_on_tower_placement_blocked)
	GEventBus.tower_placed.connect(_on_tower_placed)
	_ready_button.pressed.connect(_on_ready_pressed)
	_ready_button.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CONFIRM)
	# 2026-10-10 UI pass: Ready/Skip is the planning phase's primary action --
	# full right-column width at the bottom, mirroring Ultimate on the left,
	# in the same Sanctum Amber as every other launch/commit button.
	var ready_box: StyleBoxTexture = ShellChromeStyle.skin_launch()
	ready_box.content_margin_top = 4.0
	ready_box.content_margin_bottom = 4.0
	_ready_button.add_theme_stylebox_override("normal", ready_box)
	_ready_button.add_theme_stylebox_override("hover", ready_box)
	_sell_button.add_theme_stylebox_override("normal", ShellChromeStyle.skin_button_for(false))
	_build_ready_focus_ring()
	_ready_button.focus_entered.connect(_update_ready_focus_ring)
	_ready_button.focus_exited.connect(_update_ready_focus_ring)
	_sell_button.pressed.connect(_on_sell_pressed)
	_undo_button.add_theme_stylebox_override("normal", ShellChromeStyle.skin_button_for(false))
	_undo_button.tooltip_text = tr(&"HUD_UNDO_TOOLTIP")
	_undo_button.pressed.connect(_on_undo_pressed)
	GEventBus.tower_undo_changed.connect(_on_tower_undo_changed)
	GEventBus.tower_sell_value_shown.connect(_on_tower_sell_value_shown)
	GEventBus.tower_removed.connect(_on_tower_removed)
	_target_button.add_theme_stylebox_override("normal", ShellChromeStyle.skin_button_for(false))
	_target_button.tooltip_text = tr(&"HUD_TARGET_TOOLTIP")
	_target_button.pressed.connect(_on_target_pressed)
	GEventBus.tower_inspected.connect(_on_tower_inspected)
	GEventBus.tower_targeting_mode_changed.connect(_on_tower_targeting_mode_changed)
	_build_spec_buttons()
	_veterancy_label = _build_tower_line("VeterancyLabel", VETERANCY_LABEL_POSITION, VETERANCY_LABEL_SIZE)
	_holds_label = _build_tower_line("HoldsLabel", HOLDS_LABEL_POSITION, HOLDS_LABEL_SIZE)
	GEventBus.tower_holds_shown.connect(_on_tower_holds_shown)
	_build_crew_button()
	GEventBus.tower_crew_shown.connect(_on_tower_crew_shown)
	_constellation_label = _build_tower_line("ConstellationLabel", CONSTELLATION_LABEL_POSITION, CONSTELLATION_LABEL_SIZE)
	_constellation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	GEventBus.tower_specialization_offered.connect(_on_tower_specialization_offered)
	GEventBus.tower_specialized.connect(_on_tower_specialized)
	GEventBus.tower_veterancy_shown.connect(_on_tower_veterancy_shown)
	_build_sell_focus_ring()
	_sell_button.focus_entered.connect(_update_sell_focus_ring)
	_sell_button.focus_exited.connect(_update_sell_focus_ring)
	_update_sell_button_existence()
	GEventBus.resources_changed.connect(_on_resources_changed)
	GEventBus.phase_timer_tick.connect(_on_phase_timer_tick)
	GEventBus.countdown_hold_changed.connect(_on_countdown_hold_changed)
	GEventBus.tower_placement_preview_updated.connect(_on_tower_placement_preview_updated)
	GEventBus.trap_selected.connect(_on_trap_selected)
	GEventBus.trap_placed.connect(_on_trap_placed)
	_cover_cell_host = Control.new()
	_cover_cell_host.name = "PlacementCoverHost"
	_cover_cell_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_placement_cursor.draw.connect(_draw_blocked_cross)
	_placement_cursor.get_parent().add_child(_cover_cell_host)
	_placement_cursor.get_parent().move_child(_cover_cell_host, _placement_cursor.get_index())
	theme = MissionHud.make_theme()
	_build_list.add_child(_tile_marks.faces)  # before the tiles, so they draw over it
	_build_tower_list()
	_build_trap_tiles()
	_build_list.add_child(_tile_marks)  # after the tiles, so it draws over them
	_build_list.sort_children.connect(_tile_marks.refresh)
	# TextureRect's default expand_mode (EXPAND_KEEP_SIZE) makes its minimum
	# size equal the texture's native resolution, and Control.set_size()
	# clamps up to minimum size -- without this, _update_placement_preview_
	# icon()'s manually-computed small preview size gets silently overridden
	# back to the tower art's full native resolution (found live via MCP:
	# a 36x64 target rendered as 858x1003, covering most of the grid).
	_build_composition_card()
	_placement_preview_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_placement_preview_icon.stretch_mode = TextureRect.STRETCH_SCALE
	_tower_stats_panel.visible = false


func _exit_tree() -> void:
	if GEventBus.path_invalidated.is_connected(_on_path_invalidated):
		GEventBus.path_invalidated.disconnect(_on_path_invalidated)
	if GEventBus.tower_placement_blocked.is_connected(_on_tower_placement_blocked):
		GEventBus.tower_placement_blocked.disconnect(_on_tower_placement_blocked)
	if GEventBus.tower_placed.is_connected(_on_tower_placed):
		GEventBus.tower_placed.disconnect(_on_tower_placed)
	if GEventBus.tower_inspected.is_connected(_on_tower_inspected):
		GEventBus.tower_inspected.disconnect(_on_tower_inspected)
	if GEventBus.tower_targeting_mode_changed.is_connected(_on_tower_targeting_mode_changed):
		GEventBus.tower_targeting_mode_changed.disconnect(_on_tower_targeting_mode_changed)
	if GEventBus.tower_holds_shown.is_connected(_on_tower_holds_shown):
		GEventBus.tower_holds_shown.disconnect(_on_tower_holds_shown)
	if GEventBus.tower_crew_shown.is_connected(_on_tower_crew_shown):
		GEventBus.tower_crew_shown.disconnect(_on_tower_crew_shown)
	if GEventBus.tower_specialization_offered.is_connected(_on_tower_specialization_offered):
		GEventBus.tower_specialization_offered.disconnect(_on_tower_specialization_offered)
	if GEventBus.tower_specialized.is_connected(_on_tower_specialized):
		GEventBus.tower_specialized.disconnect(_on_tower_specialized)
	if GEventBus.tower_veterancy_shown.is_connected(_on_tower_veterancy_shown):
		GEventBus.tower_veterancy_shown.disconnect(_on_tower_veterancy_shown)
	if GEventBus.tower_undo_changed.is_connected(_on_tower_undo_changed):
		GEventBus.tower_undo_changed.disconnect(_on_tower_undo_changed)
	if GEventBus.tower_sell_value_shown.is_connected(_on_tower_sell_value_shown):
		GEventBus.tower_sell_value_shown.disconnect(_on_tower_sell_value_shown)
	if GEventBus.tower_removed.is_connected(_on_tower_removed):
		GEventBus.tower_removed.disconnect(_on_tower_removed)
	if _input_mode_tracker != null and _input_mode_tracker.input_mode_changed.is_connected(_update_ready_focus_ring):
		_input_mode_tracker.input_mode_changed.disconnect(_update_ready_focus_ring)
	if _input_mode_tracker != null and _input_mode_tracker.input_mode_changed.is_connected(_update_sell_focus_ring):
		_input_mode_tracker.input_mode_changed.disconnect(_update_sell_focus_ring)
	if GEventBus.resources_changed.is_connected(_on_resources_changed):
		GEventBus.resources_changed.disconnect(_on_resources_changed)
	if GEventBus.tower_placement_preview_updated.is_connected(_on_tower_placement_preview_updated):
		GEventBus.tower_placement_preview_updated.disconnect(_on_tower_placement_preview_updated)
	if GEventBus.countdown_hold_changed.is_connected(_on_countdown_hold_changed):
		GEventBus.countdown_hold_changed.disconnect(_on_countdown_hold_changed)
	if GEventBus.phase_timer_tick.is_connected(_on_phase_timer_tick):
		GEventBus.phase_timer_tick.disconnect(_on_phase_timer_tick)
	if GEventBus.trap_placed.is_connected(_on_trap_placed):
		GEventBus.trap_placed.disconnect(_on_trap_placed)
	if GEventBus.trap_selected.is_connected(_on_trap_selected):
		GEventBus.trap_selected.disconnect(_on_trap_selected)
	_exit_tree_fired = true


# ---------------------------------------------------------------------------
# Story 008 (Rules 16-18, Rules 23-24): Ready Button + InputModeTracker wiring.
# ---------------------------------------------------------------------------

## AC-41: fires synchronously, no HUD-side phase guard — Wave Manager is the
## sole authority (defense in depth pattern, same as Sell/Ultimate). AC-44:
## a stray press in the one-frame lag before this instance's own teardown is
## a non-issue by design (Wave Manager already silently ignores player_ready
## during WAVE_ACTIVE) — no debounce needed here.
## Early-call spec (design/quick-specs/early-wave-call-2026-11-04.md): during
## INTERMISSION the Ready button shows the gold Ready would pay right now
## ("Call Early +N"). Same formula ResourceEconomy pays with, so the preview
## and the payout cannot drift. Other phases keep their own label.
func _on_phase_timer_tick(phase: String, seconds_remaining: float) -> void:
	if phase != "INTERMISSION":
		return
	var gold: int = ResourceEconomy.early_call_gold(seconds_remaining, GWaveManager.get_wave_reward_scalar())
	if seconds_remaining >= WaveManager.EARLY_CALL_MIN_SECONDS and gold > 0 and GWaveManager.pays_early_call():
		_ready_button.text = tr(EARLY_CALL_LABEL) % gold
	else:
		_ready_button.text = tr(READY_LABEL)


## Holding the countdown gives up the early-call gold.
func _on_countdown_hold_changed(held: bool) -> void:
	if held:
		_ready_button.text = tr(READY_LABEL)


func _on_ready_pressed() -> void:
	GEventBus.player_ready.emit()


## AC-43: instanced once at MissionHud's root, shared across this epic's
## focusable controls — this cluster only holds a reference, connects to its
## input_mode_changed signal, and disconnects on its own teardown (_exit_tree()).
func set_input_mode_tracker(tracker: InputModeTracker) -> void:
	_input_mode_tracker = tracker
	_input_mode_tracker.input_mode_changed.connect(_update_ready_focus_ring)
	_input_mode_tracker.input_mode_changed.connect(_update_sell_focus_ring)
	_update_ready_focus_ring()
	_update_sell_focus_ring()


## Overlay child of ReadyButton, gated on has_focus() AND
## tracker.is_focus_ring_visible() — never merged into one boolean (ADR-0011),
## matching inventory_screen.gd's established FocusRing pattern.
func _build_ready_focus_ring() -> void:
	_ready_focus_ring = FocusRingFactory.build(_ready_button)


func _update_ready_focus_ring(_arg: Variant = null) -> void:
	if _input_mode_tracker == null:
		return
	_ready_focus_ring.visible = _ready_button.has_focus() and _input_mode_tracker.is_focus_ring_visible()


## Story 004 (Rule 12, PC-2): highlights blocked_cells to indicate the
## rejected footprint. AC-20/AC-21: primary_blocking_cell's sentinel
## (Vector2i(-1,-1)) branches between "one cell anchors attention" and
## "uniform, no single load-bearing cell" — both driven by the same event,
## a single function, never two independently-drifting code paths. No phase
## guard (AC-22) — tower_placement_blocked can only fire during SCOUT/
## INTERMISSION, enforced upstream by Tower/Pathfinding.
func _on_tower_placement_blocked(blocked_cells: Array, primary_blocking_cell: Vector2i) -> void:
	for child: Node in _blocked_cell_host.get_children():
		_blocked_cell_host.remove_child(child)
		child.queue_free()
	_lay_out_on_map(_blocked_cell_host)
	for cell: Vector2i in blocked_cells:
		var marker := ColorRect.new()
		var is_primary: bool = primary_blocking_cell != Vector2i(-1, -1) and cell == primary_blocking_cell
		marker.color = Color(1.0, 0.85, 0.0, 0.9) if is_primary else Color(1.0, 0.2, 0.2, 0.5)
		marker.size = _screen_cell_size()
		var world_pos: Vector2 = GGrid.cell_to_world(cell) - Vector2(CELL_SIZE_PX, CELL_SIZE_PX) * 0.5
		marker.position = _world_to_screen(world_pos)
		marker.set_meta("cell", cell)
		marker.set_meta("is_primary", is_primary)
		_blocked_cell_host.add_child(marker)


## Story 006 (Rule 11c, AC-30): renders the boss-lane telegraph marker at
## cell, or clears it if cell is the sentinel. Called by MissionHud (the
## outer root) whenever it caches a new value from wave_preview_available
## (Story 006's own AC-28) or hands off to a freshly-spawned instance.
func set_boss_telegraph_cell(cell: Vector2i) -> void:
	for child: Node in _boss_telegraph_host.get_children():
		_boss_telegraph_host.remove_child(child)
		child.queue_free()
	_lay_out_on_map(_boss_telegraph_host)
	if cell == Vector2i(-1, -1):
		return
	var marker := ColorRect.new()
	marker.color = Color(0.494, 0.180, 0.722, 0.7)  # Boss Purple (#7E2EB8), art-bible reference
	marker.size = _screen_cell_size()
	var world_pos: Vector2 = GGrid.cell_to_world(cell)
	marker.position = _world_to_screen(world_pos) - marker.size * 0.5
	marker.set_meta("cell", cell)
	_boss_telegraph_host.add_child(marker)


## AC-14: re-derives the route via find_path() — NEVER renders affected_cells
## (the union of changed-walkability cells, a tower's footprint) directly as
## a route line. AC-17/AC-18: no phase guard here by construction — this
## instance does not exist during WAVE_ACTIVE (Story 002's teardown), so it
## structurally cannot receive path_invalidated in that phase; PRE_WAVE is
## treated identically to INTERMISSION simply by having no special case for it.
func _on_path_invalidated(_affected_cells: Array) -> void:
	var routes: Array = GPathfindingSystem.get_all_routes()
	render_route(routes)
	route_updated.emit(routes)


## Renders one Line2D per route, screen-space via Grid.cell_to_world()
## composed with the viewport's canvas transform (matching ADR-0031's own
## established cell-to-screen conversion for this CanvasLayer-hosted HUD).
##
## Clears prior children via synchronous remove_child() before queue_free()
## — the same double-connected/stale-state bug class ADR-0031's own
## engine-specialist review caught in the Planning Cluster's swap sequence:
## queue_free() alone defers removal to end-of-frame, so a second
## render_route() call within the same frame (e.g. templates_ready
## immediately followed by a path_invalidated) would see the old, not-yet-
## freed children still present.
func render_route(routes: Array) -> void:
	_routes = routes
	for child: Node in _route_overlay_host.get_children():
		_route_overlay_host.remove_child(child)
		child.queue_free()
	_lay_out_on_map(_route_overlay_host)
	var cell_px: float = _screen_cell_size().x
	for route: Array in routes:
		var line := Line2D.new()
		line.default_color = ROUTE_DASH_COLOR
		line.width = maxf(ROUTE_PREVIEW_WIDTH, cell_px * ROUTE_WIDTH_PER_CELL)
		line.joint_mode = Line2D.LINE_JOINT_ROUND
		line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		line.end_cap_mode = Line2D.LINE_CAP_ROUND
		line.antialiased = true
		line.texture = _dash_texture()
		line.texture_mode = Line2D.LINE_TEXTURE_TILE
		line.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		for cell: Vector2i in route:
			var world_pos: Vector2 = GGrid.cell_to_world(cell)
			line.add_point(_world_to_screen(world_pos))
		_fade_at_traps(line, route)
		_add_route_chevrons(line, cell_px)
		_route_overlay_host.add_child(line)


func _on_trap_placed(_trap_id: int, _kind: StringName, _world_position: Vector2) -> void:
	render_route(_routes)


## The route line lies over the map, so it fades out at a trap instead of crossing it.
func _fade_at_traps(line: Line2D, route: Array) -> void:
	var traps := get_tree().get_first_node_in_group(PathTraps.GROUP_NAME) as PathTraps
	if traps == null or route.size() < 2 or not route.any(func(cell: Vector2i) -> bool: return traps.trap_at(cell) >= 0):
		return
	var offsets := PackedFloat32Array()
	var colors := PackedColorArray()
	for i: int in route.size():
		offsets.append(float(i) / float(route.size() - 1))
		colors.append(Color(ROUTE_DASH_COLOR, 0.0) if traps.trap_at(route[i]) >= 0 else ROUTE_DASH_COLOR)
	line.gradient = Gradient.new()
	line.gradient.offsets = offsets
	line.gradient.colors = colors


## One dash-and-gap repeat for the route line. Line2D tiles it along the
## stroke, scaled so its height matches the line width.
static func _dash_texture() -> ImageTexture:
	if _dash_texture_cache == null:
		var img := Image.create(12, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color(1, 1, 1, 0))
		img.fill_rect(Rect2i(0, 0, 7, 4), Color.WHITE)
		_dash_texture_cache = ImageTexture.create_from_image(img)
	return _dash_texture_cache
static var _dash_texture_cache: ImageTexture = null


## Adds a small chevron as a child of `line` midway along every
## ROUTE_CHEVRON_EVERY-th segment, pointing from the spawn toward the goal.
## Children of the line, so the overlay host still holds one node per route.
func _add_route_chevrons(line: Line2D, cell_px: float) -> void:
	var half: float = cell_px * 0.13
	var shapes: Array[PackedVector2Array] = []
	for i: int in range(1, line.get_point_count(), ROUTE_CHEVRON_EVERY):
		var from: Vector2 = line.get_point_position(i - 1)
		var to: Vector2 = line.get_point_position(i)
		if from.is_equal_approx(to):
			continue
		if line.gradient != null and minf(line.gradient.colors[i - 1].a, line.gradient.colors[i].a) == 0.0:
			continue  # beside a trap
		var dir: Vector2 = (to - from).normalized()
		var side: Vector2 = dir.orthogonal()
		var tip: Vector2 = (from + to) * 0.5 + dir * half
		shapes.append(PackedVector2Array([
			tip,
			tip - dir * half * 1.6 + side * half * 1.2,
			tip - dir * half * 1.0,
			tip - dir * half * 1.6 - side * half * 1.2,
		]))
	var chevrons := Node2D.new()
	chevrons.draw.connect(func() -> void:
		var batch := ShapeBatch.new()
		for shape: PackedVector2Array in shapes:
			batch.polygon(shape, ROUTE_CHEVRON_COLOR)
		batch.flush(chevrons))
	line.add_child(chevrons)


## Story 007 (Rules 11f-11i, PC-5 composition half): dispatches to the full
## per-monster breakdown (SCOUT, AC-36) or the tier-bucketed summary
## (INTERMISSION, AC-35). current_planning_phase is the phase this specific
## instance was (re)instantiated into (MissionHud's _current_phase at mount
## time, handed down synchronously) — never re-derived from composition's own
## shape (AC-37). AC-38: this instance's host starts empty by construction
## every mount, so no explicit clear-before-first-render is needed here; the
## clear inside each render helper only guards a second wave_preview_available
## arriving within the same mount (should not happen per Rule 11h, but keeps
## this symmetric with render_route()/_on_tower_placement_blocked()'s own
## clear-then-repopulate pattern).
func render_composition_preview(composition: Array, current_planning_phase: String) -> void:
	if current_planning_phase == "SCOUT":
		_render_full_breakdown(composition)  # AC-36
	else:  # INTERMISSION
		_render_tier_bucketed(composition)  # AC-35
	_layout_composition_card.call_deferred()


## AC-35: one line per non-zero tier bucket (never a bucket with count 0),
## e.g. 2 lines for "10 STANDARD, 2 ELITE" when no BOSS entry is present.
func _render_tier_bucketed(composition: Array) -> void:
	_clear_composition_preview_host()
	var totals: Dictionary[String, int] = {"STANDARD": 0, "ELITE": 0, "BOSS": 0}
	var boss_hint: String = ""
	for entry: Dictionary in composition:
		var resource: MonsterResource = GGameDataRegistry.get_monster_resource(entry["monster_id"])
		if resource == null:
			continue
		totals[TIER_NAMES[resource.tier]] += entry["count"] as int
		if TIER_NAMES[resource.tier] == "BOSS":
			boss_hint = "%s\n%s" % [resource.display_name, resource.hint()]
	for tier_name: String in TIER_NAMES:
		if totals[tier_name] > 0:
			var label := Label.new()
			# Localized tier word (was the raw "STANDARD"/"ELITE" enum -- 2026-10-04 smoke check).
			label.text = tr("HUD_PREVIEW_TIER_COUNT") % [totals[tier_name], tr("HUD_TIER_" + tier_name)]
			label.add_theme_font_size_override("font_size", MissionHud.BODY_FONT_SIZE)
			label.add_theme_color_override("font_color", ShellChromeStyle.UI_PARCHMENT)
			if tier_name == "BOSS":
				label.tooltip_text = boss_hint
				label.mouse_filter = Control.MOUSE_FILTER_STOP
			_composition_preview_host.add_child(label)
	# Captains (2026-12-23): name the mini-boss leading the wave, so the player
	# can prepare for it between waves.
	for entry: Dictionary in composition:
		if not entry.has("captain"):
			continue
		var captain_label := Label.new()
		captain_label.text = tr("HUD_PREVIEW_CAPTAIN") % tr(entry["captain"] as StringName)
		captain_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		captain_label.custom_minimum_size.x = COMPOSITION_TEXT_WIDTH
		captain_label.add_theme_font_size_override("font_size", MissionHud.BODY_FONT_SIZE)
		captain_label.add_theme_color_override("font_color", MonsterInstance.CAPTAIN_COLOR)
		_composition_preview_host.add_child(captain_label)
	var weak: PackedStringArray = weak_elements(composition)
	if not weak.is_empty():
		var weak_label := Label.new()
		weak_label.name = "WeakLine"
		weak_label.text = tr("HUD_PREVIEW_WEAK") % ", ".join(weak)
		weak_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		weak_label.custom_minimum_size.x = COMPOSITION_TEXT_WIDTH
		weak_label.add_theme_font_size_override("font_size", RESIST_FONT_SIZE)
		weak_label.add_theme_color_override("font_color", RESIST_WEAK_COLOR)
		_composition_preview_host.add_child(weak_label)


const WEAK_ELEMENTS_SHOWN: int = 2


## The damage types that pay off most against the whole wave, best first: each
## monster's weakness counts with its health, and resistances take it away again.
## Example: 4 Armored Brutes and 2 Bog Slimes -> ["Lightning", "Fire"]
static func weak_elements(composition: Array) -> PackedStringArray:
	var scores: Dictionary[String, float] = {}
	for entry: Dictionary in composition:
		var resource: MonsterResource = GGameDataRegistry.get_monster_resource(entry["monster_id"])
		if resource == null:
			continue
		for element: Variant in resource.elemental_resistances:
			scores[String(element)] = scores.get(String(element), 0.0) \
					- float(resource.elemental_resistances[element]) * resource.base_hp * int(entry["count"])
	var best: Array = scores.keys().filter(func(element: String) -> bool: return scores[element] > 0.0)
	best.sort_custom(func(a: String, b: String) -> bool: return scores[a] > scores[b])
	var names: PackedStringArray = []
	for element: String in best.slice(0, WEAK_ELEMENTS_SHOWN):
		names.append(TranslationServer.translate("SKILL_DAMAGE_TYPE_%s" % element.to_upper()))
	return names


const COMPOSITION_ICON_SIZE: Vector2 = Vector2(24, 24)
## A monster with a 3D model shows that model marching in place (as it walks
## the lane, and as in Mission Select's roster) instead of its old 2D sprite.
const COMPOSITION_FIGURE_SIZE: Vector2 = Vector2(44, 44)
const COMPOSITION_MARCH_SPEED_PX: float = 30.0

## AC-36: one row per WaveSpawnEntry-aggregated composition entry — NO tier
## aggregation, full information per tower.md Rule 8's "complete information"
## mandate for SCOUT's Wave 1 preview. Player-requested 2026-08-16 ("UI
## Changes.PNG" red box): each row shows the monster's real sprite
## (MonsterInstance.MONSTER_TEXTURES, the same art already rendered on the
## live monster) instead of its display_name text — falls back to text for
## any monster_id with no authored art yet, matching this project's
## established icon-with-text-fallback convention (_build_material_chip()).
## 2026-12-05: monsters with a 3D model show it marching instead (the sprite
## no longer matches what walks the lane); hovering a row names the monster.
func _render_full_breakdown(composition: Array) -> void:
	_clear_composition_preview_host()
	for entry: Dictionary in composition:
		var monster_id: StringName = entry["monster_id"]
		var resource: MonsterResource = GGameDataRegistry.get_monster_resource(monster_id)
		if resource == null:
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.tooltip_text = (resource.display_name + "\n" + resource.hint()).strip_edges()
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		var texture: Texture2D = MonsterInstance.MONSTER_TEXTURES.get(monster_id)
		var count_label := Label.new()
		if UnitModel3D.has_model(monster_id):
			row.add_child(UnitViewport3D.make_marching_figure(monster_id, COMPOSITION_FIGURE_SIZE, COMPOSITION_MARCH_SPEED_PX, resource.is_flying()))
			count_label.text = "x%d" % (entry["count"] as int)
		elif texture != null:
			var icon := TextureRect.new()
			icon.texture = texture
			icon.custom_minimum_size = COMPOSITION_ICON_SIZE
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			row.add_child(icon)
			count_label.text = "x%d" % (entry["count"] as int)
		else:
			count_label.text = "%s x%d" % [resource.display_name, entry["count"] as int]
		# Swarm waves (2026-12-15): a swarm row reads "x30 swarm".
		if entry.get("swarm", false):
			count_label.text += " " + tr("HUD_WAVE_SWARM_TAG")
		count_label.add_theme_font_size_override("font_size", MissionHud.BODY_FONT_SIZE)
		count_label.add_theme_color_override("font_color", ShellChromeStyle.UI_PARCHMENT)
		count_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var lines: Array[Dictionary] = resist_lines(resource)
		if lines.is_empty():
			row.add_child(count_label)
		else:
			# Damage-type resistances (2026-12-15): one small line per type under
			# the count, green for a weakness, grey-red for a resistance.
			var column := VBoxContainer.new()
			column.add_theme_constant_override("separation", 0)
			column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			column.add_child(count_label)
			for line: Dictionary in lines:
				var resist_label := Label.new()
				resist_label.text = line["text"] as String
				resist_label.add_theme_font_size_override("font_size", RESIST_FONT_SIZE)
				resist_label.add_theme_color_override("font_color", line["color"] as Color)
				column.add_child(resist_label)
			row.add_child(column)
			row.tooltip_text += "\n" + tr("HUD_RESIST_HINT")
		_composition_preview_host.add_child(row)


## Font size of the Next Wave card's resistance lines.
const RESIST_FONT_SIZE: int = 11
## A weakness (takes more damage of that type).
const RESIST_WEAK_COLOR: Color = Color(0.55, 0.92, 0.45)
## A resistance (takes less damage of that type), and armour plating.
const RESIST_STRONG_COLOR: Color = Color(0.92, 0.55, 0.48)


## The Next Wave card's damage-type lines for a monster, weaknesses first,
## then resistances, each sorted by size. An "armored" archetype adds
## "Plated -50%" (tower hits are halved before armour penetration).
## Example: Armored Brute -> [{text "Lightning +50%", green},
## {text "Plated -50%", red}, {text "Poison -50%", red}].
static func resist_lines(resource: MonsterResource) -> Array[Dictionary]:
	var weak: Array[Dictionary] = []
	var strong: Array[Dictionary] = []
	for element: Variant in resource.elemental_resistances:
		var value: float = resource.elemental_resistances[element] as float
		if is_zero_approx(value):
			continue
		var pct: int = roundi(absf(value) * 100.0)
		var elem_name: String = TranslationServer.translate("SKILL_DAMAGE_TYPE_%s" % String(element).to_upper())
		if value < 0.0:
			weak.append({"text": "%s +%d%%" % [elem_name, pct], "color": RESIST_WEAK_COLOR, "size": pct})
		else:
			strong.append({"text": "%s -%d%%" % [elem_name, pct], "color": RESIST_STRONG_COLOR, "size": pct})
	if resource.archetype_tag == &"armored":
		var plate: int = roundi((1.0 - DamageStatus.ARMORED_MITIGATION_MULTIPLIER) * 100.0)
		strong.append({"text": "%s -%d%%" % [TranslationServer.translate("HUD_RESIST_PLATED"), plate],
				"color": RESIST_STRONG_COLOR, "size": plate})
	var by_size := func(a: Dictionary, b: Dictionary) -> bool:
		return (a["size"] as int) > (b["size"] as int) or ((a["size"] as int) == (b["size"] as int) and (a["text"] as String) < (b["text"] as String))
	weak.sort_custom(by_size)
	strong.sort_custom(by_size)
	return weak + strong


## Wraps CompositionPreviewHost in a titled "Next Wave" card (2026-10-11
## gameplay-graphics pass). The host keeps its own children, so each row is
## still one host child. The card is bottom-anchored just above Sell and
## grows upward, so the status/loot cards above it can grow downward.
const COMPOSITION_CARD_BOTTOM: float = 616.0
## Group of the live Next Wave card, so WaveReport can stack above it.
const NEXT_WAVE_CARD_GROUP: StringName = &"hud_next_wave_card"
const COMPOSITION_CARD_LEFT: float = 1128.0
const COMPOSITION_CARD_WIDTH: float = 144.0
## A wrapping line needs its width up front, or the card grows to one word a row.
const COMPOSITION_TEXT_WIDTH: float = 124.0
var _composition_card: PanelContainer = null


func _build_composition_card() -> void:
	_composition_card = MissionHud.make_card("CompositionCard")
	_composition_card.custom_minimum_size.x = COMPOSITION_CARD_WIDTH
	_composition_card.add_to_group(NEXT_WAVE_CARD_GROUP)
	add_child(_composition_card)
	move_child(_composition_card, _composition_preview_host.get_index())
	var body := VBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_constant_override("separation", 6)
	_composition_card.add_child(body)
	body.add_child(MissionHud.make_section_title(tr("HUD_SECTION_NEXT_WAVE")))
	_composition_preview_host.reparent(body, false)
	_composition_preview_host.position = Vector2.ZERO
	_composition_preview_host.add_theme_constant_override("separation", 4)
	_layout_composition_card()


## Shows the card only when it has rows, and re-pins its bottom edge.
func _layout_composition_card() -> void:
	if _composition_card == null:
		return
	_composition_card.visible = _composition_preview_host.get_child_count() > 0
	_composition_card.reset_size()
	var height: float = _composition_card.get_combined_minimum_size().y
	_composition_card.position = Vector2(COMPOSITION_CARD_LEFT, COMPOSITION_CARD_BOTTOM - height)


func _clear_composition_preview_host() -> void:
	for child: Node in _composition_preview_host.get_children():
		_composition_preview_host.remove_child(child)
		child.queue_free()


## AC-10: Ready remains interactive; every other child in this cluster
## becomes non-interactive. Reversed automatically on the next SCOUT/
## INTERMISSION mount, since a fresh instance always starts fully
## interactive by construction (never called with is_pre_wave=false
## explicitly — a new instance simply never enters this state).
func set_pre_wave_interactivity(is_pre_wave: bool) -> void:
	_ready_button.text = tr(SKIP_LABEL) if is_pre_wave else tr(READY_LABEL)  # AC-42
	_is_pre_wave = is_pre_wave
	_update_sell_button_existence()  # AC-52 — Sell disappears during PRE_WAVE regardless of selection
	for child: Node in _non_ready_controls.get_children():
		if child is BaseButton:
			(child as BaseButton).disabled = is_pre_wave
		elif child is Control:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE if is_pre_wave else Control.MOUSE_FILTER_STOP
	# Build list buttons are nested one level under NonReadyControls (inside
	# BuildList), so the direct-children loop above never reaches them --
	# without this, PRE_WAVE's "every child becomes non-interactive" (Rule 6)
	# would leave tower entries clickable during the one phase placement must
	# be blocked in. can_afford()'s own disabled state (_refresh_affordability())
	# is restored automatically on the next resources_changed/mount, so this
	# only needs to force `true` here, never force `false`.
	if is_pre_wave:
		for button: Button in _build_buttons.values():
			button.disabled = true
		for button: Button in _trap_buttons.values():
			button.disabled = true
	else:
		_refresh_affordability()


# ---------------------------------------------------------------------------
# Story 010 (Rules 21-22): Sell Button.
# ---------------------------------------------------------------------------

## AC-52: exists (visible) only outside PRE_WAVE AND while a tower is
## inspected. Called by set_pre_wave_interactivity() and set_inspected_tower()
## — the two independent axes this AC gates on.
func _update_sell_button_existence() -> void:
	_sell_button.visible = not _is_pre_wave and _inspected_tower_id != -1
	_sell_button.text = tr(&"HUD_SELL_FOR") % _sell_refund if _sell_refund >= 0 else tr(&"HUD_SELL")
	_target_button.visible = _sell_button.visible
	_undo_button.visible = not _is_pre_wave and _undo_tower_id != -1
	_undo_button.text = tr(&"HUD_UNDO_FOR") % _undo_refund
	_refresh_spec_buttons()
	_refresh_veterancy_label()
	_refresh_crew_button()


## Public setter for the (out-of-scope, assumed-external) Tower Info Panel
## selection state — this story only reads/holds the id, per its own scope note.
func set_inspected_tower(tower_id: int) -> void:
	if tower_id != _inspected_tower_id:
		_sell_refund = -1
	_inspected_tower_id = tower_id
	_update_sell_button_existence()


## AC-53: synchronous, current tower_id. AC-54: clears the Info Panel
## selection optimistically (i.e. this cluster's own knowledge of it) — does
## NOT remove the tower visually or touch any counter; that only happens on
## the separate, later tower_removed confirmation (Tower System's job, not
## this story's). AC-55: no HUD-side "one sell at a time" guard — a second,
## different tower_id can be inspected and sold immediately after, both
## tower_sell_requested calls independently in flight.
func _on_sell_pressed() -> void:
	GEventBus.tower_sell_requested.emit(_inspected_tower_id)
	set_inspected_tower(-1)


## Sell value of the selected tower, sent by the mission scene after tower_inspected.
func _on_tower_sell_value_shown(tower_id: int, refund: int) -> void:
	if tower_id != _inspected_tower_id:
		return
	_sell_refund = refund
	_update_sell_button_existence()


## Undo button state from TowerSystem (-1 = nothing to undo).
func _on_tower_undo_changed(tower_id: int, refund: int) -> void:
	_undo_tower_id = tower_id
	_undo_refund = refund
	_update_sell_button_existence()


func _on_undo_pressed() -> void:
	GEventBus.tower_undo_requested.emit()


## An undone (or otherwise removed) tower drops out of the selection.
func _on_tower_removed(tower_id: int, _grid_position: Vector2i, _archetype: String, _tag: String) -> void:
	if tower_id == _inspected_tower_id:
		set_inspected_tower(-1)


## The Undo button, for tests and the live check.
func get_undo_button() -> Button:
	return _undo_button


## The Sell button, for tests and the live check.
func get_sell_button() -> Button:
	return _sell_button


## Selection from the mission scene (a click on a placed tower, -1 = none).
func _on_tower_inspected(tower_id: int, targeting_mode: String) -> void:
	_inspected_targeting_mode = targeting_mode
	set_inspected_tower(tower_id)
	_refresh_target_button()


func _on_target_pressed() -> void:
	if _inspected_tower_id != -1:
		GEventBus.tower_targeting_cycle_requested.emit(_inspected_tower_id)


func _on_tower_targeting_mode_changed(tower_id: int, targeting_mode: String) -> void:
	if tower_id != _inspected_tower_id:
		return
	_inspected_targeting_mode = targeting_mode
	_refresh_target_button()


# ---------------------------------------------------------------------------
# Upgrade branches (TowerSpecialization, backlog 2026-12-12)
# ---------------------------------------------------------------------------

## Top-left corners of the two branch buttons: a column left of Target/Ready.
const SPEC_BUTTON_POSITIONS: Array[Vector2] = [Vector2(824, 600), Vector2(824, 660)]
const SPEC_BUTTON_SIZE: Vector2 = Vector2(144, 56)
const SPEC_BUTTON_FONT_SIZE: int = 11


func _build_spec_buttons() -> void:
	for i: int in SPEC_BUTTON_POSITIONS.size():
		var button := Button.new()
		button.name = "SpecButton%d" % i
		button.position = SPEC_BUTTON_POSITIONS[i]
		button.size = SPEC_BUTTON_SIZE
		button.visible = false
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.add_theme_font_size_override("font_size", SPEC_BUTTON_FONT_SIZE)
		button.add_theme_stylebox_override("normal", ShellChromeStyle.skin_button_for(false))
		button.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CONFIRM)
		button.pressed.connect(_on_spec_pressed.bind(i))
		add_child(button)
		_spec_buttons.append(button)
	_spec_taken_label = Label.new()
	_spec_taken_label.name = "SpecTakenLabel"
	_spec_taken_label.position = SPEC_BUTTON_POSITIONS[0]
	_spec_taken_label.size = SPEC_BUTTON_SIZE
	_spec_taken_label.visible = false
	_spec_taken_label.clip_text = true
	_spec_taken_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_spec_taken_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_spec_taken_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_spec_taken_label.add_theme_font_size_override("font_size", SPEC_BUTTON_FONT_SIZE)
	_spec_taken_label.add_theme_stylebox_override("normal", ShellChromeStyle.skin_button_for(false))
	add_child(_spec_taken_label)


## Tower veterancy line: sits above the Target button, same width.
const VETERANCY_LABEL_POSITION: Vector2 = Vector2(976, 560)
const VETERANCY_LABEL_SIZE: Vector2 = Vector2(144, 60)
const VETERANCY_LABEL_FONT_SIZE: int = 11
const VETERANCY_LABEL_COLOR: Color = Color(1.0, 0.86, 0.45)


## What its constellations give the tower: above the veterancy line, up to three bonuses.
const CONSTELLATION_LABEL_POSITION: Vector2 = Vector2(976, 496)
const CONSTELLATION_LABEL_SIZE: Vector2 = Vector2(144, 60)


## One line over the constellation's: "Eggs: 2 of 4".
const HOLDS_LABEL_POSITION: Vector2 = Vector2(976, 466)
const HOLDS_LABEL_SIZE: Vector2 = Vector2(144, 26)


func _on_tower_holds_shown(line: String) -> void:
	_holds_label.text = line
	_holds_label.visible = line != ""


func get_holds_label() -> Label:
	return _holds_label


## Sends the villager who mans the tower to another one: over the line that names them.
const CREW_BUTTON_POSITION: Vector2 = Vector2(976, 418)
const CREW_BUTTON_SIZE: Vector2 = Vector2(144, 40)
var _crew_button: Button = null
var _crew_trade: StringName = &""


func _build_crew_button() -> void:
	_crew_button = Button.new()
	_crew_button.name = "CrewButton"
	_crew_button.position = CREW_BUTTON_POSITION
	_crew_button.size = CREW_BUTTON_SIZE
	_crew_button.visible = false
	_crew_button.tooltip_text = tr(&"HUD_SEND_TOOLTIP")
	_crew_button.add_theme_stylebox_override("normal", ShellChromeStyle.skin_button_for(false))
	_crew_button.pressed.connect(func() -> void: GEventBus.crew_send_requested.emit(_inspected_tower_id))
	add_child(_crew_button)


func _on_tower_crew_shown(trade: StringName, sending: bool) -> void:
	_crew_trade = trade
	_crew_button.text = tr(&"HUD_SEND_PICK") if sending else tr("HUD_SEND_%s" % trade.to_upper())
	_refresh_crew_button()


func _refresh_crew_button() -> void:
	if _crew_button != null:
		_crew_button.visible = _sell_button.visible and _crew_trade != &""


## The Send button, for tests and the live check.
func get_crew_button() -> Button:
	return _crew_button


func _build_tower_line(line_name: String, at: Vector2, line_size: Vector2) -> Label:
	var label := Label.new()
	label.name = line_name
	label.position = at
	label.size = line_size
	label.visible = false
	label.clip_text = true
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", VETERANCY_LABEL_FONT_SIZE)
	label.add_theme_color_override("font_color", VETERANCY_LABEL_COLOR)
	label.add_theme_stylebox_override("normal", ShellChromeStyle.skin_button_for(false))
	add_child(label)
	return label


## The tower card's constellation line, for tests and the live check.
func get_constellation_label() -> Label:
	return _constellation_label


## The tower card's veterancy line, for tests and the live check.
func get_veterancy_label() -> Label:
	return _veterancy_label


## Veterancy text for a tower with `rank` (0-3) and `kills`, up to three
## lines: "★★ Veteran · 17 kills", "+16% dmg +10% spd", "Next rank at 30 kills".
## Example: PlanningCluster.veterancy_text(0, 3) -> "No rank · 3 kills\nRank 1 at 5 kills"
static func veterancy_text(rank: int, kills: int) -> String:
	var head: String
	if rank <= 0:
		head = TranslationServer.translate(&"HUD_VETERANCY_NONE") % kills
	else:
		head = TranslationServer.translate(&"HUD_VETERANCY_RANKED") % ["★".repeat(rank), kills]
	var next_at: int = TowerSystem.veterancy_next_threshold(kills)
	var tail: String
	if rank <= 0:
		tail = TranslationServer.translate(&"HUD_VETERANCY_FIRST") % next_at
	else:
		var bonus: String = TranslationServer.translate(&"HUD_VETERANCY_BONUS") % [
				roundi(TowerSystem.VETERANCY_DAMAGE_PER_RANK * 100.0 * rank),
				roundi(TowerSystem.VETERANCY_ATTACK_SPEED_PER_RANK * 100.0 * rank)]
		if next_at < 0:
			tail = bonus
		else:
			tail = bonus + "\n" + TranslationServer.translate(&"HUD_VETERANCY_NEXT") % next_at
	return head + "\n" + tail


func _on_tower_veterancy_shown(tower_id: int, rank: int, kills: int) -> void:
	_veterancy_tower_id = tower_id
	_veterancy_rank = rank
	_veterancy_kills = kills
	_refresh_veterancy_label()


func _refresh_veterancy_label() -> void:
	if _veterancy_label == null:
		return
	_veterancy_label.visible = _sell_button.visible and _veterancy_tower_id == _inspected_tower_id \
			and _inspected_tower_id != -1
	if _veterancy_label.visible:
		_veterancy_label.text = veterancy_text(_veterancy_rank, _veterancy_kills)
	var constellation := Constellation.find(get_tree()) if is_inside_tree() else null
	_constellation_label.text = constellation.bonus_lines(_inspected_tower_id) if constellation != null else ""
	_constellation_label.visible = _veterancy_label.visible and _constellation_label.text != ""


## The label naming the inspected tower's branch, for tests and the live check.
func get_spec_taken_label() -> Label:
	return _spec_taken_label


## The branch buttons, for tests and the live check.
func get_spec_buttons() -> Array[Button]:
	return _spec_buttons


func _on_tower_specialization_offered(tower_id: int, paths: Array[StringName], cost: int,
		taken: StringName) -> void:
	if tower_id != _inspected_tower_id:
		return
	_spec_paths = paths.duplicate()
	_spec_cost = cost
	_spec_taken = taken
	_refresh_spec_buttons()


func _on_tower_specialized(tower_id: int, path: StringName) -> void:
	if tower_id != _inspected_tower_id:
		return
	_spec_paths.clear()
	_spec_taken = path
	_refresh_spec_buttons()


func _on_spec_pressed(index: int) -> void:
	if _inspected_tower_id != -1 and index < _spec_paths.size():
		GEventBus.tower_specialization_requested.emit(_inspected_tower_id, _spec_paths[index])


## Shows one button per offered path while Sell shows; greys out the
## branches the player can't afford yet.
func _refresh_spec_buttons() -> void:
	if _spec_buttons.is_empty():
		return
	if _inspected_tower_id == -1:
		_spec_paths.clear()
		_spec_taken = &""
	_spec_taken_label.visible = _sell_button.visible and _spec_taken != &""
	if _spec_taken_label.visible:
		_spec_taken_label.text = tr(&"HUD_SPEC_TAKEN") % TowerSpecialization.display_name(_spec_taken) \
				+ "\n" + TowerSpecialization.description(_spec_taken)
		_spec_taken_label.add_theme_color_override("font_color",
				TowerSpecialization.color_of(_spec_taken).lerp(Color.WHITE, 0.35))
	var affordable: bool = GMissionEconomy.can_afford(_spec_cost)
	for i: int in _spec_buttons.size():
		var button: Button = _spec_buttons[i]
		button.visible = _sell_button.visible and i < _spec_paths.size()
		if not button.visible:
			continue
		var path: StringName = _spec_paths[i]
		button.text = tr(&"HUD_SPEC_BUTTON") % [TowerSpecialization.display_name(path), _spec_cost] \
				+ "\n" + TowerSpecialization.description(path)
		button.tooltip_text = tr(&"HUD_SPEC_TOOLTIP")
		button.disabled = not affordable


## Player-facing name of a targeting mode ("First", "Strongest", ...).
static func targeting_mode_label(targeting_mode: String) -> String:
	return TranslationServer.translate(StringName("TARGETING_" + targeting_mode))


func _refresh_target_button() -> void:
	_target_button.text = tr(&"HUD_TARGET_PREFIX") % targeting_mode_label(_inspected_targeting_mode)


func _build_sell_focus_ring() -> void:
	_sell_focus_ring = FocusRingFactory.build(_sell_button)


func _update_sell_focus_ring(_arg: Variant = null) -> void:
	if _input_mode_tracker == null:
		return
	_sell_focus_ring.visible = _sell_button.has_focus() and _input_mode_tracker.is_focus_ring_visible()


# ---------------------------------------------------------------------------
# Tower Build Panel (tower.md Visual/Audio Requirements, mission-hud.md Zone E)
# ---------------------------------------------------------------------------

## Sorted by placement_cost (matches Defense Building's/Inventory's own
## established "cheapest/earliest first" list-ordering precedent), with the
## boss towers the player has never built on top — populated once per mount, same as every other Planning Cluster host in this file.
func _build_tower_list() -> void:
	var blueprints: Dictionary = GGameDataRegistry.get_all_tower_blueprints()
	var blueprint_ids: Array = blueprints.keys()
	var is_new: Callable = func(id: StringName) -> bool:
		return (blueprints[id] as TowerBlueprintData).dropped_by != &"" \
				and GAchievements.get_tally(Achievements.TOWER_BUILDS, id) == 0
	blueprint_ids.sort_custom(func(a: StringName, b: StringName) -> bool:
		if is_new.call(a) != is_new.call(b):
			return is_new.call(a)
		return (blueprints[a] as TowerBlueprintData).placement_cost < (blueprints[b] as TowerBlueprintData).placement_cost
	)
	for blueprint_id: StringName in blueprint_ids:
		var data: TowerBlueprintData = blueprints[blueprint_id] as TowerBlueprintData
		if not BossBlueprints.is_owned(data, GAchievements, GMissionSelect):
			continue
		var button := Button.new()
		button.name = "Tower_%s" % String(blueprint_id)
		# Icon-only tile (2026-08-11, replacing the original full-text row) —
		# details (cost/footprint/DPS/perk) move to tooltip_text, shown on
		# hover via Godot's own built-in Control tooltip, rather than always
		# rendering as a wide text row.
		button.custom_minimum_size = TILE_SIZE
		button.tooltip_text = _blueprint_entry_text(data)
		_apply_tile_style(button)
		# A picture of the tower this blueprint places (_tower_icon()).
		var icon: Texture2D = _tower_icon(blueprint_id, data)
		if icon != null:
			button.icon = icon
			button.expand_icon = true
			button.add_theme_constant_override("icon_max_width", int(TILE_SIZE.x - TILE_ICON_MARGIN))
		# Player-reported 2026-08-16: icons were reading off-center inside the
		# tile face. Button's default alignment is LEFT (a leftover from the
		# now-removed text-row layout, see this loop's own icon-only-redesign
		# comment above) -- with an empty button.text, that pushes the icon
		# toward the tile's left edge instead of centering it in the square
		# face. Explicit center alignment on all 3 axes Button exposes.
		button.alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		button.focus_mode = Control.FOCUS_ALL
		button.toggle_mode = true
		button.button_group = _build_button_group
		button.pressed.connect(_on_tower_button_pressed.bind(blueprint_id))
		button.focus_entered.connect(_on_tile_focused.bind(_show_tower_stats.bind(blueprint_id)))
		_tile_marks.set_tile(button, {role = BuildTileBadge.role_of(data), price = "%dg" % data.placement_cost,
				new_tag = tr("BUILD_TILE_NEW") if is_new.call(blueprint_id) else "",
				key = _build_key_text(_build_buttons.size())})
		_build_list.add_child(button)
		_build_buttons[blueprint_id] = button
	_refresh_affordability()


## The key that picks the build tile at `index`, or "" past the last one.
func _build_key_text(index: int) -> String:
	if index >= BUILD_ACTIONS.size():
		return ""
	for event: InputEvent in InputMap.action_get_events(BUILD_ACTIONS[index]):
		if event is InputEventKey:
			return OS.get_keycode_string((event as InputEventKey).physical_keycode)
	return ""


## F1 to F9 pick a tower like a click on its tile. One that costs too much only shows
## its stats, with its price in red.
func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or event.is_echo():
		return
	for index: int in mini(BUILD_ACTIONS.size(), _build_buttons.size()):
		if not event.is_action_pressed(BUILD_ACTIONS[index]):
			continue
		get_viewport().set_input_as_handled()
		var blueprint_id: StringName = _build_buttons.keys()[index]
		var button: Button = _build_buttons[blueprint_id]
		if button.disabled:
			_show_tower_stats(blueprint_id)
		else:
			button.button_pressed = true
			button.pressed.emit()
		return


## Red price = not enough gold. PRE_WAVE also disables tiles, but leaves the price alone.
func _tint_price(button: Button, affordable: bool) -> void:
	_tile_marks.set_price_color(button, TILE_PRICE_COLOR if affordable else TILE_PRICE_SHORT_COLOR)


## Path traps (2026-12-13): one tile per trap kind after the tower tiles, in
## the same button group (arming a trap un-arms a tower and back). The face is
## a small drawn picture of the trap; details are in the tooltip and stats panel.
func _build_trap_tiles() -> void:
	var traps: Dictionary[StringName, TrapResource] = PathTraps.catalog()
	for kind: StringName in traps:
		var res: TrapResource = traps[kind]
		var button := Button.new()
		button.name = "Trap_%s" % String(kind)
		button.custom_minimum_size = TILE_SIZE
		button.tooltip_text = res.summary()
		_apply_tile_style(button)
		button.focus_mode = Control.FOCUS_ALL
		button.toggle_mode = true
		button.button_group = _build_button_group
		_tile_marks.set_tile(button, {trap = res.effect, price = "%dg" % res.cost})
		button.pressed.connect(_on_trap_button_pressed.bind(kind))
		button.focus_entered.connect(_on_tile_focused.bind(_show_trap_stats.bind(kind)))
		_build_list.add_child(button)
		_trap_buttons[kind] = button
	_refresh_affordability()


## A trap tile face per effect: spikes (a plate with three raised spikes),
## tar (a black pool with a bubble) or snare (open toothed jaws).



## Gives a build tile focus (gamepad): `preferred` (a blueprint id or trap kind) when it
## fits the spot and can be bought, else the first tile that does. Traps go on the
## lane, towers beside it.
## Example: cluster.focus_build_list(&"archer", false)
func focus_build_list(preferred: StringName, on_lane: bool) -> void:
	var tiles: Dictionary[StringName, Button] = _trap_buttons if on_lane else _build_buttons
	if tiles.is_empty():
		return
	var target: Button = tiles.get(preferred) as Button
	if target == null or target.disabled:
		target = tiles.values()[0]
		for button: Button in tiles.values():
			if not button.disabled:
				target = button
				break
	target.grab_focus()


## Gives the selected tower's buttons focus, on the harmless one: Target, not Sell.
func focus_tower_actions() -> void:
	if _target_button.visible:
		_target_button.grab_focus()


## A focused tile shows its stats, as the tooltip does for the mouse.
func _on_tile_focused(show_stats: Callable) -> void:
	if _input_mode_tracker != null and _input_mode_tracker.is_focus_ring_visible():
		_hover_cost = -1
		show_stats.call()


## The trap build tile for `kind` (tests), or null.
func get_trap_button(kind: StringName) -> Button:
	return _trap_buttons.get(kind)


func _on_trap_button_pressed(kind: StringName) -> void:
	_preview_blueprint_id = &""
	_hover_cost = -1
	GEventBus.trap_selected.emit(kind)
	_show_trap_stats(kind)


func _show_trap_stats(kind: StringName) -> void:
	var res: TrapResource = PathTraps.catalog().get(kind) as TrapResource
	if res == null:
		return
	_tower_stats_label.text = "\n".join(res.stat_lines())
	_tower_stats_panel.visible = true


## A trap was laid (selection cleared): un-press its tile.
func _on_trap_selected(kind: StringName) -> void:
	if kind != &"":
		return
	for button: Button in _trap_buttons.values():
		button.set_pressed_no_signal(false)


## Near-opaque per-state styleboxes (see TILE_BG_* constants' own doc
## comment) so each tile reads clearly against the busy rock-textured
## mission backdrop instead of blending into it under the default theme.
func _apply_tile_style(button: Button) -> void:
	for state: StringName in [&"normal", &"disabled"]:  # BuildTileMarks draws these faces
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	# hover_pressed too: without it a chosen tile under the cursor takes the theme's padded button
	# skin, which shrinks the tower picture to a speck.
	for state: StringName in [&"hover", &"pressed", &"hover_pressed"]:
		var style := StyleBoxFlat.new()
		match state:
			&"hover":
				style.bg_color = TILE_BG_HOVER
			&"pressed", &"hover_pressed":
				style.bg_color = TILE_BG_PRESSED
				style.border_color = TILE_SELECTED_BORDER
				style.set_border_width_all(2)
				style.set_content_margin_all(0.0)
		style.corner_radius_top_left = 4
		style.corner_radius_top_right = 4
		style.corner_radius_bottom_left = 4
		style.corner_radius_bottom_right = 4
		button.add_theme_stylebox_override(state, style)


## GDD ("archetype icon, estimated DPS, placement cost, footprint size,
## pre-placement perk indicator") — the icon is the tile's face
## (_build_tower_list() above); this text is the tile's tooltip_text
## instead of always-visible row text, per the tile-icon-plus-hover-detail
## redesign (2026-08-11). AURA weapons (Rally Banner) show their buff
## instead of a DPS number, since "8 DPS" would misdescribe a support aura
## that deals no damage.
func _blueprint_entry_text(data: TowerBlueprintData) -> String:
	var footprint: Vector2i = data.foundation.footprint
	var effect_tag: String
	if data.weapon.projectile_type == "AURA":
		effect_tag = data.weapon.aura_summary()
	else:
		effect_tag = "DPS: %.1f" % (data.weapon.weapon_damage * data.weapon.attack_speed)
	var perk_tag: String = " · Perk" if data.foundation.pre_placement_perk != "" else ""
	var rule: String = data.weapon.rule_summary()
	var rule_tag: String = " · " + rule if rule != "" else ""
	return "%s — %s — %dg — %dx%d — %s%s%s" % [data.display_name, BuildTileBadge.role_of(data).capitalize(), data.placement_cost, footprint.x, footprint.y, effect_tag, perk_tag, rule_tag]


## Selecting an entry is the only way to arm the Grid Placement Cursor
## (design/ux/mission-hud.md line 267: "Entry highlights; placement cursor
## activates") — the mission scene (owner of the real TowerSystem) is the
## sole consumer of this signal; this cluster never calls TowerSystem itself.
func _on_tower_button_pressed(blueprint_id: StringName) -> void:
	_preview_blueprint_id = blueprint_id
	_hover_cost = -1
	GEventBus.tower_blueprint_selected.emit(blueprint_id)
	_show_tower_stats(blueprint_id)


## Stats-card range text: "5 cells", or "3-7 cells" for a tower with a blind
## zone (Focus.min_range_cells).
## Example: PlanningCluster.range_text(focus) -> "3-7 cells"
static func range_text(focus: FocusComponent) -> String:
	if focus.whole_map:
		return "whole map"
	if focus.min_range_cells > 0:
		return "%d-%d cells" % [focus.min_range_cells, focus.attack_range_cells]
	return "%d cells" % focus.attack_range_cells


## Player-requested 2026-08-16 ("UI Changes.PNG" blue box): full stat readout
## for the currently-armed blueprint, expanding on _blueprint_entry_text()'s
## tooltip-only summary with every Tower Stats System Phase 1 field (crit,
## armor penetration, element resistance interaction, status proc chance,
## vs-tag bonuses) so the player can actually compare towers before placing.
func _show_tower_stats(blueprint_id: StringName) -> void:
	var blueprints: Dictionary = GGameDataRegistry.get_all_tower_blueprints()
	var data: TowerBlueprintData = blueprints.get(blueprint_id) as TowerBlueprintData
	if data == null:
		_tower_stats_panel.visible = false
		return
	var lines: PackedStringArray = []
	lines.append(data.display_name)
	if _hover_cost != -1 and _hover_cost < data.placement_cost:
		lines.append(tr("HUD_COST_OLD_FOUNDATION") % [_hover_cost, data.placement_cost, data.foundation.footprint.x, data.foundation.footprint.y])
	elif _hover_cost > data.placement_cost:
		lines.append("Cost: %dg (hill, base %dg)   Footprint: %dx%d" % [_hover_cost, data.placement_cost, data.foundation.footprint.x, data.foundation.footprint.y])
	else:
		lines.append("Cost: %dg   Footprint: %dx%d" % [data.placement_cost, data.foundation.footprint.x, data.foundation.footprint.y])
	if data.weapon.projectile_type == "AURA":
		lines.append(data.weapon.aura_summary())
	else:
		lines.append("Damage: %.1f   Speed: %.2f/s" % [data.weapon.weapon_damage, data.weapon.attack_speed])
		lines.append("DPS: %.1f   Range: %s" % [data.weapon.weapon_damage * data.weapon.attack_speed, range_text(data.focus)])
		if data.weapon.element != "":
			lines.append("Element: %s" % data.weapon.element.capitalize())
		if data.weapon.crit_chance > 0.0:
			lines.append("Crit: %d%% chance, %.1fx dmg" % [int(data.weapon.crit_chance * 100.0), data.weapon.crit_multiplier])
		if data.weapon.armor_penetration > 0.0:
			lines.append("Armor Pen: %d%%" % int(data.weapon.armor_penetration * 100.0))
		if data.weapon.aoe_radius_cells > 0:
			lines.append("Splash: %d cells" % data.weapon.aoe_radius_cells)
		if data.focus.min_range_cells > 0:
			lines.append("Blind spot: can't hit within %d cells" % data.focus.min_range_cells)
		if data.weapon.projectile_type == "BALLISTIC":
			lines.append("Lobbed: can't hit flyers")
		if data.weapon.rule_summary() != "":
			lines.append(data.weapon.rule_summary())
		if data.power != null and data.power.effect_type != "":
			var proc_suffix: String = "" if is_equal_approx(data.weapon.status_proc_chance, 1.0) else " (%d%% chance)" % int(data.weapon.status_proc_chance * 100.0)
			lines.append("Effect: %s%s" % [data.power.effect_type.capitalize(), proc_suffix])
			var hint: String = reaction_hint(data.power.effect_type)
			if hint != "":
				lines.append(hint)
	if data.focus != null and data.focus.detection_radius_cells > 0:
		lines.append("Reveals stealthed monsters within %d cells" % data.focus.detection_radius_cells)
	for tag: Variant in data.foundation.bonus_damage_vs_tags:
		var bonus_pct: int = int((data.foundation.bonus_damage_vs_tags[tag] as float - 1.0) * 100.0)
		lines.append("+%d%% dmg vs %s" % [bonus_pct, String(tag).capitalize()])
	if data.foundation.pre_placement_perk != "":
		var perk_registry: TowerPerkRegistry = GGameDataRegistry.get_perk_registry()
		var perk_label: String = perk_registry.get_label(data.foundation.pre_placement_perk) if perk_registry != null else data.foundation.pre_placement_perk.capitalize()
		lines.append("Perk: %s" % perk_label)
	_tower_stats_label.text = "\n".join(lines)
	_tower_stats_panel.visible = true


## Elemental reactions slice 3 (backlog 2026-12-13): the stats-panel line
## naming the reactions a tower's status effect can set off, or "" when it
## has none (only burn, poison and slow react).
## Example: PlanningCluster.reaction_hint("poison") -> "Reacts: + burn = Combust"
static func reaction_hint(effect_type: String) -> String:
	match effect_type:
		"burn":
			return TranslationServer.translate(&"REACTION_HINT_BURN")
		"poison":
			return TranslationServer.translate(&"REACTION_HINT_POISON")
		"slow":
			return TranslationServer.translate(&"REACTION_HINT_SLOW")
	return ""


## See PLACEMENT_PULSE_SCALE's own doc comment. _preview_blueprint_id is the
## blueprint armed at press time (_on_tower_button_pressed) and only clears
## on deselection (_on_tower_placement_preview_updated's sentinel case) — a
## successful placement is the natural conclusion of that same selection
## session, so it's still valid here. Guarded defensively (button lookup can
## simply miss, e.g. if selection was already cleared some other way) rather
## than assumed.
func _on_tower_placed(_payload: TowerPlacedEvent) -> void:
	var button: Button = _build_buttons.get(_preview_blueprint_id)
	if button == null:
		return
	ButtonFeedbackBinder.pop(button, PLACEMENT_PULSE_SCALE, PLACEMENT_PULSE_DURATION)


## Re-checks every row's affordability whenever gold changes (SCOUT/
## INTERMISSION only — this instance doesn't exist during WAVE_ACTIVE).
## GMissionEconomy is called directly here (not derived from resources_
## changed's own payload) since that payload's delta-vs-absolute semantics
## are inconsistent between emitters (TowerSystem's own class doc claims
## "signed deltas," Mission HUD's _on_resources_changed() instead treats it
## as absolute — a pre-existing discrepancy, not something this addition
## should build new behavior on top of). can_afford() is GMissionEconomy's
## own public read API, already called directly by TowerSystem's Gate 2 —
## calling it here too matches this codebase's established precedent of UI
## screens reading their own domain Autoload directly (e.g. Defense Building
## screen's is_tech_unlocked()/can_unlock_tech() calls).
func _on_resources_changed(_gold: int, _source: StringName) -> void:
	_refresh_affordability()
	_refresh_spec_buttons()


func _refresh_affordability() -> void:
	var blueprints: Dictionary = GGameDataRegistry.get_all_tower_blueprints()
	for blueprint_id: StringName in _build_buttons:
		var data: TowerBlueprintData = blueprints[blueprint_id] as TowerBlueprintData
		var affordable: bool = GMissionEconomy.can_afford(data.placement_cost)
		_build_buttons[blueprint_id].disabled = not affordable
		_tint_price(_build_buttons[blueprint_id], affordable)
	var traps: Dictionary[StringName, TrapResource] = PathTraps.catalog()
	for kind: StringName in _trap_buttons:
		var affordable: bool = GMissionEconomy.can_afford(traps[kind].cost)
		_trap_buttons[kind].disabled = not affordable
		_tint_price(_trap_buttons[kind], affordable)


## Grid Placement Cursor (design/ux/interaction-patterns.md) — repositions/
## recolors the single footprint-sized rect to the hovered cell. cell ==
## Vector2i(-1, -1) (no blueprint selected, mirrors set_boss_telegraph_cell's
## identical sentinel convention) hides the cursor entirely.
func _on_tower_placement_preview_updated(cell: Vector2i, footprint: Vector2i, valid: bool,
		world_center: Vector2 = Vector2.INF, covered_cells: Array = [], screen_lift: float = 0.0,
		cost: int = -1) -> void:
	_cover_lift = screen_lift
	_show_cover_cells([] if cell == Vector2i(-1, -1) else covered_cells, footprint)
	if cell == Vector2i(-1, -1):
		_placement_cursor.visible = false
		_placement_preview_icon.visible = false
		_preview_blueprint_id = &""
		_hover_cost = -1
		_tower_stats_panel.visible = false
		return
	_placement_cursor.visible = true
	_placement_cursor.color = Colourblind.pick(PLACEMENT_VALID_COLOR, Colourblind.GOOD) if valid \
			else Colourblind.pick(PLACEMENT_INVALID_COLOR, Colourblind.BAD)
	if valid != _placement_valid:
		_placement_valid = valid
		_placement_cursor.queue_redraw()
	_placement_cursor.size = Vector2(footprint.x, footprint.y) * _screen_cell_size()
	var world_pos: Vector2 = GGrid.cell_to_world(cell) - Vector2(CELL_SIZE_PX, CELL_SIZE_PX) * 0.5
	if world_center != Vector2.INF:
		world_pos = world_center - Vector2(footprint) * CELL_SIZE_PX * 0.5
	world_pos.y -= screen_lift  # drawn on the hilltop the player sees
	_placement_cursor.position = _world_to_screen(world_pos)
	_update_placement_preview_icon()
	# Hill price (spec 2026-11-07-3d-terrain §4.2): the stats panel shows the
	# hovered spot's real cost; only rebuilt when that price changes.
	if cost != _hover_cost and _preview_blueprint_id != &"":
		_hover_cost = cost
		_show_tower_stats(_preview_blueprint_id)


## Tints every covered cell when an off-grid ghost covers more cells than its
## footprint (a grid-aligned ghost covers exactly its footprint: nothing shown).
func _show_cover_cells(covered_cells: Array, footprint: Vector2i) -> void:
	if _cover_cell_host == null:
		return
	for child: Node in _cover_cell_host.get_children():
		_cover_cell_host.remove_child(child)
		child.queue_free()
	if covered_cells.size() <= footprint.x * footprint.y:
		return
	for cell: Vector2i in covered_cells:
		var marker := ColorRect.new()
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		marker.color = PLACEMENT_COVER_COLOR
		marker.size = _screen_cell_size()
		marker.position = _world_to_screen(GGrid.cell_to_world(cell) - Vector2(CELL_SIZE_PX * 0.5, CELL_SIZE_PX * 0.5 + _cover_lift))
		var border := ReferenceRect.new()
		border.editor_only = false
		border.border_color = PLACEMENT_COVER_BORDER
		border.border_width = 1.5
		border.mouse_filter = Control.MOUSE_FILTER_IGNORE
		border.set_anchors_preset(Control.PRESET_FULL_RECT)
		marker.add_child(border)
		_cover_cell_host.add_child(marker)


## Shows the selected blueprint's tower picture (_tower_icon()) over the
## cursor at map scale. A 3D render is sized from its camera frame and placed
## so the tower's base stands on the cursor's centre, where the placed model
## stands; 2D art keeps TowerInstance.configure()'s scale-by-height, centred.
func _update_placement_preview_icon() -> void:
	var blueprints: Dictionary = GGameDataRegistry.get_all_tower_blueprints()
	var data: TowerBlueprintData = blueprints.get(_preview_blueprint_id) as TowerBlueprintData
	if data == null:
		_placement_preview_icon.visible = false
		return
	var texture: Texture2D = _tower_icon(_preview_blueprint_id, data)
	if texture == null:
		_placement_preview_icon.visible = false
		return
	_placement_preview_icon.texture = texture
	var map_scale: float = _screen_cell_size().y / CELL_SIZE_PX
	var cursor_center: Vector2 = _placement_cursor.position + _placement_cursor.size * 0.5
	var view: TowerViewport3D = _tower_views.get(_preview_blueprint_id) as TowerViewport3D
	var icon_size: Vector2
	if view != null:
		icon_size = Vector2.ONE * view.frame_height_px() * map_scale
		cursor_center -= view.ground_offset_px() * map_scale
	else:
		var uniform_scale: float = TowerInstance.TARGET_DISPLAY_HEIGHT / float(texture.get_height()) * map_scale
		icon_size = Vector2(texture.get_width(), texture.get_height()) * uniform_scale
	_placement_preview_icon.size = icon_size
	_placement_preview_icon.position = cursor_center - icon_size * 0.5
	_placement_preview_icon.visible = true


## The picture of the tower a blueprint places. When its pieces are modelled
## (TowerInstance.model_keys(), the same choice the placed tower makes) it is
## a one-off render of that TowerModel3D at the blueprint's Foundation tier,
## painted like the mission scenery (ADR-0043/0045). Otherwise it is the 2D
## per-archetype art. 3D renders are cached per blueprint in _tower_views.
func _tower_icon(blueprint_id: StringName, data: TowerBlueprintData) -> Texture2D:
	var view: TowerViewport3D = _tower_views.get(blueprint_id) as TowerViewport3D
	if view != null:
		return view.get_texture()
	view = TowerViewport3D.for_blueprint(data, TOWER_ICON_RENDER_PX)
	if view == null:
		return TowerInstance.ARCHETYPE_TEXTURES.get(data.foundation.archetype)
	view.name = "TowerIcon_%s" % String(blueprint_id)
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	view.frame_margin = TOWER_ICON_FRAME_MARGIN
	add_child(view)
	view.show_blueprint(data, GTowerSkins.worn(blueprint_id))
	_tower_views[blueprint_id] = view
	return view.get_texture()


## Colourblind colours: a cross where the tower can't go, so it reads by shape too.
func _draw_blocked_cross() -> void:
	if _placement_valid or not Colourblind.enabled():
		return
	var at := Rect2(Vector2.ZERO, _placement_cursor.size).grow(-8.0)
	for back: bool in [true, false]:
		var color: Color = Color(0.1, 0.05, 0.0, 0.8) if back else Colourblind.BAD
		var width: float = 9.0 if back else 5.0
		_placement_cursor.draw_line(at.position, at.end, color, width, true)
		_placement_cursor.draw_line(Vector2(at.end.x, at.position.y), Vector2(at.position.x, at.end.y), color, width, true)
