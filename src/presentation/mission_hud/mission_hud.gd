class_name MissionHud
extends CanvasLayer

## Mission HUD scaffold & HUD-local derived state (Story 001, TR-hud-000, ADR-0031).
##
## GDD source: design/gdd/mission-hud.md — Core Rules Group 1 (Rules 1-4).
## ADR-0002: static CanvasLayer child of the mission scene (scene-instanced, not
## an Autoload). Owns zero gameplay state — every field below is a display-only
## mirror; the authoritative counts/state live in their owning systems (Wave
## Manager, Monster System, Tower System).
##
## "Mounts"/"unmounts" describe internal state, not scene-tree membership —
## _ready()/_exit_tree() fire exactly once per mission (node destroyed only
## when the mission scene unloads).
##
## Story 002+ extend this scaffold (Planning/Combat Cluster children, direct
## Autoload calls, outbound signals) — this story owns only the outer-root
## state fields, their mutation handlers, and the mount/unmount lifecycle.

const BOSS_TIER: int = 2  ## MonsterResource.tier: 0=STANDARD 1=ELITE 2=BOSS

## Player-reported 2026-08-16: the toast log kept growing/repositioning as
## more items were picked up -- ToastHost is anchored with anchor_top ==
## anchor_bottom (both pinned to the screen bottom), so Godot sizes it to fit
## all live children and grows it *upward* from that anchor point with no
## cap. A busy wave with several drops in quick succession made the whole
## log visibly climb up the screen. Fix: bound how many toasts can be alive
## at once -- the oldest is force-dismissed the instant a new one would
## exceed this, so the box never needs to grow past MissionScene.tscn's/
## the_gap.tscn's own fixed ToastHost rect (156 px tall, 480 px wide; fits 5
## single-line toast cards).
const MAX_VISIBLE_TOASTS: int = 5
const TOAST_SECONDS: float = 2.0
## Danger warnings (ambush, hazards, thieves...) ask for a reaction, so they stay up longer.
const TOAST_DANGER_SECONDS: float = 4.0
const TOAST_LEFT: float = 8.0
## While the build palette and tower stats fill the left side, toasts sit beside them.
const TOAST_LEFT_PLANNING: float = 176.0
const BANNER_TOP: float = 8.0
const PlanningClusterScene: PackedScene = preload("res://src/presentation/mission_hud/planning_cluster.tscn")
const BANNER_DURATION_SECONDS: float = 3.0  ## Rule 13's fixed auto-dismiss duration
## Multi-entrance warning (2026-11-04): longer than Rule 13's 3 s because it is
## the one thing a player must read before placing towers on a two-spawn map.
const ENTRANCES_BANNER_SECONDS: float = 6.0

@onready var _planning_cluster_host: Node = $PlanningClusterHost
## Story 008 (ADR-0011): instanced exactly once at this root, shared by every
## focusable control across this epic's Ready/Ultimate/Sell/Retry buttons —
## outlives every Planning Cluster re-instantiation cycle, handed down to
## each fresh instance the same way _boss_telegraph_cell/_last_known_routes are.
@onready var _input_mode_tracker: InputModeTracker = $InputModeTracker
@onready var _combat_cluster: Control = $CombatCluster
@onready var _ultimate_button: Button = $CombatCluster/UltimateButton
var _ultimate_focus_ring: Panel = null
var _ultimate_meter: UltimateMeter = null
## Ultimate (2026-12-23): the whole screen flashes in its colour, then fades.
const ULTIMATE_FLASH_ALPHA: float = 0.42
const ULTIMATE_FLASH_SECONDS: float = 0.4
var _ultimate_flash: ColorRect = null
var _ultimate_flash_tween: Tween = null

# Story 011 (Rule 4 visual half, PC-4, Interactions table): Combat Cluster
# live-data widgets — pure renderers, no mutation logic of their own beyond
# what's noted per-handler below.
@onready var _phase_label: Label = $CombatCluster/Chrome/PhaseLabel
@onready var _wave_label: Label = $CombatCluster/Chrome/WaveLabel
@onready var _phase_timer_label: Label = $CombatCluster/Chrome/PhaseTimerLabel
@onready var _hero_hp_label: Label = $CombatCluster/Chrome/HeroHpLabel
@onready var _breach_counter_label: Label = $CombatCluster/Chrome/BreachCounterLabel
@onready var _gold_label: Label = $CombatCluster/Chrome/GoldRow/GoldLabel
var _gold_counter: GoldCounter
## Player-reported 2026-08-16: replaced the "wood: 5 | stone: 3" text tally
## with "[icon] xN" chips, one per material type, mirroring inventory_
## screen.gd's established icon-with-text-fallback pattern (ItemDefinition
## Resource.icon == null falls back to plain text, same "content can lag
## code" tolerance -- see that file's _apply_slot_visual() doc comment).
##
## Player-requested 2026-08-16 ("UI Changes.PNG" yellow box): pulled out of
## the Chrome VBoxContainer's top-right vertical stack and repositioned as an
## independent CombatCluster child (matching PlanningCluster's own manual-
## position pattern for its Ready/Composition elements) so item drops render
## in their own dedicated screen zone instead of stacking under Gold.
## UX overhaul 2026-10-09: an HFlowContainer in the right side panel, so chips
## wrap onto new lines instead of running off the screen edge.
@onready var _materials_row: HFlowContainer = $CombatCluster/MaterialsRow
@onready var _skill_cooldown_host: HBoxContainer = $CombatCluster/Chrome/SkillCooldownHost
## Player-reported 2026-08-16: replaced the original "Skill N: Ready" /
## "Skill N: 3.2s" text-Label placeholder with real icon buttons matching
## design/ux/interaction-patterns.md Pattern 12 (Skill Cooldown Button) --
## dim + top-to-bottom dark fill + numeric countdown while on cooldown, full
## opacity/no overlay when ready. Built procedurally in _ready() (mirrors
## planning_cluster.gd's _build_tower_list() precedent) rather than hand-
## authored 4x in the .tscn, since the 4 slots are structurally identical.
## Since 2026-12-23 a tile shows its equipped skill's icon with the key that
## casts it in the corner, explains the skill on hover and casts it on a click.
## An empty slot shows only its number, dimmed.
const SKILL_SLOT_COUNT: int = 4
const SKILL_TILE_SIZE: Vector2 = Vector2(26, 34)  ## minimum; the tiles expand to share the card width
const SKILL_READY_COLOR: Color = Color(0.24, 0.30, 0.42, 1.0)
const SKILL_COOLDOWN_FILL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.7)
var _skill_slot_icons: Array[ColorRect] = []
var _skill_slot_fills: Array[ColorRect] = []
var _skill_slot_countdowns: Array[Label] = []
const SKILL_READY_FLASH: Color = Color(1.9, 1.8, 1.3)
const SKILL_REFUSED_FLASH: Color = Color(1.9, 0.5, 0.45)
const SKILL_FLASH_SECONDS: float = 0.3
var _skill_slot_tiles: Array[Panel] = []
var _skill_slot_art: Array[TextureRect] = []
var _skill_slot_drains: Array[Tween] = [null, null, null, null]
@onready var _damage_number_host: Control = $CombatCluster/DamageNumberHost
@onready var _toast_host: VBoxContainer = $CombatCluster/ToastHost

## Side panels (UX overhaul 2026-10-09, player-chosen "side panels, map
## framed between"): opaque chrome strips down the left (tower palette,
## tower stats, toasts, Ultimate) and right (stats, skills, materials, wave
## preview, Ready/Sell) edges. mission_scene.gd fits the map into the space
## between them, so the HUD never covers a cell. The panels stop mouse input,
## so a click on the chrome can never place a tower.
const SIDE_PANEL_WIDTH: float = 160.0
## Peak darkness of the side regions' edge vignette (see _build_side_panels()).
const EDGE_VIGNETTE_ALPHA: float = 0.72

## Right-column layout (2026-10-11 gameplay-graphics pass, docs/images/
## "Gameplay graphics.PNG"): the readouts sat flush against the panel edge in
## one oversized text stack, with materials floating at a fixed y below it.
## They now sit in inset cards inside one flowing column -- a status card
## (phase header, timer, wave, Hero HP + bar, breaches, gold, skills) and a
## titled loot card -- so nothing can overlap however tall either card gets.
## Built in code so both mission scenes get it without scene edits.
const PANEL_INSET: float = 8.0
const CARD_GAP: int = 8
const HEADER_FONT_SIZE: int = 14
const TIMER_FONT_SIZE: int = 24
const BODY_FONT_SIZE: int = 16
const GOLD_FONT_SIZE: int = 20
const GOLD_TEXT_COLOR: Color = Color(1.0, 0.82, 0.42)
const HP_BAR_FILL_COLOR: Color = Color(0.36, 0.72, 0.36)
## At half HP the bar turns amber; when HeroFeedback calls it low, red and pulsing.
const HP_BAR_HURT_COLOR: Color = Color(0.92, 0.66, 0.2)
const HP_BAR_LOW_COLOR: Color = Color(0.9, 0.24, 0.18)
const HP_HURT_FRACTION: float = 0.5
const LOW_TEXT_COLOR: Color = Color(1.0, 0.55, 0.45)
const HP_PULSE_SECONDS: float = 0.45
const CARD_BORDER_COLOR: Color = Color(0.81, 0.66, 0.38, 0.45)  # gold rule (HD-2D skin)
var _hero_hp_bar: ProgressBar = null
var _hero_hp_pulse: Tween = null
var _stance_line: StanceLine = null
var _loot_card: PanelContainer = null
var _loot_title: Label = null
## Height the loot card was last laid out for (see _loot_room()).
var _loot_fitted_room: float = INF

## AC-64: materials_earned is a per-event delta — this is the running total
## this story accumulates and renders.
var _materials_tally: Dictionary[String, int] = {}

@onready var _banner: Control = $Banner
@onready var _banner_label: Label = $Banner/Label
@onready var _banner_timer: Timer = $BannerTimer

## Story 012 (Rules 25-27, ADR-0028): the ONE deliberate direct-Autoload-call
## exception in this file's entire outbound surface (ADR-0020 Criterion B).
## Pragmatic placeholder location, flagged not silently assumed: the GDD's
## own DEFEAT row describes a separate "outcome/Defeat screen" taking over
## from Mission HUD entirely — that screen does not exist anywhere in this
## codebase yet (no story/epic has built it). Housed here instead, gated to
## visible only during DEFEAT via _combat_cluster/_planning_cluster_host
## hiding rather than the whole CanvasLayer, so this button (and nothing
## else Mission HUD owns) can actually be shown/pressed in DEFEAT. Replace
## with the real Outcome Screen once that scene exists.
@onready var _retry_button: Button = $RetryButton
var _retry_focus_ring: Panel = null

## monster.md "Breach — Visual Feedback": STANDARD/ELITE breach flashes only
## the goal-side screen edge red; BOSS breach (tier==2) flashes all four
## edges. "One flash per event, no stacking" — each edge gets its own tween
## so a rapid second breach on the same edge restarts the fade rather than
## layering.
const BREACH_FLASH_COLOR: Color = Color(0.95, 0.06, 0.04, 0.85)  ## at the very edge; edge_glow.gdshader fades it inward
const BREACH_FLASH_IN_DURATION: float = 0.25  ## within the GDD's 0.2-0.3s window
const BREACH_FLASH_FADE_DURATION: float = 0.5
## Reduce Motion: a fainter edge that fades slowly, so the warning stays without the flash.
const BREACH_CALM_ALPHA: float = 0.25
const BREACH_CALM_FADE_SECONDS: float = 1.5
const BREACH_COUNTER_PULSE_SCALE: float = 1.2
const BREACH_COUNTER_PULSE_DURATION: float = 0.3
@onready var _breach_flash_top: ColorRect = $BreachFlashOverlay/TopEdge
@onready var _breach_flash_bottom: ColorRect = $BreachFlashOverlay/BottomEdge
@onready var _breach_flash_left: ColorRect = $BreachFlashOverlay/LeftEdge
@onready var _breach_flash_right: ColorRect = $BreachFlashOverlay/RightEdge
var _breach_flash_tweens: Dictionary[StringName, Tween] = {}
var _breach_counter_pulse_tween: Tween = null
## Computed lazily from GGrid.get_goal_cells() on first breach — the goal
## cell's position doesn't change mid-mission, so this is cached rather than
## recomputed per breach.
var _goal_side_edge: StringName = &""
## The goal cell the last monster got through at.
var _breached_gate: Vector2i = TwoGates.NO_GATE
var _objective_status: MissionObjectives.Status = MissionObjectives.Status.OPEN

## Story 001's Rule 4 fields don't track current phase directly (each handler
## branches on the new_phase argument it receives) — Story 005 needs to know
## the CURRENT phase at the moment tower_destroyed fires (AC-23's own gate),
## not just at a transition, so this field is added here.
var _current_phase: String = ""

## Story 002 (Rules 5-8): current live Planning Cluster instance, or null
## during WAVE_ACTIVE (torn down) and before the first SCOUT mount.
var _planning_cluster: PlanningCluster = null
var _boon_panel: BoonPickPanel = null
var _pad_prompts: PadPrompts = null

var _enemies_alive_display: int = 0
var _breach_count: int = 0
## Top-centre boss bar (boss health bar, 2026-12-21); mirrors _boss_state.
var _boss_health_bar: BossHealthBar = null
var _boss_state: Dictionary = {}  ## {} = null-equivalent; else {entity_id, display_name, current_hp, max_hp}
## Story 006 populates/consumes this — declared and reset here per Rule 4,
## since it must survive every Planning Cluster re-instantiation cycle.
var _boss_telegraph_cell: Vector2i = Vector2i(-1, -1)
## Edge Cases: combat events can still arrive the same frame a terminal
## mission_phase_changed fires, before _exit_tree() actually runs (queue_free()
## is end-of-frame, not instant). Latched on receipt, short-circuits every
## Rule-4 mutation handler for the rest of this instance's life.
var _terminal: bool = false

## Set-effect indicator (2026-10-06): a list under the Hero HP line showing
## active set-effect shields and buffs. Built in code so both mission scenes
## (the_gap.tscn, MissionScene.tscn) get it without editing either scene. It
## polls SetEffectController.get_hud_entries() a few times a second instead of
## listening for a signal, so the controller stays signal-free.
const EFFECT_POLL_SECONDS: float = 0.25
const EFFECT_COLOR_SHIELD: Color = Color(0.55, 0.82, 1.0)
const EFFECT_COLOR_BUFF: Color = Color(1.0, 0.85, 0.45)
var _effect_list: VBoxContainer = null
## Hero water slow indicator (spec 2026-11-07-3d-terrain §4.3), under the HP line.
var _water_debuff_label: Label = null
## Dodge roll (2026-12-23): fills up under the HP bar until the next roll is ready.
const DODGE_READY_COLOR: Color = Color(0.13, 0.4, 0.54)
const DODGE_COOLING_COLOR: Color = Color(0.2, 0.25, 0.3)
const WINDED_COLOR: Color = Color(1.0, 0.55, 0.4)
const SPRINTING_COLOR: Color = Color(0.62, 0.9, 1.0)
var _dodge_bar: ProgressBar = null
var _dodge_tween: Tween = null
## Sprint line (2026-12-24): the key, or what sprinting is doing right now.
var _sprint_label: Label = null
var _winded_tween: Tween = null
const WATER_DEBUFF_COLOR: Color = Color(0.55, 0.78, 1.0)
var _effect_poll: Timer = null
var _effect_signature: String = ""

## Story 003 (Rules 9-11, PC-1): outer-root-owned so it survives every
## Planning Cluster re-instantiation cycle — handed to whichever instance is
## currently live (or the next one spawned, if none is live yet) so
## INTERMISSION's "reappear showing the last-known route" (Rule 11) works
## across cluster boundaries, the same pattern Rule 4's other cached fields
## already use.
var _last_known_routes: Array = []


## The HUD's labels sit on dark cards or carry an outline, so the project theme's 1 px
## text shadow does not show there. Without it a label costs half the draw calls, and
## neighbours can share one (ADR-0050, slice 2).
static func make_theme() -> Theme:
	var hud_theme := Theme.new()
	hud_theme.set_color(&"font_shadow_color", &"Label", Color(0, 0, 0, 0))
	return hud_theme


func _ready() -> void:
	($CombatCluster as Control).theme = make_theme()
	_build_side_panels()
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)
	GEventBus.monster_spawned.connect(_on_monster_spawned)
	GEventBus.monster_died.connect(_on_monster_died)
	GEventBus.monsters_died_batch.connect(_on_monsters_died_batch)
	GEventBus.monster_breached.connect(_on_monster_breached)
	GEventBus.boss_died.connect(_on_boss_died)
	GEventBus.templates_ready.connect(_on_templates_ready)
	# Boot-race fallback (GDD Edge Cases): if templates_ready already fired
	# before this _ready() finished connecting, the ghost-event window would
	# otherwise permanently miss Rule 9's one-shot initial route render.
	if GPathfindingSystem.is_templates_ready():
		_on_templates_ready(0, 0.0)
	GEventBus.tower_destroyed.connect(_on_tower_destroyed)
	GEventBus.hero_class_unlocked.connect(_on_hero_class_unlocked)
	_banner_timer.one_shot = true
	_banner_timer.timeout.connect(_dismiss_banner)
	_banner.visible = false
	GEventBus.wave_preview_available.connect(_on_wave_preview_available)
	GEventBus.wave_completed.connect(_on_wave_completed)
	GEventBus.hero_skill_cooldown_updated.connect(_on_hero_skill_cooldown_updated)
	_ultimate_button.pressed.connect(_on_ultimate_pressed)
	_build_ultimate_meter()
	GEventBus.ultimate_skill_changed.connect(_on_ultimate_skill_changed)
	GEventBus.hero_ultimate_unleashed.connect(_on_hero_ultimate_unleashed)
	GEventBus.hero_ultimate_out_of_reach.connect(_on_hero_ultimate_out_of_reach)
	_build_ultimate_focus_ring()
	_ultimate_button.focus_entered.connect(_update_ultimate_focus_ring)
	_ultimate_button.focus_exited.connect(_update_ultimate_focus_ring)
	_input_mode_tracker.input_mode_changed.connect(_update_ultimate_focus_ring)
	GEventBus.hero_health_changed.connect(_on_hero_health_changed)
	GEventBus.hero_water_debuff_changed.connect(_on_hero_water_debuff_changed)
	GEventBus.hero_rolled.connect(_on_hero_rolled)
	GEventBus.hero_dodged_blow.connect(_on_hero_dodged_blow)
	GEventBus.hero_sprint_changed.connect(_on_hero_sprint_changed)
	GEventBus.hero_winded.connect(_on_hero_winded)
	GEventBus.hero_skill_cooldown_updated.connect(_on_skill_cooldown_display_updated)
	GEventBus.boss_hp_changed.connect(_on_boss_hp_changed)
	GEventBus.monster_damage_number_requested.connect(_on_monster_damage_number_requested)
	GEventBus.monster_ward_broken.connect(_on_monster_ward_broken)
	GEventBus.wave_started.connect(_on_wave_started)
	GEventBus.phase_timer_tick.connect(_on_phase_timer_tick)
	GEventBus.countdown_hold_changed.connect(_on_countdown_hold_changed)
	GEventBus.wave_countdown_warning.connect(_on_wave_countdown_warning)
	GEventBus.materials_earned.connect(_on_materials_earned)
	GEventBus.resources_changed.connect(_on_resources_changed)
	GEventBus.item_added.connect(_on_item_added)
	GEventBus.item_removed.connect(_on_item_removed)
	GEventBus.item_pickup_rejected.connect(_on_item_pickup_rejected)
	GEventBus.skill_unlocked.connect(_on_skill_unlocked)
	GEventBus.supply_cache_dropped.connect(_on_supply_cache_dropped)
	GEventBus.supply_cache_collected.connect(_on_supply_cache_collected)
	GEventBus.hero_bombs_changed.connect(_on_hero_bombs_changed)
	GEventBus.ambush_announced.connect(_on_ambush_announced)
	GEventBus.boulder_announced.connect(_on_boulder_announced)
	GEventBus.lava_vents_warned.connect(_on_lava_vents_warned)
	GEventBus.flood_warned.connect(_on_flood_warned)
	GEventBus.rubble_placed.connect(_on_rubble_placed)
	GEventBus.war_totem_rose.connect(_on_war_totem_rose)
	GEventBus.war_totems_bound.connect(_on_war_totems_bound)
	GEventBus.war_totem_stood_up.connect(_on_war_totem_stood_up)
	GEventBus.captive_taken.connect(_on_captive_taken)
	GEventBus.captive_lost.connect(_on_captive_lost)
	GEventBus.lane_fork_placed.connect(_on_lane_fork_placed)
	GEventBus.swarm_released.connect(_on_swarm_released)
	GEventBus.gate_reached.connect(_on_gate_reached)
	GEventBus.gate_marked.connect(_on_gate_marked)
	GEventBus.mission_objective_changed.connect(_on_mission_objective_changed)
	GEventBus.wave_dare_changed.connect(_on_wave_dare_changed)
	GEventBus.constellation_activated.connect(_on_constellation_activated)
	GEventBus.constellation_deactivated.connect(_on_constellation_deactivated)
	GEventBus.constellation_rune_discovered.connect(_on_constellation_rune_discovered)
	GEventBus.bounty_completed.connect(_on_bounty_completed)
	GEventBus.achievement_medal_won.connect(_on_achievement_medal_won)
	GEventBus.tower_skin_earned.connect(_on_tower_skin_earned)
	GEventBus.gold_stolen.connect(_on_gold_stolen)
	GEventBus.monsters_raised.connect(_on_monsters_raised)
	GEventBus.carrier_dropped.connect(_on_carrier_dropped)
	GEventBus.stolen_gold_recovered.connect(_on_stolen_gold_recovered)
	GEventBus.thief_escaped.connect(_on_thief_escaped)
	GEventBus.golden_monster_spawned.connect(_on_golden_monster_spawned)
	GEventBus.captain_spawned.connect(_on_captain_spawned)
	GEventBus.captain_slain.connect(_on_captain_slain)
	GEventBus.boss_wrath_started.connect(_on_boss_wrath_started)
	GEventBus.boss_wrath_ended.connect(_on_boss_wrath_ended)
	_build_skill_slots()
	GEventBus.active_skill_equipped.connect(_on_active_skill_equipped)
	GEventBus.hero_strong_cast_changed.connect(_on_strong_cast_changed)
	GEventBus.stars_at_stake_changed.connect(_on_stars_at_stake_changed)
	GEventBus.hero_skill_out_of_reach.connect(_on_hero_skill_out_of_reach)
	_retry_button.pressed.connect(_on_retry_pressed)
	_retry_button.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CONFIRM)
	_build_retry_focus_ring()
	_retry_button.focus_entered.connect(_update_retry_focus_ring)
	_retry_button.focus_exited.connect(_update_retry_focus_ring)
	_input_mode_tracker.input_mode_changed.connect(_update_retry_focus_ring)

	# Real bug found and fixed 2026-08-08: HUD is a CanvasLayer, which does
	# NOT inherit visibility from its Node2D parent (GameplayRoot) -- setting
	# GameplayRoot.visible = false (mission_scene.gd, before a mission is
	# launched) does nothing to CombatCluster, a full-rect Control with the
	# Control default mouse_filter (STOP). Left at its default `visible =
	# true`, CombatCluster silently intercepted every click across the whole
	# screen from the moment this scene mounted -- including clicks meant for
	# MissionSelectScreen's mission-list and Launch buttons underneath,
	# rendered earlier in the same tree but with no way to receive input
	# through this always-on full-rect blocker. A real player reaching
	# Mission Select could see the mission list but could never actually
	# select or launch anything. Hidden here (an invisible Control receives
	# no input at all, closing the click-block, not just the visual clutter)
	# and shown again on mission_launched -- the same visible-toggle
	# mechanism this class already uses for DEFEAT/retry (see _combat_
	# cluster.visible at line ~250/314), just applied to the pre-launch state
	# too.
	_combat_cluster.visible = false
	GEventBus.mission_launched.connect(_on_mission_launched_show_combat_cluster)
	_build_water_debuff_label()  # first, so the set-effect list lands directly under HP
	_build_effect_list()
	_build_right_column()
	_build_speed_button()
	_build_wave_switches()
	# Top-centre boss HP bar with phase notches; driven from _boss_state below.
	_boss_health_bar = BossHealthBar.new()
	add_child(_boss_health_bar)
	_boss_health_bar.visibility_changed.connect(_place_banner)
	_style_banner()
	# Center-screen wave/boss ceremony; self-subscribing, see WaveCallout's doc comment.
	add_child(WaveCallout.new())
	# Post-wave tower breakdown (wave-report spec 2026-11-05); self-subscribing like WaveCallout.
	var wave_report := WaveReport.new()
	wave_report.right_column = _combat_cluster.get_node_or_null(^"RightColumn") as Control
	add_child(wave_report)
	# Between-wave boon choice (wave-boons spec 2026-12-07); self-subscribing.
	_boon_panel = BoonPickPanel.new()
	wave_report.boon_panel = _boon_panel
	add_child(_boon_panel)
	_pad_prompts = PadPrompts.new()
	_pad_prompts.boon_panel = _boon_panel
	add_child(_pad_prompts)
	_dare_card = DareCard.new()  # self-subscribing
	add_child(_dare_card)
	_dare_card.visibility_changed.connect(_stack_toasts)
	_dare_card.resized.connect(_stack_toasts)
	# Boons taken so far, as chips in the same spot while no offer is open.
	add_child(ActiveBoonsStrip.new())
	# First-mission coaching card and one-time tips; self-subscribing, once per install.
	var hints := FirstMissionHints.new()
	hints.neighbours = [_boon_panel.get_card_area(), _pad_prompts]
	hints.right_neighbour = wave_report.get_panel()
	add_child(hints)
	# The blueprint a boss gives up when first beaten; self-subscribing.
	add_child(BlueprintReveal.new())
	for child: Node in get_children():
		if child is Control and (child as Control).theme == null:
			(child as Control).theme = make_theme()


func _exit_tree() -> void:
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)
	GEventBus.monster_spawned.disconnect(_on_monster_spawned)
	GEventBus.monster_died.disconnect(_on_monster_died)
	GEventBus.monsters_died_batch.disconnect(_on_monsters_died_batch)
	GEventBus.monster_breached.disconnect(_on_monster_breached)
	GEventBus.boss_died.disconnect(_on_boss_died)
	GEventBus.templates_ready.disconnect(_on_templates_ready)
	GEventBus.tower_destroyed.disconnect(_on_tower_destroyed)
	GEventBus.hero_class_unlocked.disconnect(_on_hero_class_unlocked)
	GEventBus.wave_preview_available.disconnect(_on_wave_preview_available)
	GEventBus.wave_completed.disconnect(_on_wave_completed)
	GEventBus.hero_skill_cooldown_updated.disconnect(_on_hero_skill_cooldown_updated)
	GEventBus.hero_health_changed.disconnect(_on_hero_health_changed)
	GEventBus.hero_water_debuff_changed.disconnect(_on_hero_water_debuff_changed)
	GEventBus.hero_rolled.disconnect(_on_hero_rolled)
	GEventBus.hero_dodged_blow.disconnect(_on_hero_dodged_blow)
	GEventBus.hero_sprint_changed.disconnect(_on_hero_sprint_changed)
	GEventBus.hero_winded.disconnect(_on_hero_winded)
	GEventBus.hero_skill_cooldown_updated.disconnect(_on_skill_cooldown_display_updated)
	GEventBus.active_skill_equipped.disconnect(_on_active_skill_equipped)
	GEventBus.hero_strong_cast_changed.disconnect(_on_strong_cast_changed)
	GEventBus.stars_at_stake_changed.disconnect(_on_stars_at_stake_changed)
	GEventBus.hero_skill_out_of_reach.disconnect(_on_hero_skill_out_of_reach)
	GEventBus.boss_hp_changed.disconnect(_on_boss_hp_changed)
	GEventBus.monster_damage_number_requested.disconnect(_on_monster_damage_number_requested)
	GEventBus.monster_ward_broken.disconnect(_on_monster_ward_broken)
	GEventBus.wave_started.disconnect(_on_wave_started)
	GEventBus.phase_timer_tick.disconnect(_on_phase_timer_tick)
	GEventBus.countdown_hold_changed.disconnect(_on_countdown_hold_changed)
	GEventBus.wave_countdown_warning.disconnect(_on_wave_countdown_warning)
	GEventBus.materials_earned.disconnect(_on_materials_earned)
	GEventBus.resources_changed.disconnect(_on_resources_changed)
	GEventBus.item_added.disconnect(_on_item_added)
	GEventBus.item_removed.disconnect(_on_item_removed)
	GEventBus.item_pickup_rejected.disconnect(_on_item_pickup_rejected)
	GEventBus.skill_unlocked.disconnect(_on_skill_unlocked)
	GEventBus.supply_cache_dropped.disconnect(_on_supply_cache_dropped)
	GEventBus.supply_cache_collected.disconnect(_on_supply_cache_collected)
	GEventBus.hero_bombs_changed.disconnect(_on_hero_bombs_changed)
	GEventBus.ambush_announced.disconnect(_on_ambush_announced)
	GEventBus.boulder_announced.disconnect(_on_boulder_announced)
	GEventBus.lava_vents_warned.disconnect(_on_lava_vents_warned)
	GEventBus.flood_warned.disconnect(_on_flood_warned)
	GEventBus.rubble_placed.disconnect(_on_rubble_placed)
	GEventBus.war_totem_rose.disconnect(_on_war_totem_rose)
	GEventBus.war_totems_bound.disconnect(_on_war_totems_bound)
	GEventBus.war_totem_stood_up.disconnect(_on_war_totem_stood_up)
	GEventBus.captive_taken.disconnect(_on_captive_taken)
	GEventBus.captive_lost.disconnect(_on_captive_lost)
	GEventBus.lane_fork_placed.disconnect(_on_lane_fork_placed)
	if GEventBus.swarm_released.is_connected(_on_swarm_released):
		GEventBus.swarm_released.disconnect(_on_swarm_released)
	GEventBus.gate_reached.disconnect(_on_gate_reached)
	GEventBus.gate_marked.disconnect(_on_gate_marked)
	GEventBus.mission_objective_changed.disconnect(_on_mission_objective_changed)
	GEventBus.wave_dare_changed.disconnect(_on_wave_dare_changed)
	GEventBus.constellation_activated.disconnect(_on_constellation_activated)
	GEventBus.constellation_deactivated.disconnect(_on_constellation_deactivated)
	GEventBus.constellation_rune_discovered.disconnect(_on_constellation_rune_discovered)
	GEventBus.bounty_completed.disconnect(_on_bounty_completed)
	GEventBus.achievement_medal_won.disconnect(_on_achievement_medal_won)
	GEventBus.tower_skin_earned.disconnect(_on_tower_skin_earned)
	if GEventBus.gold_stolen.is_connected(_on_gold_stolen):
		GEventBus.gold_stolen.disconnect(_on_gold_stolen)
	if GEventBus.monsters_raised.is_connected(_on_monsters_raised):
		GEventBus.monsters_raised.disconnect(_on_monsters_raised)
		GEventBus.carrier_dropped.disconnect(_on_carrier_dropped)
		GEventBus.stolen_gold_recovered.disconnect(_on_stolen_gold_recovered)
		GEventBus.thief_escaped.disconnect(_on_thief_escaped)
		GEventBus.golden_monster_spawned.disconnect(_on_golden_monster_spawned)
	if GEventBus.captain_spawned.is_connected(_on_captain_spawned):
		GEventBus.captain_spawned.disconnect(_on_captain_spawned)
		GEventBus.captain_slain.disconnect(_on_captain_slain)
	if GEventBus.boss_wrath_started.is_connected(_on_boss_wrath_started):
		GEventBus.boss_wrath_started.disconnect(_on_boss_wrath_started)
		GEventBus.boss_wrath_ended.disconnect(_on_boss_wrath_ended)
	GEventBus.mission_launched.disconnect(_on_mission_launched_show_combat_cluster)


## AC-13: once per spawn cell, before any tower is placed. Caches the result
## as the "last-known route" (Rule 11) and hands it to the currently-live
## Planning Cluster, if one already exists — see _spawn_planning_cluster()
## for the reverse case (route cached before any cluster exists yet).
func _on_templates_ready(_spawn_count: int, _build_duration_ms: float) -> void:
	_last_known_routes = GPathfindingSystem.get_all_routes()
	if _planning_cluster != null:
		_planning_cluster.render_route(_last_known_routes)
	_announce_entrances()


## Two-spawn maps (MapGenerator spawn_count): warns once at mission start that
## enemies come from more than one entrance. Called from templates_ready and
## again from _enter_scout(), because the HUD's own SCOUT reset can run after
## PathfindingSystem has already emitted templates_ready for the same SCOUT.
func _announce_entrances() -> void:
	if _current_phase != "SCOUT":
		return
	var count: int = GGrid.get_spawn_cells().size()
	if count > 1:
		_show_transient_banner(tr("HUD_ENTRANCES_WARNING") % count, ENTRANCES_BANNER_SECONDS)


func _on_planning_cluster_route_updated(routes: Array) -> void:
	_last_known_routes = routes


## See _ready()'s own comment for the full gap this closes -- CombatCluster
## must become visible (and therefore able to receive input again) once a
## mission genuinely launches, not stay permanently hidden after blocking
## Mission Select's pre-launch clicks.
func _on_mission_launched_show_combat_cluster(_mission_id: String, modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	_combat_cluster.visible = true
	if modifiers.has(NightLights.MODIFIER_ID):
		_show_toast(tr("HUD_TOAST_NIGHT"))
	if modifiers.has(EscortCaravan.MODIFIER_ID):
		_show_toast(tr("HUD_TOAST_ESCORT"))
	if modifiers.has(TwoGates.MODIFIER_ID):
		_show_toast(tr("HUD_TOAST_TWO_GATES"))


## AC-2/AC-3: mount on IDLE->SCOUT (reset + become visible), unmount on entry
## to MISSION_COMPLETE/DEFEAT (become hidden, node persists). AC-6: tower HP
## bars cleared wholesale on every INTERMISSION entry (towers reset to
## max_hp between waves). AC-8/AC-9/AC-10 (Story 002): drives the Planning
## Cluster's re-instantiate/teardown/partial-interactivity lifecycle.
func _on_mission_phase_changed(previous_phase: String, new_phase: String, _timestamp: float) -> void:
	_current_phase = new_phase
	_phase_label.text = tr("HUD_PHASE") % phase_display_name(new_phase)  # AC-63 (PC-4)
	# Story 012 (AC-70) fix: originally gated on previous_phase == "IDLE"
	# specifically — but WaveManager never resets its own _phase back to IDLE
	# before re-emitting mission_launched on a DEFEAT retry (_reset_all_state()
	# resets _wave_index/counters, not _phase itself), so a retry's transition
	# arrives as (previous_phase="DEFEAT", new_phase="SCOUT"). WaveManager's
	# FSM only ever enters SCOUT as a mission-start transition (never
	# mid-mission), so gating on new_phase alone is safe and is what AC-70
	# actually requires ("reacts to it exactly like an initial mission launch").
	_hold_button.disabled = not new_phase in PadBuildCursor.BUILD_PHASES
	match new_phase:
		"SCOUT":
			_enter_scout()
		"MISSION_COMPLETE", "DEFEAT":
			_enter_terminal(new_phase)
		"PRE_WAVE":
			_enter_pre_wave()
		"WAVE_ACTIVE":
			_teardown_planning_cluster()  # AC-9
			_phase_timer_label.text = ""  # the PRE_WAVE countdown is over -- do not leave "0.0s" up
		"INTERMISSION":
			_enter_intermission()


## AC-2/AC-8: reset all Rule-4 state, become visible, (re)spawn Planning Cluster.
func _enter_scout() -> void:
	_reset_local_state()
	visible = true
	_spawn_planning_cluster()
	if GPathfindingSystem.is_templates_ready():
		_announce_entrances()


## AC-3/AC-68: unmount. DEFEAT keeps the CanvasLayer itself visible (only
## _combat_cluster hides) so Retry can be shown/pressed — see _retry_button's
## own doc comment for why it's pragmatically housed here rather than on a
## real (not-yet-built) Outcome/Defeat screen. MISSION_COMPLETE has no Retry
## contract (Rule 25 is DEFEAT-only) — unmounts exactly as before.
func _enter_terminal(new_phase: String) -> void:
	_terminal = true
	_hide_boss_health_bar()
	if new_phase == "DEFEAT":
		_combat_cluster.visible = false
		# The MissionOutcomeScreen owns Retry when a mission scene hosts one.
		_retry_button.visible = get_tree().get_first_node_in_group(MissionOutcomeScreen.GROUP_NAME) == null
	else:
		visible = false


## AC-10: Ready remains active/interactable; Planning Cluster's own method
## handles the rest of the group-level disable.
func _enter_pre_wave() -> void:
	if _planning_cluster != null:
		_planning_cluster.set_pre_wave_interactivity(true)


## AC-6/AC-8/AC-25: banner force-dismissed,
## Planning Cluster re-instantiated fresh.
func _enter_intermission() -> void:
	_dismiss_banner()
	_teardown_planning_cluster()  # defensive — should already be null after WAVE_ACTIVE
	_spawn_planning_cluster()


## AC-8: fresh instance from the PackedScene, added to PlanningClusterHost —
## re-instantiation (not a persisted-and-toggled node) is what guarantees
## _ready() re-fires and EventBus subscriptions genuinely reconnect every
## cycle (live-MCP-verified, GDD Rule 6).
func _spawn_planning_cluster() -> void:
	_planning_cluster = PlanningClusterScene.instantiate()
	_planning_cluster.route_updated.connect(_on_planning_cluster_route_updated)
	_planning_cluster_host.add_child(_planning_cluster)
	_place_toasts(TOAST_LEFT_PLANNING)
	_planning_cluster.set_input_mode_tracker(_input_mode_tracker)  # AC-43
	if not _last_known_routes.is_empty():
		_planning_cluster.render_route(_last_known_routes)  # AC-16: reappear with last-known route
	if _boss_telegraph_cell != Vector2i(-1, -1):
		_planning_cluster.set_boss_telegraph_cell(_boss_telegraph_cell)  # AC-30: hand cached cell to the fresh instance


## AC-9: synchronous remove_child() FIRST (forces immediate _exit_tree(),
## disconnecting subscriptions right away), THEN queue_free() to actually
## free memory. queue_free() alone defers node removal to end-of-idle-frame,
## leaving the outgoing instance's subscriptions live simultaneously with a
## freshly-instantiated replacement's — a real double-connected-handler
## window caught during this ADR's own engine-specialist review.
func _teardown_planning_cluster() -> void:
	if _planning_cluster == null:
		return
	_planning_cluster_host.remove_child(_planning_cluster)
	_planning_cluster.queue_free()
	_planning_cluster = null
	_place_toasts(TOAST_LEFT)


func _reset_local_state() -> void:
	_enemies_alive_display = 0
	_breach_count = 0
	_on_breach_count_changed_display()
	_boss_state.clear()
	_hide_boss_health_bar()
	_boss_telegraph_cell = Vector2i(-1, -1)
	_terminal = false
	_materials_tally.clear()
	_rebuild_materials_row()
	_combat_cluster.visible = true  # AC-68/70: undo DEFEAT's own hide, on this same or a retried mission
	_retry_button.visible = false
	# _last_known_routes is deliberately NOT cleared here: the boot-race
	# fallback (_ready()) can populate it before this mount handler ever
	# runs (both are one-time, at mission-scene-load), and clearing it here
	# would silently discard exactly the data that fallback exists to
	# preserve. It naturally gets fresh data from this mission's own
	# templates_ready regardless.


## AC-4: +1 per spawn. AC-7: BOSS-tier spawn sets _boss_state only if not
## already set — a second concurrent BOSS is a defense-in-depth guard (Wave
## Manager's own content constraints already guarantee at most one BOSS
## exists per mission); logs a warning and discards rather than overwriting.
func _on_monster_spawned(payload: MonsterSpawnedEvent) -> void:
	if _terminal:
		return
	_enemies_alive_display += 1

	var resource: MonsterResource = GGameDataRegistry.get_monster_resource(payload.monster_id)
	if resource == null or resource.tier != BOSS_TIER:
		return

	# AC-31 (Story 006): the WAVE_ACTIVE spawn-confirmation pulse — owned by
	# this outer root since the Planning Cluster (which housed the persistent
	# telegraph marker) no longer exists at this point. Fires only if a
	# telegraph cell is actually cached; clears it immediately after so a
	# second BOSS-tier spawn (defense-in-depth, should not occur) can't
	# re-fire the pulse.
	if _current_phase == "WAVE_ACTIVE" and _boss_telegraph_cell != Vector2i(-1, -1):
		_fire_boss_confirmation_pulse(_boss_telegraph_cell)
		_boss_telegraph_cell = Vector2i(-1, -1)

	if not _boss_state.is_empty():
		push_warning("[MissionHud] Second BOSS-tier monster_spawned (entity_id=%d) received while _boss_state already set (entity_id=%d) — discarded, not overwritten." % [payload.entity_id, _boss_state["entity_id"]])
		return
	_boss_state = {
		"entity_id": payload.entity_id,
		"display_name": resource.display_name,
		"current_hp": payload.hp_max,
		"max_hp": payload.hp_max,
	}
	if _boss_health_bar != null:
		var marks: Array[float] = []
		if resource.phase2_hp_fraction > 0.0:
			marks.append(resource.phase2_hp_fraction)
		_boss_health_bar.show_boss(tr(resource.display_name), payload.hp_max, marks)


## Captains (2026-12-23): a named mini-boss borrows the top boss bar, with one
## notch where its second wind comes. A boss already on the bar keeps it.
func _on_captain_spawned(entity_id: int, name_key: StringName, _affix: StringName, hp_max: float) -> void:
	if _terminal or not _boss_state.is_empty():
		return
	_boss_state = {
		"entity_id": entity_id,
		"display_name": tr(name_key),
		"current_hp": hp_max,
		"max_hp": hp_max,
		"captain": true,
	}
	if _boss_health_bar != null:
		var marks: Array[float] = [MonsterManager.CAPTAIN_SECOND_WIND_FRACTION]
		_boss_health_bar.show_boss(tr(name_key), hp_max, marks)


## Hides the top bar once the captain it tracks has left the lane (killed,
## breached or swept at wave end). Bosses clear through boss_died instead.
func _release_captain_bar(entity_id: int) -> void:
	if _is_tracked_boss(entity_id) and _boss_state.has("captain"):
		_boss_state.clear()
		_hide_boss_health_bar()


func _on_captain_slain(_entity_id: int, name_key: StringName) -> void:
	_show_toast(tr("HUD_TOAST_CAPTAIN_SLAIN") % tr(name_key))


func _on_monster_died(payload: MonsterDiedEvent) -> void:
	if _terminal:
		return
	_release_captain_bar(payload.entity_id)
	_enemies_alive_display = maxi(_enemies_alive_display - 1, 0)


func _on_monsters_died_batch(payloads: Array[MonsterDiedEvent]) -> void:
	if _terminal:
		return
	for payload: MonsterDiedEvent in payloads:
		_release_captain_bar(payload.entity_id)
	_enemies_alive_display = maxi(_enemies_alive_display - payloads.size(), 0)


## AC-5: breach counter never resets mid-mission (only via _reset_local_state()
## at the SCOUT mount). Also decrements the display-only enemy count, tier-agnostic.
func _on_monster_breached(entity_id: int, _monster_id: StringName, tier: int) -> void:
	if _terminal:
		return
	_release_captain_bar(entity_id)
	if entity_id == _golden_id:
		_golden_id = -1
		_show_toast(tr("HUD_TOAST_GOLDEN_ESCAPED"))
	_enemies_alive_display = maxi(_enemies_alive_display - 1, 0)
	_breach_count += 1
	_on_breach_count_changed_display()  # AC-59
	_pulse_breach_counter()
	if tier == BOSS_TIER:
		for edge: StringName in [&"top", &"bottom", &"left", &"right"]:
			_flash_breach_edge(edge)
	else:
		_flash_breach_edge(_get_goal_side_edge())


## AC-7: cleared only if the received entity_id matches the currently-tracked
## boss — a boss_died for a non-matching (or already-null) entity_id is stray
## and discarded, same idempotent spirit as the null-state guard elsewhere.
func _on_boss_died(entity_id: int, _monster_id: StringName, _wave_index: int, _cause: String) -> void:
	if _terminal:
		return
	if _boss_state.is_empty() or _boss_state["entity_id"] != entity_id:
		return
	_boss_state.clear()
	_hide_boss_health_bar()


# ---------------------------------------------------------------------------
# Story 005 (Rules 13-15, PC-3): Deferred Routing Notification Banner, plus
# hero_class_unlocked reusing the same transient-banner mechanism (Rule 4's
# Interactions table).
# ---------------------------------------------------------------------------

## AC-23: gated on the CURRENT phase (not the transition that led here) —
## _current_phase is updated at the top of _on_mission_phase_changed(),
## independently of Story 002's own phase-branch logic.
func _on_tower_destroyed(_tower_id: int, _grid_position: Vector2i, _archetype: String, _footprint: Array, _constellation_eligibility_tag: String) -> void:
	if _current_phase != "WAVE_ACTIVE":
		return
	_show_transient_banner(tr("HUD_PATH_UPDATE_QUEUED"))


func _on_hero_class_unlocked(archetype: StringName, _is_deep: bool) -> void:
	_show_transient_banner("Hero class unlocked: %s" % String(archetype))


## AC-24: Timer.start() restarts the countdown from full duration on every
## call — a second call while the banner is already showing naturally resets
## the timer rather than stacking a second banner, with zero extra bookkeeping.
func _show_transient_banner(text: String, seconds: float = BANNER_DURATION_SECONDS) -> void:
	_banner_label.text = text
	_banner.visible = true
	_banner_timer.start(seconds)


## A dark card behind the text, centred: bare text was unreadable over bright ground.
func _style_banner() -> void:
	_banner_label.add_theme_stylebox_override("normal", _message_box(false))
	_banner_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_banner_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_place_banner()


## The boss bar owns the top of the screen; the banner drops below it (and its
## wrath gauge) while a boss is up.
func _place_banner() -> void:
	_banner.position.y = BossHealthBar.BOTTOM if _boss_health_bar.visible else BANNER_TOP


func _dismiss_banner() -> void:
	_banner.visible = false
	_banner_timer.stop()


# ---------------------------------------------------------------------------
# Story 006 (Rules 11a-11e, PC-5 boss half): Boss-Lane Telegraph.
# ---------------------------------------------------------------------------

## AC-28: outer-root-owned (not Planning-Cluster-owned) — wave_preview_available
## fires synchronously in the same call stack as the phase transition that
## re-instantiates the Planning Cluster (Story 002), so a Planning-Cluster-
## owned subscription could not be guaranteed live before that emission on
## every cycle. Caches the cell, hands it to whichever instance is currently
## live (or the next one spawned, via _spawn_planning_cluster()).
## Story 007's composition display (AC-35/AC-36) shares this same outer-root
## subscription. _current_phase is read here as the mount phase (AC-37) —
## wave_preview_available always fires synchronously immediately after the
## SCOUT/INTERMISSION transition that (re)spawned _planning_cluster (see
## WaveManager._enter_intermission()/mission_launched's SCOUT emit), so
## _current_phase reflects that same mount, never the payload's own shape.
func _on_wave_preview_available(_next_wave_number: int, composition: Array, boss_spawn_cell: Vector2i) -> void:
	_boss_telegraph_cell = boss_spawn_cell  # AC-29/AC-34: sentinel or real cell, always overwrites
	if _planning_cluster != null:
		_planning_cluster.set_boss_telegraph_cell(_boss_telegraph_cell)
		_planning_cluster.render_composition_preview(composition, _current_phase)


## AC-32: unconditional reset regardless of whether AC-31's pulse fired —
## belt-and-suspenders against a missed/late BOSS spawn. Deliberately NOT
## bound to mission_phase_changed -> WAVE_ACTIVE (the GDD's own Rule 11e
## correction: Wave Manager guarantees the BOSS entry is always last in its
## wave, so its monster_spawned always arrives strictly after that phase
## transition — resetting there would always clear the cell before AC-31's
## guard could ever see a non-sentinel value).
func _on_wave_completed(_wave_number: int, _enemies_remaining: int, _was_boss_breached: bool) -> void:
	_boss_telegraph_cell = Vector2i(-1, -1)


func _fire_boss_confirmation_pulse(cell: Vector2i) -> void:
	var world_pos: Vector2 = GGrid.cell_to_world(cell)
	var screen_pos: Vector2 = get_viewport().get_canvas_transform() * world_pos
	var pulse := ColorRect.new()
	pulse.color = Color(0.494, 0.180, 0.722, 0.9)  # Boss Purple (#7E2EB8), art-bible reference
	pulse.size = Vector2(64.0, 64.0)
	pulse.position = screen_pos - pulse.size * 0.5
	_combat_cluster.add_child(pulse)
	var tween: Tween = create_tween()
	tween.tween_property(pulse, "modulate:a", 0.0, 0.6)
	tween.tween_callback(pulse.queue_free)


# ---------------------------------------------------------------------------
# Story 009 (Rules 19-20): Ultimate Button. Lives in CombatCluster — exists
# in all phases (unlike Ready/Sell's Planning-Cluster-gated existence), so
# it's owned by this outer root and its own InputModeTracker connections are
# made once in _ready() (not per-mount, unlike Story 008's hand-off pattern).
# ---------------------------------------------------------------------------

## AC-46/AC-50: filters to skill_slot 4 (Hero.ULTIMATE_SLOT_INDEX) only —
## slots 0-3 are discarded, not routed anywhere in this story. AC-47: setting
## Button.disabled fully blocks input (not just a visual dim).
func _on_hero_skill_cooldown_updated(skill_slot: int, cooldown_remaining: float, cooldown_max: float) -> void:
	if skill_slot != Hero.ULTIMATE_SLOT_INDEX:
		return
	_ultimate_meter.set_cooldown(cooldown_remaining, cooldown_max)
	_refresh_ultimate_button()


## The meter covers the button's own text; the flash sits under every panel.
func _build_ultimate_meter() -> void:
	_ultimate_meter = UltimateMeter.new()
	_ultimate_button.text = ""
	_ultimate_button.add_child(_ultimate_meter)
	_ultimate_flash = ColorRect.new()
	_ultimate_flash.name = "UltimateFlash"
	_ultimate_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ultimate_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ultimate_flash.visible = false
	add_child(_ultimate_flash)
	move_child(_ultimate_flash, 0)
	_on_ultimate_skill_changed(GHeroSkillBuild.get_all_slot_bindings()["U"])


## Hero Skill Build resolved a (new) Ultimate; the hero drops any cooldown with it.
func _on_ultimate_skill_changed(ultimate_id: String) -> void:
	_ultimate_meter.set_ultimate(StringName(ultimate_id))
	var table: UltimateComboTable = GGameDataRegistry.get_ultimate_combo_table()
	_ultimate_button.tooltip_text = tr("HUD_ULTIMATE_LOCKED_HINT")
	if _ultimate_meter.has_ultimate() and table != null:
		_ultimate_button.tooltip_text = table.describe(StringName(ultimate_id))
	_refresh_ultimate_button()


func _refresh_ultimate_button() -> void:
	_ultimate_button.disabled = not _ultimate_meter.has_ultimate() or _ultimate_meter.get_charge() < 1.0


## Reduce Motion: no full-screen flash.
func _on_hero_ultimate_unleashed(ultimate_id: StringName, _world_position: Vector2, _radius: float) -> void:
	if ReduceMotion.enabled():
		return
	if _ultimate_flash_tween != null and _ultimate_flash_tween.is_valid():
		_ultimate_flash_tween.kill()
	_ultimate_flash.color = Color(UltimateMeter.color_for(ultimate_id).lightened(0.5), ULTIMATE_FLASH_ALPHA)
	_ultimate_flash.visible = true
	_ultimate_flash_tween = create_tween()
	_ultimate_flash_tween.tween_property(_ultimate_flash, "color:a", 0.0, ULTIMATE_FLASH_SECONDS).set_ease(Tween.EASE_OUT)
	_ultimate_flash_tween.tween_callback(_ultimate_flash.hide)


func _on_hero_ultimate_out_of_reach() -> void:
	_ultimate_meter.show_note(tr("HUD_ULTIMATE_NO_TARGET"))


## AC-48: synchronous, no payload. AC-49: no local cooldown prediction/reset
## here — the button's own interactable state only ever changes from the next
## real hero_skill_cooldown_updated tick. AC-51: no HUD-side debounce — Hero
## System is solely responsible for rejecting a too-soon second activation.
func _on_ultimate_pressed() -> void:
	GEventBus.hero_ultimate_activated.emit()


func _build_ultimate_focus_ring() -> void:
	_ultimate_focus_ring = FocusRingFactory.build(_ultimate_button)


func _update_ultimate_focus_ring(_arg: Variant = null) -> void:
	_ultimate_focus_ring.visible = _ultimate_button.has_focus() and _input_mode_tracker.is_focus_ring_visible()


# ---------------------------------------------------------------------------
# Story 011 (Rule 4 visual half, PC-4, Interactions table): Combat Cluster
# live-data widgets. Every handler here is a pure renderer — mutation logic
# for _breach_count/_boss_state is Story 001's own. Exact typography/layout is a UX Spec concern —
# these are placeholder Label renderers, matching this epic's established
# convention (ColorRect markers, Label banners) throughout Stories 003-010.
# ---------------------------------------------------------------------------

## AC-57. Code review fix: originally missing the _terminal guard every other
## Rule-4 mutation handler in this file has — without it, Hero HP kept
## updating after DEFEAT/MISSION_COMPLETE, inconsistent with the rest of this
## story's own design intent and the established pattern.
func _on_hero_health_changed(current_health: float, max_health: float) -> void:
	if _terminal:
		return
	_hero_hp_label.text = tr("HUD_HERO_HP") % [roundi(current_health), roundi(max_health)]
	if _hero_hp_bar != null:
		_hero_hp_bar.max_value = maxf(max_health, 1.0)
		_hero_hp_bar.value = current_health
		_show_hero_hp_state(current_health, max_health)


func _show_hero_hp_state(current: float, maximum: float) -> void:
	var low: bool = current < maximum * HeroFeedback.LOW_HP_FRACTION
	var alarm: bool = HeroFeedback.is_low_hp(current, maximum) and not ReduceMotion.enabled()  # not when fallen
	var color: Color = Colourblind.pick(HP_BAR_FILL_COLOR, Colourblind.GOOD)
	if low:
		color = Colourblind.pick(HP_BAR_LOW_COLOR, Colourblind.BAD)
	elif current <= maximum * HP_HURT_FRACTION:
		color = Colourblind.pick(HP_BAR_HURT_COLOR, Colourblind.CAREFUL)
	(_hero_hp_bar.get_theme_stylebox("fill") as StyleBoxTexture).modulate_color = color
	_hero_hp_label.add_theme_color_override("font_color", LOW_TEXT_COLOR if low else ShellChromeStyle.UI_PARCHMENT)
	var pulsing: bool = _hero_hp_pulse != null and _hero_hp_pulse.is_valid()
	if alarm and not pulsing:
		_hero_hp_pulse = create_tween().set_loops()
		_hero_hp_pulse.tween_property(_hero_hp_bar, "modulate", Color(1.5, 1.3, 1.3), HP_PULSE_SECONDS)
		_hero_hp_pulse.tween_property(_hero_hp_bar, "modulate", Color.WHITE, HP_PULSE_SECONDS)
	elif not alarm and pulsing:
		_hero_hp_pulse.kill()
		_hero_hp_bar.modulate = Color.WHITE


## Hidden "Wading" line under the Hero HP line (below the set-effect list,
## which is inserted after it), shown while the hero's water slow is active.
func _build_water_debuff_label() -> void:
	_water_debuff_label = Label.new()
	_water_debuff_label.name = "WaterDebuffLabel"
	_water_debuff_label.text = tr("HUD_HERO_WATER_DEBUFF")
	_water_debuff_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_water_debuff_label.add_theme_font_size_override("font_size", 12)
	_water_debuff_label.add_theme_color_override("font_color", WATER_DEBUFF_COLOR)
	_water_debuff_label.visible = false
	var chrome: Node = _hero_hp_label.get_parent()
	chrome.add_child(_water_debuff_label)
	chrome.move_child(_water_debuff_label, _hero_hp_label.get_index() + 1)


## The dodge bar: names the keys, full when a roll is ready. Sits below the
## HP bar and its status lines.
func _build_dodge_bar() -> void:
	_dodge_bar = ProgressBar.new()
	_dodge_bar.name = "DodgeBar"
	_dodge_bar.show_percentage = false
	_dodge_bar.max_value = 1.0
	_dodge_bar.step = 0.0
	_dodge_bar.custom_minimum_size = Vector2(0, 18)
	_dodge_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dodge_bar.add_theme_stylebox_override("fill", _flat_box(DODGE_READY_COLOR, 2))
	var label := Label.new()
	label.name = "DodgeLabel"
	label.text = tr("HUD_DODGE")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", ShellChromeStyle.UI_PARCHMENT)
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.08, 0.1))
	label.add_theme_constant_override("outline_size", 4)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dodge_bar.add_child(label)
	var chrome: Node = _hero_hp_label.get_parent()
	chrome.add_child(_dodge_bar)
	chrome.move_child(_dodge_bar, _water_debuff_label.get_index() + 1)
	_set_dodge_ready(1.0)


## Shows the share (0..1) of the roll cooldown that has passed.
func _set_dodge_ready(share: float) -> void:
	_dodge_bar.value = share
	(_dodge_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = \
			DODGE_READY_COLOR if share >= 1.0 else DODGE_COOLING_COLOR


func _on_hero_rolled(_direction: Vector2, _duration: float, cooldown: float) -> void:
	_stop_dodge_tween()
	_dodge_tween = create_tween()
	_dodge_tween.tween_method(_set_dodge_ready, 0.0, 1.0, cooldown)


## Dodging a blow makes the next roll ready at once (Hero._on_dodged_blow).
func _on_hero_dodged_blow(_entity_id: int) -> void:
	_stop_dodge_tween()
	_set_dodge_ready(1.0)


func _stop_dodge_tween() -> void:
	if _dodge_tween != null and _dodge_tween.is_valid():
		_dodge_tween.kill()


## The stance line under the dodge bar. While sprinting or winded the sprint line takes its
## place, so nothing below moves.
func _build_sprint_label() -> void:
	_sprint_label = Label.new()
	_sprint_label.name = "SprintLabel"
	_sprint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sprint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sprint_label.add_theme_font_size_override("font_size", 12)
	var chrome: Node = _dodge_bar.get_parent()
	chrome.add_child(_sprint_label)
	chrome.move_child(_sprint_label, _dodge_bar.get_index() + 1)
	_stance_line = StanceLine.new()  # self-subscribing
	chrome.add_child(_stance_line)
	chrome.move_child(_stance_line, _sprint_label.get_index() + 1)
	_hide_sprint_line()


func _show_sprint_line(text_key: StringName, color: Color) -> void:
	_sprint_label.text = tr(text_key)
	_sprint_label.add_theme_color_override("font_color", color)
	_sprint_label.visible = true
	_stance_line.visible = false


func _hide_sprint_line() -> void:
	_sprint_label.visible = false
	_stance_line.visible = true


## A winded line stays up until its time is over: the sprint that just broke
## reports its end right after hero_winded.
func _on_hero_sprint_changed(active: bool) -> void:
	if active:
		_stop_winded_tween()
		_show_sprint_line(&"HUD_SPRINTING", SPRINTING_COLOR)
	elif _winded_tween == null or not _winded_tween.is_valid():
		_hide_sprint_line()


func _on_hero_winded(seconds: float) -> void:
	_stop_winded_tween()
	_show_sprint_line(&"HUD_WINDED", WINDED_COLOR)
	_winded_tween = create_tween()
	_winded_tween.tween_interval(seconds)
	_winded_tween.tween_callback(_hide_sprint_line)


func _stop_winded_tween() -> void:
	if _winded_tween != null and _winded_tween.is_valid():
		_winded_tween.kill()


func _on_hero_water_debuff_changed(active: bool) -> void:
	if _water_debuff_label != null:
		_water_debuff_label.visible = active and not _terminal


## Places the effect list directly under the Hero HP line and starts polling.
func _build_effect_list() -> void:
	_effect_list = VBoxContainer.new()
	_effect_list.name = "SetEffectList"
	_effect_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_effect_list.add_theme_constant_override("separation", 0)
	_effect_list.visible = false
	var chrome: Node = _hero_hp_label.get_parent()
	chrome.add_child(_effect_list)
	chrome.move_child(_effect_list, _hero_hp_label.get_index() + 1)
	_effect_poll = Timer.new()
	_effect_poll.name = "SetEffectPoll"
	_effect_poll.wait_time = EFFECT_POLL_SECONDS
	_effect_poll.timeout.connect(_refresh_effect_list)
	add_child(_effect_poll)
	_effect_poll.start()


## One HUD line for a SetEffectController.get_hud_entries() entry.
## Example: {name "Iron Hide", kind "shield", amount 76, remaining 3.2} -> "Iron Hide: shield 76 (4s)"
static func format_effect_entry(entry: Dictionary) -> String:
	var seconds: int = ceili(float(entry.get(&"remaining", -1.0)))
	var effect_name: String = String(entry.get(&"name", ""))
	match String(entry.get(&"kind", "")):
		"shield":
			return TranslationServer.translate("HUD_EFFECT_SHIELD") % [effect_name, int(entry[&"amount"]), seconds]
		"stacks":
			return TranslationServer.translate("HUD_EFFECT_STACKS") % [effect_name, int(entry[&"stacks"]), seconds]
		"timed":
			return TranslationServer.translate("HUD_EFFECT_TIMED") % [effect_name, seconds]
	return TranslationServer.translate("HUD_EFFECT_STATE") % effect_name


## Rebuilds the list only when its text changes (most polls change nothing).
func _refresh_effect_list() -> void:
	var entries: Array[Dictionary] = []
	var controller: Node = get_tree().get_first_node_in_group(SetEffectController.GROUP_NAME)
	if controller != null and not _terminal:
		entries = (controller as SetEffectController).get_hud_entries()
	var lines: Array[String] = []
	for entry: Dictionary in entries:
		lines.append(format_effect_entry(entry))
	var signature: String = "
".join(lines)
	if signature == _effect_signature:
		return
	_effect_signature = signature
	for child: Node in _effect_list.get_children():
		_effect_list.remove_child(child)
		child.queue_free()
	for i: int in entries.size():
		var label := Label.new()
		label.text = lines[i]
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", 12)
		label.add_theme_color_override("font_color",
				EFFECT_COLOR_SHIELD if String(entries[i][&"kind"]) == "shield" else EFFECT_COLOR_BUFF)
		_effect_list.add_child(label)
	_effect_list.visible = not entries.is_empty()


## Builds the 4 skill-slot icon tiles (Pattern 12): a base ColorRect face
## (icon placeholder, see the field doc comment above for why), a numbered
## Label on top of it, a CooldownFill ColorRect anchored to grow top-to-
## bottom, and a CountdownLabel for the numeric seconds-remaining readout.
## Layer order (draw order = child order): Icon, SlotLabel, CooldownFill,
## CountdownLabel — the fill and countdown must render above the slot
## number so the cooldown state is always the top-most read.
func _build_skill_slots() -> void:
	for slot: int in range(SKILL_SLOT_COUNT):
		var tile := Panel.new()
		tile.name = "Slot%d" % slot
		tile.custom_minimum_size = SKILL_TILE_SIZE
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL  # 4 equal tiles across the card
		var frame: StyleBoxFlat = _flat_box(Color(0, 0, 0, 0), ShellChromeStyle.CHAMFER_PX)
		frame.set_border_width_all(1)
		frame.border_color = Color(ShellChromeStyle.UI_ACCENT, 0.55)
		tile.add_theme_stylebox_override("panel", frame)
		tile.clip_contents = true
		_skill_cooldown_host.add_child(tile)
		tile.gui_input.connect(_on_skill_tile_input.bind(slot))
		_skill_slot_tiles.append(tile)

		var icon := ColorRect.new()
		icon.name = "Icon"
		icon.color = SKILL_READY_COLOR
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 1)
		tile.add_child(icon)
		_skill_slot_icons.append(icon)

		var art := TextureRect.new()
		art.name = "SkillArt"
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 2)
		icon.add_child(art)  # dims with the tile face while cooling down
		_skill_slot_art.append(art)

		var slot_label := Label.new()
		slot_label.name = "SlotLabel"
		slot_label.text = str(slot + 1)
		slot_label.add_theme_font_size_override("font_size", BODY_FONT_SIZE)
		slot_label.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08))
		slot_label.add_theme_constant_override("outline_size", 5)
		slot_label.add_theme_color_override("font_color", ShellChromeStyle.UI_PARCHMENT)
		slot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		slot_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		slot_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tile.add_child(slot_label)

		# Grows from the top (anchor_top pinned at 0) down to anchor_bottom ==
		# cooldown_remaining / cooldown_max — Pattern 12's "top to bottom" fill.
		var fill := ColorRect.new()
		fill.name = "CooldownFill"
		fill.color = SKILL_COOLDOWN_FILL_COLOR
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fill.anchor_left = 0.0
		fill.anchor_right = 1.0
		fill.anchor_top = 0.0
		fill.anchor_bottom = 0.0
		fill.visible = false
		tile.add_child(fill)
		_skill_slot_fills.append(fill)

		var countdown := Label.new()
		countdown.name = "CountdownLabel"
		countdown.add_theme_font_size_override("font_size", 12)
		countdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		countdown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		countdown.mouse_filter = Control.MOUSE_FILTER_IGNORE
		countdown.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		countdown.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08))
		countdown.add_theme_constant_override("outline_size", 4)
		tile.add_child(countdown)
		_skill_slot_countdowns.append(countdown)
		_on_active_skill_equipped(slot, GHeroSkillBuild.get_active_slots()[slot])


## Shows the skill now in `slot` ("" = empty) on its tile.
func _on_active_skill_equipped(slot: int, skill_id: String) -> void:
	var skill: SkillDefinitionResource = GGameDataRegistry.get_skill_definition(StringName(skill_id)) if skill_id != "" else null
	_skill_slot_art[slot].texture = skill.icon if skill != null else null
	_skill_slot_tiles[slot].tooltip_text = SkillEffectText.describe_skill(skill, GHeroSkillBuild.get_effect(skill.skill_id)) if skill != null else tr("HUD_SKILL_EMPTY_HINT")
	var number: Label = _skill_slot_tiles[slot].get_node(^"SlotLabel") as Label
	number.modulate.a = 1.0 if skill != null else 0.4
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if skill != null else HORIZONTAL_ALIGNMENT_CENTER
	number.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM if skill != null else VERTICAL_ALIGNMENT_CENTER
	number.add_theme_font_size_override("font_size", 12 if skill != null else BODY_FONT_SIZE)


func _on_skill_tile_input(event: InputEvent, slot: int) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		GEventBus.hero_skill_cast_requested.emit(slot)


## Nothing in reach: the tile blinks red, the skill stays ready.
func _on_hero_skill_out_of_reach(slot: int) -> void:
	_flash_skill_tile(slot, SKILL_REFUSED_FLASH)


## The tile of the skill just cast dips like a pressed button, whichever key cast it.
func _press_skill_tile(slot: int) -> void:
	if ReduceMotion.enabled():
		return
	var tile: Panel = _skill_slot_tiles[slot]
	tile.pivot_offset = tile.size * 0.5
	tile.scale = Vector2.ONE * SKILL_PRESS_SCALE
	create_tween().tween_property(tile, "scale", Vector2.ONE, SKILL_FLASH_SECONDS).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Ruthless: the number on the tile turns gold while its next cast is the strong one.
func _on_strong_cast_changed(skill_id: StringName, ready: bool) -> void:
	var slot: int = GHeroSkillBuild.get_active_slots().find(String(skill_id))
	if slot == -1:
		return
	var number: Label = _skill_slot_tiles[slot].get_node(^"SlotLabel") as Label
	number.text = "%d!" % (slot + 1) if ready else str(slot + 1)
	number.add_theme_color_override("font_color", StanceLine.PIP_READY_COLOR if ready else ShellChromeStyle.UI_PARCHMENT)


func _on_stars_at_stake_changed(stars: int) -> void:
	_show_toast(tr("HUD_TOAST_STAR_LOST_ONE") if stars == 1 else tr("HUD_TOAST_STAR_LOST") % stars, true)


func _flash_skill_tile(slot: int, color: Color) -> void:
	var tile: Panel = _skill_slot_tiles[slot]
	tile.modulate = color
	create_tween().tween_property(tile, "modulate", Color.WHITE, SKILL_FLASH_SECONDS)


## AC-58: slots 0-3 only — slot 4 (Ultimate) is Story 009's own handler,
## connected separately to the same signal (two independent connections to
## the same EventBus signal, matching this file's established multi-consumer
## pattern rather than merging unrelated concerns into one function).
##
## Player-reported 2026-08-16: replaced the "Skill N: Ready"/"Skill N: 3.2s"
## text readout with Pattern 12's real states — 50% icon opacity + a dark
## fill draining top-to-bottom + numeric countdown while on cooldown; full
## opacity, no fill, no countdown when ready.
func _on_skill_cooldown_display_updated(skill_slot: int, cooldown_remaining: float, cooldown_max: float) -> void:
	if skill_slot == Hero.ULTIMATE_SLOT_INDEX or skill_slot < 0 or skill_slot >= _skill_slot_icons.size():
		return
	var icon: ColorRect = _skill_slot_icons[skill_slot]
	var fill: ColorRect = _skill_slot_fills[skill_slot]
	var countdown: Label = _skill_slot_countdowns[skill_slot]
	var on_cooldown: bool = cooldown_remaining > 0.0
	if _skill_slot_drains[skill_slot] != null:
		_skill_slot_drains[skill_slot].kill()
		_skill_slot_drains[skill_slot] = null
	if on_cooldown and not fill.visible:
		_press_skill_tile(skill_slot)
	if fill.visible and not on_cooldown:
		_flash_skill_tile(skill_slot, SKILL_READY_FLASH)
	icon.modulate.a = 0.5 if on_cooldown else 1.0
	fill.visible = on_cooldown
	# The countdown replaces the slot number while cooling down -- both centred
	# in one small tile, they overprinted each other.
	var slot_label: Label = icon.get_parent().get_node_or_null(^"SlotLabel") as Label
	if slot_label != null:
		slot_label.visible = not on_cooldown
	if on_cooldown:
		var fraction: float = clampf(cooldown_remaining / cooldown_max, 0.0, 1.0) if cooldown_max > 0.0 else 0.0
		fill.anchor_bottom = fraction
		# The hero reports once a second; the fill drains smoothly in between.
		if cooldown_max > 0.0:
			_skill_slot_drains[skill_slot] = create_tween()
			_skill_slot_drains[skill_slot].tween_property(fill, "anchor_bottom", 0.0, cooldown_remaining)
		countdown.text = "%ds" % ceili(cooldown_remaining)
	else:
		fill.anchor_bottom = 0.0
		countdown.text = ""


func _hide_boss_health_bar() -> void:
	if _boss_health_bar != null:
		_boss_health_bar.hide_bar()


## AC-60 (update half)/AC-66: a boss_hp_changed for a non-matching or already-
## cleared _boss_state (entity_id mismatch, or empty) is discarded silently —
## same idempotent-guard spirit as _on_boss_died()'s own matching check.
## Code review fix: originally missing the _terminal guard (see
## _on_hero_health_changed()'s identical fix note).
func _on_boss_hp_changed(entity_id: int, current_hp: float, max_hp: float) -> void:
	if _terminal:
		return
	if _boss_state.is_empty() or _boss_state["entity_id"] != entity_id:
		return
	_boss_state["current_hp"] = current_hp
	_boss_state["max_hp"] = max_hp
	if _boss_health_bar != null:
		_boss_health_bar.set_hp(current_hp, max_hp)


## AC-59.
func _on_breach_count_changed_display() -> void:
	_breach_counter_label.text = tr("HUD_BREACHES") % _breach_count
	_breach_counter_label.add_theme_color_override("font_color",
			LOW_TEXT_COLOR if _breach_count > 0 else ShellChromeStyle.UI_PARCHMENT)


## monster.md "Breach counter pulses (scale pop 1.2x, 0.3s)". Restarts on
## every breach rather than stacking — matches the "no stacking" flash rule.
## Reduce Motion: no pop; the red number says it.
func _pulse_breach_counter() -> void:
	if ReduceMotion.enabled():
		return
	if _breach_counter_pulse_tween != null and _breach_counter_pulse_tween.is_valid():
		_breach_counter_pulse_tween.kill()
	_breach_counter_label.pivot_offset = _breach_counter_label.size * 0.5
	_breach_counter_label.scale = Vector2.ONE
	_breach_counter_pulse_tween = create_tween()
	_breach_counter_pulse_tween.tween_property(_breach_counter_label, "scale",
			Vector2.ONE * BREACH_COUNTER_PULSE_SCALE, BREACH_COUNTER_PULSE_DURATION * 0.5)
	_breach_counter_pulse_tween.tween_property(_breach_counter_label, "scale",
			Vector2.ONE, BREACH_COUNTER_PULSE_DURATION * 0.5)


## Determines which single screen edge is "goal-side" from GGrid's goal
## cell(s), relative to grid center — cached until a monster gets through at a
## goal cell (_on_gate_reached), which matters with two gates. Falls back to &"bottom" (this project's
## path generally runs top-to-bottom) if no goal cell is registered yet.
func _get_goal_side_edge() -> StringName:
	if _goal_side_edge != &"":
		return _goal_side_edge
	var goal_cells: Array[Vector2i] = GGrid.get_goal_cells()
	if goal_cells.is_empty():
		return &"bottom"
	var cols: int = GGrid.get_grid_cols()
	var rows: int = GGrid.get_grid_rows()
	var goal: Vector2i = _breached_gate if goal_cells.has(_breached_gate) else goal_cells[0]
	var dx: float = goal.x - (cols - 1) * 0.5
	var dy: float = goal.y - (rows - 1) * 0.5
	# Normalize by axis extent so a wide-but-shallow grid doesn't always
	# resolve to a left/right edge (or vice versa for a tall-but-narrow one).
	var norm_x: float = dx / maxf(float(cols) * 0.5, 1.0)
	var norm_y: float = dy / maxf(float(rows) * 0.5, 1.0)
	if absf(norm_x) >= absf(norm_y):
		_goal_side_edge = &"right" if norm_x > 0.0 else &"left"
	else:
		_goal_side_edge = &"bottom" if norm_y > 0.0 else &"top"
	return _goal_side_edge


## Flashes a single screen edge red then fades it out. "One flash per event,
## no stacking" — killing any in-flight tween for this edge and resetting
## alpha to full before restarting satisfies that without a queue.
func _flash_breach_edge(edge: StringName) -> void:
	var rect: ColorRect = _breach_flash_rect_for(edge)
	if rect == null:
		return
	if _breach_flash_tweens.has(edge):
		var existing: Tween = _breach_flash_tweens[edge]
		if existing.is_valid():
			existing.kill()
	var calm: bool = ReduceMotion.enabled()
	rect.color = Color(BREACH_FLASH_COLOR, BREACH_CALM_ALPHA) if calm else BREACH_FLASH_COLOR
	var tween: Tween = create_tween()
	tween.tween_interval(BREACH_FLASH_IN_DURATION)
	tween.tween_property(rect, "color:a", 0.0, BREACH_CALM_FADE_SECONDS if calm else BREACH_FLASH_FADE_DURATION)
	_breach_flash_tweens[edge] = tween


func _breach_flash_rect_for(edge: StringName) -> ColorRect:
	match edge:
		&"top":
			return _breach_flash_top
		&"bottom":
			return _breach_flash_bottom
		&"left":
			return _breach_flash_left
		&"right":
			return _breach_flash_right
	return null


## AC-62: floating damage number, spawned as a transient Label by
## DamageNumberPop (pop-and-bounce, frees itself).
##
## RESOLVED 2026-08-16 (player-reported: numbers were popping up top-right
## near the boss bar instead of on the monster): the KNOWN GAP this handler
## used to document is closed by monster_damage_number_requested, a new
## EventBus signal emitted by Monster System's _pass1_damage() — the one
## place entity_id resolves to a live entity with a real global_position (see
## that signal's own doc comment for why DamageStatus, monster_damage_taken's
## emitter, could never have supplied one). world_position is converted to
## screen space via the same canvas-transform pattern PlanningCluster's
## _world_to_screen() already established for this HUD's other world-anchored
## overlays (route lines, blocked-cell markers, boss telegraph).
func _on_monster_damage_number_requested(hit: DamageNumberEvent) -> void:
	if _terminal:
		return
	var screen_pos: Vector2 = get_viewport().get_canvas_transform() * hit.world_position
	DamageNumberPop.show_hit(_damage_number_host, screen_pos, hit)


## Warded (Runeling): the rune ward swallowed a hit, so an amber "Warded!"
## pops where the damage number would have been.
func _on_monster_ward_broken(_entity_id: int, world_position: Vector2, _remaining: int) -> void:
	if _terminal:
		return
	var screen_pos: Vector2 = get_viewport().get_canvas_transform() * world_position
	DamageNumberPop.spawn_text(_damage_number_host, screen_pos, tr("HUD_WARD_BLOCKED"), MonsterInstance.WARD_COLOR)


## AC-63 (PC-4, wave half).
func _on_wave_started(wave_number: int, total_waves: int, _wave_difficulty: float) -> void:
	if total_waves <= 0:  # Endless mode has no last wave
		_wave_label.text = tr("HUD_WAVE_ENDLESS") % wave_number
	else:
		_wave_label.text = tr("HUD_WAVE_PROGRESS") % [wave_number, total_waves]


## AC-63 (PC-4, timer half). Just the seconds: the phase name sits directly
## above it in PhaseLabel (2026-10-11 layout pass).
## PRE_WAVE keeps the "Wave in" wording that _on_wave_countdown_warning() opens with;
## the first tick used to overwrite it after under a second.
func _on_phase_timer_tick(phase: String, seconds_remaining: float) -> void:
	if phase == "PRE_WAVE":
		_on_wave_countdown_warning(ceili(seconds_remaining))
		return
	_phase_timer_label.text = tr("HUD_PHASE_TIMER") % seconds_remaining


## Player-facing name for a WaveManager phase id (2026-10-04 smoke check: the
## HUD showed raw ids like "PRE_WAVE: 0.0s"). Unknown ids fall back to a
## capitalized form rather than a missing-key string.
static func phase_display_name(phase: String) -> String:
	var key: String = "HUD_PHASE_NAME_" + phase
	var translated: String = TranslationServer.translate(key)
	return phase.capitalize() if translated == key else translated


## AC-63 (PC-4, countdown-warning half) — distinct payload shape from
## phase_timer_tick (int seconds, no phase name), same display target.
func _on_wave_countdown_warning(seconds_remaining: int) -> void:
	_phase_timer_label.text = tr("HUD_WAVE_INCOMING") % seconds_remaining


## AC-64 (materials half): accumulates the running per-mission tally —
## materials_earned is a delta per its own EventBus doc comment. Code review
## fix: originally missing the _terminal guard (see _on_hero_health_changed()'s
## identical fix note).
func _on_materials_earned(material_type: String, quantity: int, _source: String) -> void:
	if _terminal:
		return
	_materials_tally[material_type] = _materials_tally.get(material_type, 0) + quantity
	_rebuild_materials_row()


## Rebuilds the whole chip row from _materials_tally on every change -- the
## tally is at most a handful of distinct material types per mission, so a
## full clear-and-rebuild (matching this file's own established
## render_composition_preview()-class precedent elsewhere) costs nothing
## real and keeps this immune to the same stale-child-state bug class
## PlanningCluster's render_route() doc comment documents for the
## equivalent partial-update alternative.
##
## 2026-10-25 AAA UI pass: the panels are no longer opaque full-height slabs.
## The HD-2D scenery already extends Hd2dScenery.MARGIN_CELLS past the grid
## (wider than SIDE_PANEL_WIDTH on screen), so the regions now show that world
## under a soft edge vignette and the cards float on top of it. The grid itself
## is still framed between the regions, so no HUD element covers a cell, and
## the regions still swallow clicks so off-grid input behaves exactly as before.
func _build_side_panels() -> void:
	for side: int in [SIDE_LEFT, SIDE_RIGHT]:
		var panel := Panel.new()
		panel.name = "LeftSidePanel" if side == SIDE_LEFT else "RightSidePanel"
		panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		panel.mouse_filter = Control.MOUSE_FILTER_STOP
		panel.anchor_left = 0.0 if side == SIDE_LEFT else 1.0
		panel.anchor_right = panel.anchor_left
		panel.anchor_bottom = 1.0
		panel.offset_left = 0.0 if side == SIDE_LEFT else -SIDE_PANEL_WIDTH
		panel.offset_right = SIDE_PANEL_WIDTH if side == SIDE_LEFT else 0.0
		var vignette := TextureRect.new()
		vignette.name = "EdgeVignette"
		vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		vignette.stretch_mode = TextureRect.STRETCH_SCALE
		vignette.texture = _edge_vignette_texture(side == SIDE_LEFT)
		panel.add_child(vignette)
		add_child(panel)
		move_child(panel, 0)


## Darkest at the screen edge, clear where the grid begins: frames the play
## area and keeps card edges legible without hiding the scenery underneath.
static func _edge_vignette_texture(dark_on_left: bool) -> GradientTexture2D:
	var gradient := Gradient.new()
	var edge := Color(0.02, 0.03, 0.06, EDGE_VIGNETTE_ALPHA)
	var mid := Color(edge, EDGE_VIGNETTE_ALPHA * 0.55)
	var clear := Color(edge, 0.0)
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([edge, mid, clear] if dark_on_left else [clear, mid, edge])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 64
	texture.height = 1
	return texture


## Moves Chrome and MaterialsRow into inset cards in one right-hand column and
## restyles the readouts (see PANEL_INSET's doc comment). Every @onready
## reference was resolved before this runs, so reparenting keeps them valid.
func _build_right_column() -> void:
	var chrome: VBoxContainer = _phase_label.get_parent() as VBoxContainer
	var column := VBoxContainer.new()
	column.name = "RightColumn"
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.anchor_left = 1.0
	column.anchor_right = 1.0
	column.offset_left = -SIDE_PANEL_WIDTH + PANEL_INSET
	column.offset_right = -PANEL_INSET
	column.offset_top = PANEL_INSET
	column.add_theme_constant_override("separation", CARD_GAP)
	_combat_cluster.add_child(column)
	_combat_cluster.move_child(column, chrome.get_index())

	var status_card: PanelContainer = make_card("StatusCard")
	column.add_child(status_card)
	chrome.reparent(status_card, false)
	chrome.add_theme_constant_override("separation", 4)

	_loot_card = make_card("LootCard")
	column.add_child(_loot_card)
	var loot_body := VBoxContainer.new()
	loot_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	loot_body.add_theme_constant_override("separation", 6)
	_loot_card.add_child(loot_body)
	_loot_title = make_section_title(tr("HUD_SECTION_LOOT"))
	loot_body.add_child(_loot_title)
	_materials_row.reparent(loot_body, false)
	_materials_row.add_theme_constant_override("h_separation", 8)
	_loot_card.visible = not _materials_tally.is_empty()

	_style_label(_phase_label, HEADER_FONT_SIZE, ShellChromeStyle.UI_ACCENT)
	_phase_label.uppercase = true
	_style_label(_phase_timer_label, TIMER_FONT_SIZE, ShellChromeStyle.UI_PARCHMENT)
	_style_label(_wave_label, BODY_FONT_SIZE, ShellChromeStyle.UI_PARCHMENT)
	_style_label(_hero_hp_label, BODY_FONT_SIZE, ShellChromeStyle.UI_PARCHMENT)
	_style_label(_breach_counter_label, BODY_FONT_SIZE, ShellChromeStyle.UI_PARCHMENT)
	_style_label(_gold_label, GOLD_FONT_SIZE, GOLD_TEXT_COLOR)
	_gold_label.clip_text = false  # a clipping Label has no minimum width, so the HBox collapsed it to nothing
	var gold_icon: TextureRect = _gold_label.get_parent().get_node_or_null(^"GoldIcon") as TextureRect
	if gold_icon != null:
		gold_icon.custom_minimum_size = Vector2(24, 24)
	_gold_counter = GoldCounter.new()
	_gold_counter.bind(_gold_label, gold_icon)
	_gold_label.add_child(_gold_counter)

	var gate_line := EndlessGateLine.new()  # self-subscribing, all but two-gate missions
	chrome.add_child(gate_line)
	chrome.move_child(_breach_counter_label, _wave_label.get_index() + 1)
	chrome.move_child(gate_line, _breach_counter_label.get_index() + 1)
	add_child(GateHeartbeat.new())  # self-subscribing, every mission
	var gate_lines := GateLines.new()  # self-subscribing, two-gate missions only
	chrome.add_child(gate_lines)
	chrome.move_child(gate_lines, gate_line.get_index() + 1)
	var objective_line := ObjectiveLine.new()  # self-subscribing
	chrome.add_child(objective_line)
	chrome.move_child(objective_line, gate_lines.get_index() + 1)
	var dare_line := DareLine.new()  # self-subscribing
	chrome.add_child(dare_line)
	chrome.move_child(dare_line, objective_line.get_index() + 1)

	# A thin divider between the "where are we" block and the hero/economy block.
	var divider := ColorRect.new()
	divider.name = "Divider"
	divider.color = CARD_BORDER_COLOR
	divider.custom_minimum_size = Vector2(0, 1)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chrome.add_child(divider)
	chrome.move_child(divider, _hero_hp_label.get_index())

	_hero_hp_bar = ProgressBar.new()
	_hero_hp_bar.name = "HeroHpBar"
	_hero_hp_bar.show_percentage = false
	_hero_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hero_hp_bar.max_value = 1.0
	_hero_hp_bar.value = 1.0
	_hero_hp_bar.custom_minimum_size = Vector2(0, 14)
	# HD-2D skin: pixel trough from the theme; green fill on the skin's bar
	# texture (keeps its darker bottom lip).
	var hp_fill := StyleBoxTexture.new()
	hp_fill.texture = load(ShellChromeStyle.SKIN_DIR + "bar_fill.png") as Texture2D
	hp_fill.set_texture_margin_all(4)
	hp_fill.modulate_color = Colourblind.pick(HP_BAR_FILL_COLOR, Colourblind.GOOD)
	_hero_hp_bar.add_theme_stylebox_override("fill", hp_fill)
	chrome.add_child(_hero_hp_bar)
	chrome.move_child(_hero_hp_bar, _hero_hp_label.get_index() + 1)
	_build_dodge_bar()
	_build_sprint_label()
	var taunt_line := TauntLine.new()  # self-subscribing
	chrome.add_child(taunt_line)
	chrome.move_child(taunt_line, _stance_line.get_index() + 1)
	var surge_line := SurgeLine.new()  # self-subscribing
	chrome.add_child(surge_line)
	chrome.move_child(surge_line, taunt_line.get_index() + 1)
	var xp_bar := HeroXpBar.new()  # self-subscribing
	chrome.add_child(xp_bar)
	chrome.move_child(xp_bar, taunt_line.get_index() + 1)
	var bomb_belt := BombBelt.new()  # self-subscribing
	chrome.add_child(bomb_belt)
	chrome.move_child(bomb_belt, taunt_line.get_index() + 1)
	var companion_badge := CompanionBadge.new()  # self-subscribing
	chrome.add_child(companion_badge)
	chrome.move_child(companion_badge, bomb_belt.get_index() + 1)
	var controls_hint := ControlsHintLine.new()  # self-subscribing
	chrome.add_child(controls_hint)
	chrome.move_child(controls_hint, companion_badge.get_index() + 1)

	_skill_cooldown_host.add_theme_constant_override("separation", 4)


## A card for the side panels: the HD-2D studded gold-rule panel frame.
static func make_card(card_name: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = card_name
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: StyleBoxTexture = ShellChromeStyle.skin_panel(true)
	box.set_content_margin_all(10.0)
	card.add_theme_stylebox_override("panel", box)
	return card


## A small section heading for a card: Cinzel, gold (theme HeaderLabel).
static func make_section_title(text: String) -> Label:
	var title := Label.new()
	title.text = text
	title.theme_type_variation = &"HeaderLabel"
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_font_size_override("font_size", HEADER_FONT_SIZE + 1)
	return title


static func _flat_box(color: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	return box


static func _style_label(label: Label, font_size: int, color: Color) -> void:
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.clip_text = true


## Small loot chips: three to a row, without the "x".
const LOOT_COMPACT_ICON_PX: float = 18.0
const LOOT_COMPACT_FONT_SIZE: int = 13
const LOOT_COMPACT_COLUMNS: int = 3
const LOOT_COMPACT_CHIP_WIDTH: float = 39.0


func _process(_delta: float) -> void:
	# The cards above and below the loot change height on their own.
	if _loot_card != null and _loot_card.visible and not is_equal_approx(_loot_room(), _loot_fitted_room):
		_rebuild_materials_row()


## Shows the loot tally in the roomiest form that fits between the status card and the
## Next Wave card: the normal chips, then small ones, then small ones without the "Loot"
## title. Kinds that still do not fit are counted in a last "+N" chip.
func _rebuild_materials_row() -> void:
	_fill_materials_row(false, _materials_tally.size())
	if _loot_card == null:
		return
	_loot_card.visible = not _materials_tally.is_empty()
	_loot_title.visible = true
	_loot_fitted_room = _loot_room()
	if _materials_tally.is_empty() or _loot_height(2) <= _loot_fitted_room:
		_shrink_right_column()
		return
	_fill_materials_row(true, _materials_tally.size())
	if _loot_height(LOOT_COMPACT_COLUMNS) > _loot_fitted_room:
		_loot_title.visible = false
	if _loot_height(LOOT_COMPACT_COLUMNS) > _loot_fitted_room:
		var shown: int = _materials_tally.size()
		while shown > LOOT_COMPACT_COLUMNS and _loot_height(LOOT_COMPACT_COLUMNS, shown) > _loot_fitted_room:
			shown -= 1
		_fill_materials_row(true, shown - 1)
	_shrink_right_column()


func _fill_materials_row(compact: bool, kinds: int) -> void:
	for child: Node in _materials_row.get_children():
		_materials_row.remove_child(child)
		child.queue_free()
	_materials_row.add_theme_constant_override(&"h_separation", 3 if compact else 8)
	for mat_type: String in _materials_tally.keys().slice(0, kinds):
		_materials_row.add_child(_build_material_chip(mat_type, _materials_tally[mat_type], compact))
	if kinds < _materials_tally.size():
		var more := Label.new()
		more.name = "More"
		more.text = "+%d" % (_materials_tally.size() - kinds)
		more.add_theme_font_size_override(&"font_size", LOOT_COMPACT_FONT_SIZE)
		more.add_theme_color_override(&"font_color", ShellChromeStyle.UI_ACCENT)
		_materials_row.add_child(more)


## The loot card's height with its current chips in `columns` columns.
func _loot_height(columns: int, chips: int = _materials_tally.size()) -> float:
	var rows: int = ceili(float(chips) / columns)
	var row_height: float = (_materials_row.get_child(0) as Control).get_combined_minimum_size().y
	var height: float = _loot_card.get_theme_stylebox(&"panel").get_minimum_size().y
	height += rows * row_height + (rows - 1) * _materials_row.get_theme_constant(&"v_separation")
	if _loot_title.visible:
		height += _loot_title.get_combined_minimum_size().y
		height += (_loot_title.get_parent() as Control).get_theme_constant(&"separation")
	return height


## Height free for the loot card: down to the Next Wave card, or to where that card ends
## while it is away.
func _loot_room() -> float:
	var bottom: float = PlanningCluster.COMPOSITION_CARD_BOTTOM
	var next_wave := get_tree().get_first_node_in_group(PlanningCluster.NEXT_WAVE_CARD_GROUP) as Control
	if next_wave != null and next_wave.is_visible_in_tree():
		bottom = next_wave.get_global_rect().position.y - CARD_GAP
	var status_card: Control = _loot_card.get_parent().get_node(^"StatusCard") as Control
	return bottom - status_card.get_global_rect().end.y - CARD_GAP


## A container outside any other container grows with its content but never shrinks back.
func _shrink_right_column() -> void:
	(_loot_card.get_parent() as Control).size.y = 0.0


## "[icon] xN" per inventory_screen.gd's established icon-with-text-fallback
## convention: a real icon on the item's ItemDefinitionResource wins; a
## material with no icon authored yet (most of them, until Phase 3 art
## lands) falls back to "material_id xN" plain text -- zero regression from
## the prior text-only tally, just per-chip instead of one joined string.
func _build_material_chip(mat_type: String, quantity: int, compact: bool = false) -> HBoxContainer:
	var chip := HBoxContainer.new()
	chip.name = "Chip_%s" % mat_type
	chip.add_theme_constant_override("separation", 2 if compact else 4)

	var definition: ItemDefinitionResource = GGameDataRegistry.get_item_definition(StringName(mat_type))
	var quantity_label := Label.new()

	if definition != null and definition.icon != null:
		var icon := TextureRect.new()
		icon.texture = definition.icon
		icon.custom_minimum_size = Vector2.ONE * (LOOT_COMPACT_ICON_PX if compact else 22.0)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		chip.add_child(icon)
		quantity_label.text = ("%d" if compact else "x%d") % quantity
	else:
		quantity_label.text = "%s x%d" % [mat_type, quantity]
	quantity_label.add_theme_font_size_override("font_size", LOOT_COMPACT_FONT_SIZE if compact else BODY_FONT_SIZE)
	quantity_label.add_theme_color_override("font_color", ShellChromeStyle.UI_PARCHMENT)
	if compact:
		chip.custom_minimum_size.x = LOOT_COMPACT_CHIP_WIDTH
	else:
		quantity_label.custom_minimum_size.x = 30.0  # keeps the two chip columns aligned

	chip.add_child(quantity_label)
	return chip


## Real bug found and fixed 2026-08-10 (player-reported: "the calculation
## for currency seems wrong" after buying a tower): this handler used to
## display `gold` directly, on the mistaken assumption that resources_
## changed's payload was already an absolute balance. Every real emitter
## (resource_economy.gd's Scout grant, tower_system.gd's placement cost/sell
## refund, defense_building.gd's tech/structure costs) actually sends a
## signed DELTA -- so buying a 10g tower made the label jump straight to
## "-10" instead of showing the new balance (e.g. 40). The very first grant
## from a zero baseline happened to look correct by coincidence (delta ==
## new total), masking the bug until a second gold-changing event occurred.
## Reads GMissionEconomy directly instead (its own public get_gold_balance()
## API, already the sole authoritative accumulator of these same deltas) —
## same "read the domain Autoload directly" precedent PlanningCluster's
## _refresh_affordability() already established for this exact discrepancy.
##
## Code review fix: originally missing the _terminal guard (see
## _on_hero_health_changed()'s identical fix note). 2026-08-06: text is now
## just the number — the GoldIcon sibling (GoldRow) carries the "this is
## gold" meaning the word "Gold" used to (design/quick-specs/gold-currency-
## icon-2026-08-06.md).
func _on_resources_changed(_gold: int, _source: StringName) -> void:
	if _terminal:
		return
	_gold_counter.show_balance(GMissionEconomy.get_gold_balance())


## AC-65: toast-only (this story's own scope note calls out "live
## counters/toast notifications" — the toast feed IS the live counter here,
## since Inventory's own screen is inaccessible mid-mission per the AC's own
## text; a separate persistent numeric counter would just duplicate it).
func _on_item_added(item_id: String, _item_type: String, quantity: int) -> void:
	_show_toast("+%d %s" % [quantity, item_display_name(item_id)])


func _on_item_removed(item_id: String, _item_type: String, quantity: int) -> void:
	_show_toast("-%d %s" % [quantity, item_display_name(item_id)])


func _on_item_pickup_rejected(item_id: String, _item_type: String, quantity: int, reason: String) -> void:
	_show_toast(tr("HUD_TOAST_PICKUP_REJECTED") % [quantity, item_display_name(item_id), _reject_reason_text(reason)])
	# The drop was already tallied by _on_materials_earned(); a rejected pickup never
	# reached the inventory, so take it back out of the mission tally (2026-10-04
	# smoke check: a full inventory still showed every rejected drop as earned).
	if _materials_tally.has(item_id):
		_materials_tally[item_id] = maxi(0, _materials_tally[item_id] - quantity)
		if _materials_tally[item_id] == 0:
			_materials_tally.erase(item_id)
		_rebuild_materials_row()


## Registry display name for toasts (was the raw item_id, e.g. "goblin_hide");
## unknown ids fall back to a capitalized form.
static func item_display_name(item_id: String) -> String:
	var definition: ItemDefinitionResource = GGameDataRegistry.get_item_definition(StringName(item_id))
	if definition != null and definition.display_name != "":
		return definition.display_name
	return item_id.capitalize()


func _reject_reason_text(reason: String) -> String:
	var key: String = "HUD_REJECT_REASON_" + reason.to_upper()
	var translated: String = tr(key)
	return reason.capitalize() if translated == key else translated


# ---------------------------------------------------------------------------
# Story 012 (Rules 25-27): DEFEAT Retry Button.
# ---------------------------------------------------------------------------

## AC-69: direct Autoload call, NOT an EventBus emission — the one deliberate
## exception in this file's entire outbound surface (ADR-0020 Criterion B).
## AC-70: no local handling of the mission_launched this triggers — Story
## 001/012's own _on_mission_phase_changed(new_phase="SCOUT") mount path
## (fixed above to not require previous_phase=="IDLE") already reacts to it
## identically to an initial launch.
func _on_retry_pressed() -> void:
	GMissionSelect.retry_current_mission()


func _build_retry_focus_ring() -> void:
	_retry_focus_ring = FocusRingFactory.build(_retry_button)


func _update_retry_focus_ring(_arg: Variant = null) -> void:
	_retry_focus_ring.visible = _retry_button.has_focus() and _input_mode_tracker.is_focus_ring_visible()


# ---------------------------------------------------------------------------
# Epic 06 Story 013 (tower-mastery.md Visual/Audio Requirements (c)): the
# skill_unlocked HUD corner callout — the half of this story blocked until
# Mission HUD existed in code. Reuses the ToastHost mechanism (Story 011,
# bottom-left, non-blocking, auto-dismissing) rather than inventing a second
# transient-message channel: it already satisfies "non-blocking... corner...
# clear of the Combat Cluster... never top-center" (top-center is reserved
# for _show_transient_banner()'s path-update/hero-class messaging).
# ---------------------------------------------------------------------------

## RESOLVED 2026-08-13: SkillDefinitionResource gained a display_name field
## (8 real content files updated). Falls back to the raw skill_id for an
## unrecognized id — matches this project's established unknown-content-id
## fallback convention, never a crash.
func _on_skill_unlocked(skill_id: String, _source_tower_id: int) -> void:
	if _terminal:
		return
	var definition: SkillDefinitionResource = GGameDataRegistry.get_skill_definition(StringName(skill_id))
	var label: String = definition.display_name if definition != null else skill_id
	_show_toast(tr("HUD_TOAST_SKILL_LEARNED") % label)


## Supply caches (2026-12-08): announce the drop and what opening it gave.
func _on_supply_cache_dropped(_cache_id: int, _world_position: Vector2, _lifetime: float) -> void:
	_show_toast(tr("HUD_TOAST_SUPPLY_CACHE_DROPPED"))


func _on_supply_cache_collected(_cache_id: int, _world_position: Vector2, gold: int, heal: int) -> void:
	if heal > 0:
		_show_toast(tr("HUD_TOAST_SUPPLY_CACHE_OPENED") % [gold, heal])
	else:
		_show_toast(tr("HUD_TOAST_SUPPLY_CACHE_GOLD") % gold)


## Bombs (2026-12-24): each one picked up names the key that throws it.
func _on_hero_bombs_changed(count: int, capacity: int, gained: bool) -> void:
	if gained:
		_show_toast(tr("HUD_TOAST_BOMB_GAINED") % [count, capacity])


## Ambush groups (2026-12-08): warn that a pack is breaking in from the flank.
func _on_ambush_announced(_approach: PackedVector2Array, _warning_seconds: float, pack_size: int) -> void:
	_show_toast(tr("HUD_TOAST_AMBUSH_ANNOUNCED") % pack_size, true)


## Map hazards (2026-12-25): the lane marks and the rumble warn of every boulder.
func _on_boulder_announced(_from: Vector2, _to: Vector2, _warning_seconds: float) -> void:
	_show_toast(tr("HUD_TOAST_BOULDER_ANNOUNCED"), true)


func _on_lava_vents_warned(_indices: PackedInt32Array, _warning_seconds: float) -> void:
	_show_toast(tr("HUD_TOAST_LAVA_VENTS_WARNED"), true)


func _on_flood_warned(_cells: Array[Vector2i], _warning_seconds: float) -> void:
	_show_toast(tr("HUD_TOAST_FLOOD_WARNED"), true)


## Rubble piles (2026-12-25): say what the piles are for as the mission opens.
func _on_rubble_placed(cells: Array[Vector2i]) -> void:
	if not cells.is_empty():
		_show_toast(tr("HUD_TOAST_RUBBLE_PLACED"))


## War totems (2027-01-03): name the one that rises and what it does.
func _on_war_totem_rose(kind: StringName, _at: Vector2, _reach: float, _rise_seconds: float) -> void:
	_show_toast(tr("HUD_TOAST_WAR_TOTEM_%s" % String(kind).to_upper()), true)


func _on_war_totems_bound(_first: Vector2, _second: Vector2, window_seconds: float) -> void:
	_show_toast(tr("HUD_TOAST_WAR_TOTEMS_BOUND") % roundi(window_seconds), true)


func _on_war_totem_stood_up(_at: Vector2, _rise_seconds: float) -> void:
	_show_toast(tr("HUD_TOAST_WAR_TOTEM_STOOD_UP"), true)


## Captives (2027-01-03): somebody to save walks in, or is gone for good.
func _on_captive_taken(_captor_id: int, trade: StringName) -> void:
	_show_toast(tr("HUD_TOAST_CAPTIVE_%s" % trade.to_upper()), true)


func _on_captive_lost(_at: Vector2) -> void:
	_show_toast(tr("HUD_TOAST_CAPTIVE_LOST"), true)


## Forked lanes (2026-12-25): say how to flip the switch as the mission opens.
func _on_lane_fork_placed(fork: Vector2i) -> void:
	if fork != GridConfig.NO_FORK:
		_show_toast(tr("HUD_TOAST_LANE_FORK"))


## Arrives right before monster_breached, whose edge flash it aims.
func _on_gate_reached(cell: Vector2i, _tier: int, _swarmling: bool) -> void:
	if cell != _breached_gate:
		_breached_gate = cell
		_goal_side_edge = &""


## Says it once when the bonus objective is met or out of reach; the line in the
## status card keeps it.
func _on_mission_objective_changed(_kind: StringName, _progress: int, _target: int, status: MissionObjectives.Status) -> void:
	if status == _objective_status:
		return
	_objective_status = status
	if status == MissionObjectives.Status.MET:
		_show_toast(tr("HUD_TOAST_OBJECTIVE_MET"))
	elif status == MissionObjectives.Status.FAILED:
		_show_toast(tr("HUD_TOAST_OBJECTIVE_FAILED"))


func _on_wave_dare_changed(_dare_id: StringName, state: WaveDares.State) -> void:
	if state == WaveDares.State.WON:
		_show_toast(tr("HUD_TOAST_DARE_WON"))
	elif state == WaveDares.State.LOST:
		_show_toast(tr("HUD_TOAST_DARE_LOST"))


## Constellations (2027-01-02): one tower can complete several shapes at once, so the
## strongest speaks for all of them.
var _formed_toast: Array = []
var _constellation_broke: bool = false


func _on_constellation_activated(pattern_id: String, _grid_origin: Vector2i, bonus_type: String, bonus_value: float) -> void:
	if _formed_toast.is_empty():
		_show_formed_toast.call_deferred()
	if _formed_toast.is_empty() or bonus_value > _formed_toast[2]:
		_formed_toast = [pattern_id, bonus_type, bonus_value]


func _show_formed_toast() -> void:
	_show_toast(tr("HUD_TOAST_CONSTELLATION_FORMED") % [Constellation.name_of(Constellation.shape_of(_formed_toast[0])),
			Constellation.bonus_text(_formed_toast[1], _formed_toast[2])])
	_formed_toast = []


## Selling a tower is the player's own doing and needs no message.
func _on_constellation_deactivated(_pattern_id: String, reason: String) -> void:
	if reason == "tower_destroyed" and not _constellation_broke:
		_constellation_broke = true
		_show_broken_toast.call_deferred()


func _show_broken_toast() -> void:
	_constellation_broke = false
	_show_toast(tr("HUD_TOAST_CONSTELLATION_BROKEN"), true)


func _on_constellation_rune_discovered(_rune_id: String, pattern_id: String) -> void:
	_show_toast(tr("HUD_TOAST_CONSTELLATION_RUNE") % Constellation.name_of(Constellation.shape_of(pattern_id)))


## Bounty board: one of the open bounties was finished here.
func _on_bounty_completed(bounty_id: StringName) -> void:
	_show_toast(tr("HUD_TOAST_BOUNTY_DONE") % GBountyBoard.title_of(bounty_id))


## Achievements: a medal was won here.
func _on_achievement_medal_won(achievement_id: StringName, medal: int) -> void:
	_show_toast(GAchievements.medal_line(achievement_id, medal))


## Tower looks: a tower earned a new one here.
func _on_tower_skin_earned(blueprint_id: StringName, skin_id: StringName) -> void:
	_show_toast(tr("TOWER_SKIN_EARNED") % GTowerSkins.earned_line(blueprint_id, skin_id))


## Two-gate missions: names the next wave's gate. The first is on the map
## while the opening toast explains the mission.
func _on_gate_marked(gate: Vector2i, wave_number: int) -> void:
	if wave_number > 1:
		_show_toast(tr("HUD_TOAST_GATE_MARKED") % tr(TwoGates.name_key(gate, GGrid)))


## Swarm waves (2026-12-15): name the swarm pouring out of the spawn.
func _on_swarm_released(_wave_number: int, monster_id: StringName, count: int) -> void:
	var resource: MonsterResource = GGameDataRegistry.get_monster_resource(monster_id)
	var monster_name: String = resource.display_name if resource != null else String(monster_id)
	_show_toast(tr("HUD_TOAST_SWARM_RELEASED").format({"count": count, "name": monster_name}), true)


## Thieves (2026-12-16): a thief grabbed gold at the gate and is running back.
func _on_gold_stolen(_entity_id: int, amount: int, _world_position: Vector2) -> void:
	_show_toast(tr("HUD_TOAST_GOLD_STOLEN") % amount, true)


## Necromancer (2026-12-16): fallen monsters rose again.
func _on_monsters_raised(necromancer_id: int, count: int, _world_position: Vector2) -> void:
	if _is_tracked_boss(necromancer_id):
		_show_toast(tr("HUD_TOAST_BOSS_RAISED") % [count, _boss_state["display_name"]], true)
		return
	_show_toast(tr("HUD_TOAST_MONSTERS_RAISED") % count, true)


## A carrier dropped its cargo onto the lane: a flyer drops a brood, a boss
## (the Warren Queen) lays a brood sac and the toast names it.
func _on_carrier_dropped(carrier_id: int, count: int, _world_position: Vector2) -> void:
	if _is_tracked_boss(carrier_id):
		_show_toast(tr("HUD_TOAST_BOSS_LAID") % _boss_state["display_name"], true)
		return
	_show_toast(tr("HUD_TOAST_CARRIER_DROPPED") % count, true)


## Boss Wrath: the break gauge under the boss bar.
func _on_boss_wrath_started(entity_id: int, _monster_id: StringName, _seconds: float, break_damage: float) -> void:
	if not _terminal and _is_tracked_boss(entity_id) and _boss_health_bar != null:
		_boss_health_bar.start_wrath(break_damage)


func _on_boss_wrath_ended(entity_id: int, broken: bool) -> void:
	if _is_tracked_boss(entity_id) and _boss_health_bar != null:
		_boss_health_bar.end_wrath(broken)


## True when entity_id is the boss the top bar is tracking.
func _is_tracked_boss(entity_id: int) -> bool:
	return not _boss_state.is_empty() and _boss_state["entity_id"] == entity_id


## A thief was caught: its stolen gold is back in the purse.
func _on_stolen_gold_recovered(_entity_id: int, amount: int, _world_position: Vector2) -> void:
	_show_toast(tr("HUD_TOAST_GOLD_RECOVERED") % amount)


## A thief made it back to its spawn: the gold is gone.
func _on_thief_escaped(_entity_id: int, amount: int, _world_position: Vector2) -> void:
	_show_toast(tr("HUD_TOAST_THIEF_ESCAPED") % amount)


## The golden monster on the lane, -1 = none seen yet (ids are never reused).
var _golden_id: int = -1


## Golden monster (2026-12-20): a rare, fast treasure monster is on the lane.
func _on_golden_monster_spawned(entity_id: int, _monster_id: StringName, _world_position: Vector2) -> void:
	_golden_id = entity_id
	_show_toast(tr("HUD_TOAST_GOLDEN_MONSTER"))


## Shows `text` in the toast log. `danger` marks a threat the player should react
## to: warning colour and triangle, a longer stay, and loot toasts can't push it out.
func _show_toast(text: String, danger: bool = false) -> void:
	# Force-dismiss the oldest toast(s) first so the log never exceeds
	# MAX_VISIBLE_TOASTS -- see that constant's own doc comment.
	while _toast_host.get_child_count() >= MAX_VISIBLE_TOASTS:
		# remove_child() (not just queue_free()) so get_child_count() reflects
		# the removal immediately -- several toasts can fire within the same
		# frame (e.g. a multi-material drop), and queue_free() alone only
		# detaches at end-of-frame, which would undercount mid-loop here.
		var oldest: Label = _toast_to_evict()
		_toast_host.remove_child(oldest)
		oldest.queue_free()

	var toast := Label.new()
	toast.text = text
	toast.add_theme_stylebox_override("normal", _message_box(danger))
	if danger:
		toast.set_meta(DANGER_META, true)
		toast.draw.connect(_draw_warning_sign.bind(toast))
	# ToastHost is 480 px wide (MissionScene.tscn/the_gap.tscn), enough for
	# the longest HUD_TOAST_PICKUP_REJECTED line (2x Warlord's Standard
	# Amulet, inventory full). It was 144 px with a hard clip, which cut that
	# line after "2x S" and lost the item name. Anything still longer
	# ends in "…" instead of being cut mid-word.
	toast.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_toast_host.add_child(toast)
	# The card hugs its text. A trimming Label reports no minimum width of its own.
	var text_width: float = toast.get_theme_font(&"font").get_string_size(
			text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, toast.get_theme_font_size(&"font_size")).x
	toast.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	toast.custom_minimum_size.x = minf(
			ceilf(text_width) + toast.get_theme_stylebox(&"normal").get_minimum_size().x + 1.0, TOAST_MAX_WIDTH)
	var tween: Tween = create_tween()
	tween.tween_interval(TOAST_DANGER_SECONDS if danger else TOAST_SECONDS)
	tween.tween_property(toast, "modulate:a", 0.0, 0.5)
	tween.tween_callback(toast.queue_free)


const TOAST_MAX_WIDTH: float = 480.0  ## ToastHost's width in both mission scenes
const TOAST_BOTTOM: float = 112.0  ## ToastHost's rest height over the lower edge, as in both mission scenes
const DANGER_META: StringName = &"danger"
var _dare_card: DareCard = null
const SKILL_PRESS_SCALE: float = 0.86
const MESSAGE_BG: Color = Color(ShellChromeStyle.UI_CHROME, 0.92)
const WARNING_SIGN_ROOM: float = 28.0


## The oldest ordinary toast, or the oldest of all when only danger warnings are up.
func _toast_to_evict() -> Label:
	for child: Node in _toast_host.get_children():
		if not child.has_meta(DANGER_META):
			return child as Label
	return _toast_host.get_child(0) as Label


## Keeps the toast log above the dare card while that is up.
func _stack_toasts() -> void:
	var height: float = _toast_host.offset_bottom - _toast_host.offset_top
	var room: float = TOAST_BOTTOM
	if _dare_card.visible:
		room = maxf(room, DareCard.BOTTOM + _dare_card.size.y + 6.0)
	_toast_host.offset_bottom = -room
	_toast_host.offset_top = -room - height


## Moves the toast log sideways, keeping its width.
func _place_toasts(left: float) -> void:
	var width: float = _toast_host.offset_right - _toast_host.offset_left
	_toast_host.offset_left = left
	_toast_host.offset_right = left + width


## Card behind toasts and the banner; danger adds a warning border and room for the sign.
static func _message_box(danger: bool) -> StyleBoxFlat:
	var box: StyleBoxFlat = _flat_box(MESSAGE_BG, ShellChromeStyle.CHAMFER_PX)
	box.set_border_width_all(1)
	box.border_color = ShellChromeStyle.UI_WARNING_ORANGE if danger else CARD_BORDER_COLOR
	box.content_margin_left = WARNING_SIGN_ROOM if danger else 8.0
	box.content_margin_right = 8.0
	box.content_margin_top = 3.0
	box.content_margin_bottom = 3.0
	return box


## Warning triangle at the left of a danger toast, so colour is not the only cue.
static func _draw_warning_sign(toast: Label) -> void:
	var c := Vector2(WARNING_SIGN_ROOM * 0.5, toast.size.y * 0.5)
	toast.draw_colored_polygon(PackedVector2Array([c + Vector2(0.0, -8.0), c + Vector2(9.0, 7.0), c + Vector2(-9.0, 7.0)]),
			ShellChromeStyle.UI_WARNING_ORANGE)
	toast.draw_line(c + Vector2(0.0, -3.0), c + Vector2(0.0, 2.0), ShellChromeStyle.UI_CHROME, 2.0)
	toast.draw_rect(Rect2(c + Vector2(-1.0, 3.5), Vector2(2.0, 2.0)), ShellChromeStyle.UI_CHROME)


# ---------------------------------------------------------------------------
# Game speed (2026-11-02): 1x / 2x / 3x fast-forward button in the status card.
# GameSpeed is created by MissionScene._ready(), which runs after this HUD's
# _ready(), so the lookup is deferred one frame.
# ---------------------------------------------------------------------------

var _speed_button: Button = null
const WAVE_SWITCH_FONT_SIZE: int = 13


func _build_speed_button() -> void:
	_speed_button = Button.new()
	_speed_button.name = "SpeedButton"
	_speed_button.focus_mode = Control.FOCUS_ALL
	_speed_button.tooltip_text = tr("HUD_GAME_SPEED_TOOLTIP")
	_speed_button.add_theme_font_size_override("font_size", BODY_FONT_SIZE)
	_speed_button.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CONFIRM)
	var chrome: Node = _phase_timer_label.get_parent()
	chrome.add_child(_speed_button)
	chrome.move_child(_speed_button, _phase_timer_label.get_index() + 1)
	_speed_button.pressed.connect(_on_speed_button_pressed)
	_update_speed_button(1.0)
	_connect_game_speed.call_deferred()


func _connect_game_speed() -> void:
	var game_speed: GameSpeed = GameSpeed.find(get_tree()) if is_inside_tree() else null
	if game_speed == null:
		return
	if not game_speed.speed_changed.is_connected(_update_speed_button):
		game_speed.speed_changed.connect(_update_speed_button)
	_update_speed_button(game_speed.get_multiplier())


func _on_speed_button_pressed() -> void:
	var game_speed: GameSpeed = GameSpeed.find(get_tree())
	if game_speed == null:
		return
	if not game_speed.speed_changed.is_connected(_update_speed_button):
		game_speed.speed_changed.connect(_update_speed_button)
	game_speed.cycle()


func _update_speed_button(multiplier: float) -> void:
	if _speed_button != null:
		_speed_button.text = tr("HUD_GAME_SPEED") % int(multiplier)


# ---------------------------------------------------------------------------
# Hold the countdown / start waves by themselves (2027-01-02), one row under the
# speed button. No keyboard focus: after a click Space would press them again
# instead of starting the wave. H and N, or LB and RB while building, do the same.
# ---------------------------------------------------------------------------

var _hold_button: Button = null
var _auto_button: Button = null
var _auto_start: WaveAutoStart = null


func _build_wave_switches() -> void:
	var row := HBoxContainer.new()
	row.name = "WaveSwitches"
	row.add_theme_constant_override("separation", 4)
	_speed_button.add_sibling(row)
	_hold_button = _make_wave_switch(row, "HoldButton", "HUD_HOLD_TOOLTIP")
	_hold_button.pressed.connect(func() -> void: GEventBus.countdown_hold_toggled.emit())
	_hold_button.text = tr("HUD_HOLD")
	_hold_button.disabled = true
	_auto_button = _make_wave_switch(row, "AutoStartButton", "HUD_AUTO_TOOLTIP")
	_auto_start = WaveAutoStart.new()
	add_child(_auto_start)
	_auto_button.pressed.connect(toggle_auto_start)
	_auto_start.changed.connect(_show_auto_start)
	_show_auto_start(_auto_start.is_enabled())


func _make_wave_switch(row: HBoxContainer, node_name: String, tooltip: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.tooltip_text = tr(tooltip)
	button.add_theme_font_size_override("font_size", WAVE_SWITCH_FONT_SIZE)
	button.set_meta(UiAudioBinder.META_KEY, UiAudioBinder.KIND_CONFIRM)
	row.add_child(button)
	return button


func toggle_auto_start() -> void:
	_auto_start.toggle()


func _show_auto_start(on: bool) -> void:
	_auto_button.text = tr("HUD_AUTO_ON" if on else "HUD_AUTO_OFF")
	_tint_switch(_auto_button, on)


func _on_countdown_hold_changed(held: bool) -> void:
	_hold_button.text = tr("HUD_HOLD_ON" if held else "HUD_HOLD")
	_tint_switch(_hold_button, held)
	if held:
		_phase_timer_label.text = tr("HUD_COUNTDOWN_HELD")


func _tint_switch(button: Button, on: bool) -> void:
	if on:
		button.add_theme_color_override("font_color", ShellChromeStyle.UI_ACCENT)
	else:
		button.remove_theme_color_override("font_color")


# ---------------------------------------------------------------------------
# Gamepad building (PadBuildCursor): MissionScene asks, the HUD moves the focus.
# ---------------------------------------------------------------------------

func focus_build_list(preferred: StringName, on_lane: bool) -> void:
	if _planning_cluster != null:
		_planning_cluster.focus_build_list(preferred, on_lane)


func focus_tower_actions() -> void:
	if _planning_cluster != null:
		_planning_cluster.focus_tower_actions()


## Focuses the open boon offer's first card; false when there is none.
func focus_boon_offer() -> bool:
	return _boon_panel.focus_first_card()


## Gamepad button hints, see PadPrompts.show_prompts().
func show_pad_prompts(prompts: Array) -> void:
	_pad_prompts.show_prompts(prompts)
