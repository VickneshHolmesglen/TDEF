extends Node2D

## MissionScene — the generic MISSION-context scene, hosting both Mission
## Select's own browsing/configuring screen AND the live gameplay assembly,
## switching between them based on GMissionSelect.state.
##
## Closes a real, previously-undiscovered gap: `res://src/scenes/
## MissionScene.tscn` (SceneManager's own DEFAULT_MISSION_SCENE_PATH) never
## existed — the only real, playable mission scene was `the_gap.tscn`, a
## directly-booted, single-hardcoded-mission demo that self-emits
## `mission_launched` on a debug timer and never went through
## `SceneManager`/`MissionSelect` at all. This scene is the first one that
## actually connects Sanctuary UI's Launch/Depart -> Mission Select's
## browsing/configuring flow -> a real, played mission, end to end.
##
## Architecture: mirrors sanctuary_ui.gd's own "shell + mutually-exclusive
## content" pattern (OVERVIEW vs ROOM_*) and tarot_deck_ui.gd's (TAROT_DECK
## vs HERO_SKILL_BUILD) — here, MissionSelectScreen (BROWSING/CONFIGURING)
## vs. the live gameplay assembly (LAUNCHED/DORMANT_RETRY_ARMED). Unlike
## those two shells, this one has only 2 states and no persistent chrome of
## its own (Mission HUD, mounted as part of the gameplay assembly, owns its
## own chrome once gameplay is visible).
##
## Gameplay assembly (GridVisual/MonsterManager/TowerSystem/DamageStatus/
## Hero/Camera2D/Mission HUD/PauseMenu) is instanced fresh at _ready() but
## kept invisible/non-processing until `mission_launched` fires — this
## mirrors `the_gap.tscn`'s own exact node structure and known, documented
## stopgaps (Hero._base_stats direct-poke, since no HeroResource pipeline
## exists yet — see that scene's own class doc comment for the full
## rationale, unchanged and not re-litigated here). Grid itself is NOT
## initialized here — `MissionSelect.confirm_launch()` now does that
## directly (a real bug fixed 2026-07-25 alongside this scene), matching
## Grid Rule 9's own direct-call-exception precedent.
##
## No `class_name` declared — matches `sanctuary_scene.gd`'s/`the_gap.gd`'s
## own TD-workflow-001 precedent. Only ever loaded via
## `ResourceLoader.load(path) as PackedScene`.

## mission-select.md Rule 2: cell_size is a fixed project-wide constant for
## every mission, always — safe to hardcode here rather than reading it back
## off Grid (which has no public getter for it).
const CELL_SIZE: float = 64.0
## Free placement (ADR-0008 amendment 2026-11-04): a tower square within this
## many cells of grid alignment on an axis snaps onto it, so aligned building
## (and tight packing) stays effortless. 0 = fully free; 0.5 = always snapped.
@export_range(0.0, 0.5) var placement_snap_cells: float = 0.2

const TowerInstanceScene: PackedScene = preload("res://src/core/tower/TowerInstance.tscn")
const ProjectileVisualScene: PackedScene = preload("res://src/scenes/ProjectileVisual.tscn")
## Attack effects (2026-12-08): muzzle height as a fraction of the tower's
## on-screen half-height above its centre (1.0 = the very top).
const MUZZLE_HEIGHT_FRACTION: float = 0.7
## Mire Maw: its mouth over the tower's foot (world units), and how high on a
## monster its tongue sticks (screen px).
const MAW_HEIGHT: float = 58.0
const MOUTHFUL_PX: float = 12.0
## Brood Nest: how high over the tower's foot the hatchlings jump out (world units).
const NEST_HEIGHT: float = 58.0
## Colour of the "Rank N!" note over a tower that ranked up (veterancy gold).
const VETERANCY_NOTE_COLOR: Color = Color(1.0, 0.84, 0.32)
## Elemental reaction name note: world px above the burst; shake trauma per burst.
const REACTION_NOTE_OFFSET: Vector2 = Vector2(0.0, -64.0)
const REACTION_TRAUMA: float = 0.22
## Siege breaker slam (2026-12-18): shake trauma per blow on a tower.
const SIEGE_SLAM_TRAUMA: float = 0.18
## Hero combo slam (2026-12-23): it lands every 3 s, so only a light shake.
const HERO_SLAM_TRAUMA: float = 0.24
const TAUNT_TRAUMA: float = 0.25
const LEVEL_UP_TRAUMA: float = 0.3
## The four active skills, slot by slot.
const SKILL_ACTIONS: Array[StringName] = [&"skill_1", &"skill_2", &"skill_3", &"skill_4"]

## Ultimate (2026-12-23): a boss-kill sized jolt, at most every 40 s.
const ULTIMATE_TRAUMA: float = 0.85
const ULTIMATE_HIT_STOP: float = 0.1
## A thrown bomb going off (2026-12-24): shake, and hit stop when it hit anything.
const BOMB_TRAUMA: float = 0.45
const BOMB_HIT_STOP: float = 0.05
## A rolling boulder landing on the lane, running into something, breaking up (2026-12-25).
const SPORE_PUFF_PX: float = 110.0
const BOULDER_LAND_TRAUMA: float = 0.4
const BOULDER_HIT_TRAUMA: float = 0.25
const BOULDER_END_TRAUMA: float = 0.3
## A rubble pile breaking apart (2026-12-25).
const RUBBLE_CLEARED_TRAUMA: float = 0.25
## A war totem breaking out of the ground, and breaking (2027-01-03).
const TOTEM_RISE_TRAUMA: float = 0.25
const TOTEM_BROKEN_TRAUMA: float = 0.4
## The barrier slamming down on the other lane (2026-12-25).
const LANE_SWITCH_TRAUMA: float = 0.15
## A blow on the caravan of an escort mission (2026-12-25).
const CARAVAN_HIT_TRAUMA: float = 0.12
## A monster getting through a gate, by tier (standard, elite, boss).
const GATE_HIT_TRAUMA: Array[float] = [0.2, 0.32, 0.7]
## Lava vents erupting (2026-12-25).
## Water drops and night flashes (2027-01-02), in px.
const SHOT_SPLASH_PX: float = 22.0
const BOULDER_MARK_PX: float = 30.0
const SHOT_FLASH_PX: float = 48.0
const SKILL_FLASH_PX: float = 90.0
const LAVA_FLASH_PX: float = 110.0
## Coins of a slain golden monster, as if this much gold were paid.
const GOLDEN_SHOWER_GOLD: int = 84
const LAVA_ERUPT_TRAUMA: float = 0.35
const AoeRingVisualScene: PackedScene = preload("res://src/scenes/AoeRingVisual.tscn")
const PlacementRejectFlashScene: PackedScene = preload("res://src/scenes/PlacementRejectFlash.tscn")
const TowerDestroyVFXScene: PackedScene = preload("res://src/scenes/TowerDestroyVFX.tscn")
const MonsterDeathVFXScene: PackedScene = preload("res://src/scenes/MonsterDeathVFX.tscn")

## design/gdd/tower.md "Archetype projectile color language": Support =
## "Warm gold / pale light." Support towers never fire a projectile (Rule
## 5a), so this never lived in ProjectileVisual's own ARCHETYPE_COLORS —
## it's used only for the aura pulse ring.
const SUPPORT_AURA_COLOR: Color = Color(0.95, 0.75, 0.3)
## Support aura variety (2026-12-12): the pulse ring takes the aura's own
## colour so a glance tells a War Drum (haste, ember red) from a Seer's
## Lantern (range, pale blue) and the gold damage auras.
const SUPPORT_AURA_COLORS: Dictionary[String, Color] = {
	"haste": Color(0.95, 0.42, 0.28),
	"range_buff": Color(0.5, 0.78, 1.0),
}

## design/gdd/tower.md "Placement Confirmed" Visual/Audio Requirements: the
## ghost "solidifies to full opacity" — no archetype/element color is
## specified for the ripple itself (unlike the projectile/detonation VFX,
## which are explicitly elemental), so a neutral pale color is used
## uniformly across every archetype.
const PLACEMENT_CONFIRM_COLOR: Color = Color(0.95, 0.95, 0.9)
const PLACEMENT_CONFIRM_DURATION: float = 0.3  ## seconds, per the GDD's own "~0.3s" spec

## ADR-0042: per-mission HD-2D scenery profiles, `<mission_id>_scenery.tres`.
const SCENERY_PROFILE_DIR: String = "res://assets/data/hd2d/"
var _scenery: Hd2dScenery

@onready var _mission_select_screen: Control = $MissionSelectLayer/MissionSelectScreen
@onready var _gameplay_root: Node2D = $GameplayRoot
## Toggled alongside _gameplay_root: a CanvasLayer does NOT inherit visibility
## from a Node2D ancestor, so hiding _gameplay_root never hid the HUD -- its
## side panels drew over the Mission Select screen's edges and Launch button
## (2026-10-10 bug report, docs/images/UX fix.PNG).
@onready var _hud: CanvasLayer = $GameplayRoot/HUD
@onready var _grid_visual: Node2D = $GameplayRoot/GridVisual
@onready var _hero: Hero = $GameplayRoot/Hero
## The newest level-up effect, so a multi-level grant adds to it.
## The launched difficulty's reward multiplier (DifficultyRewards).
var _tier_reward_multiplier: float = 1.0
var _level_up_effect: HeroLevelUpEffect = null
var _sprint_dust: HeroSprintDust = null
var _hero_bombs: HeroBombs = null
var _hero_taunt: HeroTaunt = null
var _rolling_boulders: RollingBoulders = null
## The canvas the placement ghost was last placed for.
var _ghost_canvas: Transform2D = Transform2D.IDENTITY
var _boulder_visual: RollingBoulderVisual = null
var _lava_vents: LavaVents = null
## One per vent, in LavaVents' order.
var _lava_vent_visuals: Array[LavaVentVisual] = []
var _flood_visual: RisingWaterVisual = null
## Rubble piles and the old foundations left of them, by cell (2026-12-25).
var _rubble_visuals: Dictionary[Vector2i, RubblePileVisual] = {}
## The war totems on the map (2027-01-03) by their centre.
var _totem_visuals: Dictionary[Vector2, WarTotemVisual] = {}
## Forked lanes (2026-12-25): the switch, and its signpost, barrier and brambles.
var _lane_switch: LaneSwitch = null
var _lane_fork_visual: LaneForkVisual = null
## Night missions (2026-12-25): the lights and the darkness around them.
var _night_lights: NightLights = null
var _night_overlay: NightOverlay = null
## Centres of the cells a flood is taking or has taken; birds and critters leave them.
var _flood_points: PackedVector2Array = PackedVector2Array()
## Escort missions (2026-12-25): the caravan's rules and its wagon.
var _escort_caravan: EscortCaravan = null
var _caravan_visual: EscortCaravanVisual = null
## The gatehouse on each gate cell.
var _gate_visuals: Dictionary[Vector2i, GateVisual] = {}
## Every mission whose gate can fall: all but escort ones, where the gatehouse only
## shows how much got through.
var _gates_have_strength: bool = false
var _emote_bubble: HeroEmoteBubble = null
var _companion_view: CompanionView = null
var _captive_view: CaptiveView = null
var _captives: Captives = null
## Repairing towers (2026-12-24): the damaged tower in the hero's reach, or -1.
var _repair_target_id: int = -1
const FROG_SPLASH_PX: float = 22.0
const FLOOD_RING_PX: float = 40.0
const REPAIR_NOTE_OFFSET: Vector2 = Vector2(0.0, -96.0)
@onready var _camera: Camera2D = $GameplayRoot/Camera2D
@onready var _monsters_container: Node2D = $GameplayRoot/MonstersContainer
## Real gap found during /code-review (2026-08-13, closing Epic 10's own
## deferred gate): these two were re-resolved via $GameplayRoot/... on
## every call instead of cached here like every other node reference in
## this file -- a real regression against this file's own established
## convention and the_gap.gd's own precedent (both specialist passes
## independently flagged this).
@onready var _tower_system: TowerSystem = $GameplayRoot/TowerSystem
@onready var _monster_manager: MonsterManager = $GameplayRoot/MonsterManager
@onready var _resource_economy: ResourceEconomy = $GameplayRoot/ResourceEconomy

## Tower Build Panel's own pending selection (Mission HUD's Planning Cluster,
## added 2026-08-10) — empty string means nothing selected, matching
## set_boss_telegraph_cell's identical sentinel convention for "nothing to
## show." A left-click on the grid with no selection is a no-op; this
## replaces the previous hardcoded `place_tower(&"archer", cell)` debug
## behavior every click used to trigger regardless of intent.
var _selected_blueprint_id: StringName = &""

## Real gap found and fixed 2026-08-11: unlike the_gap.gd (which has had a
## tower-placed visual since design/quick-specs/combat-tower-placeholder-
## visual-layer-2026-07-31.md), this scene never subscribed to tower_placed/
## tower_removed/tower_destroyed at all — a tower placed via the real
## Mission-Select-routed flow was completely invisible, not even a
## placeholder rect. Wired directly to real per-archetype art
## (tower_instance.gd) rather than reintroducing the ColorRect step the_gap.gd
## has already moved past.
var _tower_visuals: Dictionary = {}  # tower_id(int) -> TowerInstance

## Container for every dynamically spawned 2D visual (TowerInstance,
## ProjectileVisual, placement VFX), kept separate from the static scene nodes.
var _dynamic_visuals_root: Node2D
## Loot gems aim this far above the hero's feet (chest height on screen).
const LOOT_TARGET_CHEST_PX: float = 22.0
## Sell coins burst from about the middle of the tower.
const SELL_COIN_START_HEIGHT_PX: float = 40.0
## Refund of the sale about to be announced by tower_removed, or -1.
var _pending_sell_refund: int = -1

## Supply caches (2026-12-08): cache_id -> its SupplyCacheVisual.
var _supply_cache_visuals: Dictionary[int, SupplyCacheVisual] = {}
## Ambush groups (2026-12-08): the warning marker of the announced ambush.
var _ambush_visual: AmbushWarningVisual = null
## Living scenery (2026-12-10): flocks of birds perched beside the lane.
var _scenery_birds: SceneryBirds = null
## Living scenery (2026-12-11): rabbits and frogs near the map edges.
var _scenery_critters: SceneryCritters = null
## Running monsters (2026-12-29): the dust behind them; lives in the scenery.
var _monster_dust: MonsterDustTrails = null
var _wading_ripples: WadingRipples = null
var _shot_marks: ShotMarks = null
## Path traps (2026-12-13): the mission's trap owner, the trap kind armed in
## the build list (&"" = none; arming one disarms the blueprint and back),
## and trap_id -> its PathTrapVisual.
var _path_traps: PathTraps = null
var _selected_trap_kind: StringName = &""
var _trap_visuals: Dictionary[int, PathTrapVisual] = {}
## Placement range preview (2026-12-14): every tower's range and the overlap
## with the armed blueprint's ghost, under the tower visuals.
var _range_overlay: PlacementRangeOverlay = null
var _reach_overlay: TowerReachOverlay = null
var _constellation: Constellation = null
var _constellation_overlay: ConstellationOverlay = null
## Gamepad building, and the tower or trap last built with it (focused first next time).
var _pad_cursor: PadBuildCursor = null
var _pad_last_choice: StringName = &""
## The ring on the tower A would overcharge during a wave, and that tower's id.
var _pad_target_ring: TowerSelectionRing = null
var _pad_target_id: int = -1


## Half the width of a tower's body for picking it with the mouse, px.
const TOWER_BODY_HALF_WIDTH: float = 24.0


func _ready() -> void:
	_hero.combat_registry = _monster_manager.combat_registry
	_tower_system.combat_registry = _monster_manager.combat_registry
	_monster_manager.tower_threat_source = _tower_system.threat_value
	_monster_manager.tower_element_source = _tower_system.attack_element
	_dynamic_visuals_root = Node2D.new()
	_dynamic_visuals_root.name = "DynamicVisuals"
	_gameplay_root.add_child(_dynamic_visuals_root)
	_range_overlay = PlacementRangeOverlay.new()
	_range_overlay.name = "PlacementRangeOverlay"
	_range_overlay.visible = false
	_dynamic_visuals_root.add_child(_range_overlay)
	_reach_overlay = TowerReachOverlay.new()
	_reach_overlay.name = "TowerReachOverlay"
	_dynamic_visuals_root.add_child(_reach_overlay)
	# Constellations (2027-01-02): towers of one sign in a line, corner or cross.
	_constellation = Constellation.new()
	_constellation.name = "Constellation"
	_gameplay_root.add_child(_constellation)
	_tower_system.constellation = _constellation
	_constellation_overlay = ConstellationOverlay.new()
	_constellation_overlay.name = "ConstellationOverlay"
	_constellation_overlay.constellation = _constellation
	_constellation_overlay.foot_source = _tower_foot
	_dynamic_visuals_root.add_child(_constellation_overlay)
	_setup_pad_cursor()
	# Hero-damage spec §4.4: mirrors the_gap.gd's identical injection.
	($GameplayRoot/DamageStatus as DamageStatus).set_hero_stats(_hero)
	# Wind-up presentation spec §3: Hero-side combat feedback (flash, vignette, death sequence).
	var hero_feedback := HeroFeedback.new()
	hero_feedback.name = "HeroFeedback"
	hero_feedback.setup(_hero, _monster_manager.get_monster_world_position)
	# Impact pass: one owner for screen shake and hit stop (heavy hits, elite/boss kills, Hero big hits).
	var impact := ImpactFeedback.new()
	impact.name = "ImpactFeedback"
	impact.setup(_camera, _monster_manager.get_monster_max_hp)
	_gameplay_root.add_child(impact)
	# Boss entrance: the camera eases in on a spawning boss while its name card plays.
	var boss_entrance := BossEntranceCamera.new()
	boss_entrance.name = "BossEntranceCamera"
	boss_entrance.setup(_camera)
	_gameplay_root.add_child(boss_entrance)
	# The kill that wins the mission: slow motion and a close-up.
	var final_kill := FinalKillMoment.new()
	final_kill.name = "FinalKillMoment"
	final_kill.setup(impact, boss_entrance)
	_gameplay_root.add_child(final_kill)
	var wave_pressure := WavePressure.new()
	wave_pressure.name = "WavePressure"
	wave_pressure.monster_manager = _monster_manager
	_gameplay_root.add_child(wave_pressure)
	hero_feedback.set_impact(impact)
	_gameplay_root.add_child(hero_feedback)
	# Gridless ranges (option C, ADR-0005 amendment 2026-11-04): range, splash,
	# aura and reveal checks measure true positions, not cell centres.
	_tower_system.monster_position_source = _monster_manager.get_monster_world_position
	_tower_system.monster_lead_source = _monster_manager.predict_monster_world_position
	_tower_system.hero_position_source = _hero_world_position
	_monster_manager.hero_position_source = _hero_world_position
	_monster_manager.hero_invulnerable_source = _hero.is_invulnerable
	_hero.monster_position_source = _monster_manager.get_monster_world_position
	# Burrowers (2026-12-07): nobody targets a monster while it is underground.
	_tower_system.monster_targetable_source = _monster_manager.is_monster_targetable
	_hero.monster_targetable_source = _monster_manager.is_monster_targetable
	# Saboteurs (2026-12-07): they jam the nearest tower in reach.
	_monster_manager.tower_sabotage_sink = _tower_system.sabotage_nearest_tower
	# Siege breakers (2026-12-18): they slam the nearest tower in reach.
	_monster_manager.tower_siege_sink = _tower_system.siege_tower
	# Boss Wrath (2026-12-23): smashes the towers around the boss.
	_monster_manager.tower_smash_sink = _tower_system.smash_towers
	# Detection towers (2026-12-18): the Seer's Lantern reveals stealthed monsters.
	_monster_manager.stealth_detection_source = _tower_system.is_detected
	# Boss towers (2026-12-27): the executioner's axe picks and finishes the weak.
	_monster_manager.finish_below_source = _tower_system.finish_below
	_tower_system.monster_health_source = _monster_manager.get_monster_health_share
	_tower_system.monster_trail_source = _monster_manager.get_monster_trail
	_tower_system.monster_swallow_sink = _monster_manager.swallow
	_tower_system.shadow_bind_sink = _monster_manager.bind_shadows
	_tower_system.road_wall_sink = _monster_manager.raise_wall
	# Between-wave boons (wave-boons spec 2026-12-07): towers read the picks;
	# the HUD's BoonPickPanel finds it via MissionBoons.GROUP_NAME.
	var mission_boons := MissionBoons.new()
	mission_boons.name = "MissionBoons"
	_gameplay_root.add_child(mission_boons)
	_tower_system.boons = mission_boons
	mission_boons.hero = _hero
	# Wave dares (2027-01-02): after the boons, so a prize waits behind the wave's own offer.
	var wave_dares := WaveDares.new()
	wave_dares.name = "WaveDares"
	wave_dares.boons = mission_boons
	_gameplay_root.add_child(wave_dares)
	# Mission events slice 1 (2026-12-08): supply caches the hero walks over.
	var supply_caches := SupplyCaches.new()
	supply_caches.name = "SupplyCaches"
	supply_caches.hero_position_source = _hero_world_position
	supply_caches.hero_heal_sink = _hero.apply_heal
	supply_caches.hero_max_hp_source = _hero.get_max_hp
	supply_caches.hero_current_hp_source = _hero.get_current_hp
	_gameplay_root.add_child(supply_caches)
	# Throwable bombs (2026-12-24): each opened cache holds one.
	_hero_bombs = HeroBombs.new()
	_hero_bombs.name = "HeroBombs"
	_hero_bombs.monster_manager = _monster_manager
	_hero_bombs.hero_position_source = _living_hero_position
	_gameplay_root.add_child(_hero_bombs)
	# Rubble piles (2026-12-25): cleared with the repair key or a bomb.
	var rubble_piles := RubblePiles.new()
	rubble_piles.name = "RubblePiles"
	_gameplay_root.add_child(rubble_piles)
	# Forked lanes (2026-12-25): a key or a click on the signpost flips the switch.
	_lane_switch = LaneSwitch.new()
	_lane_switch.name = "LaneSwitch"
	_gameplay_root.add_child(_lane_switch)
	# Escort missions (2026-12-25): the caravan travels up the lane, a leg per wave.
	_escort_caravan = EscortCaravan.new()
	_escort_caravan.name = "EscortCaravan"
	_escort_caravan.monster_manager = _monster_manager
	_gameplay_root.add_child(_escort_caravan)
	_lane_switch.blocked_source = _escort_caravan.is_in_fork
	# Two-gate missions (2026-12-26): which gate each monster goes for, and how both hold.
	var two_gates := TwoGates.new()
	two_gates.name = "TwoGates"
	two_gates.monster_manager = _monster_manager
	_gameplay_root.add_child(two_gates)
	# Bonus objective (2026-12-26): follows it and pays on a win.
	var objectives := MissionObjectives.new()
	objectives.name = "MissionObjectives"
	_gameplay_root.add_child(objectives)
	# War totems (2027-01-03): the enemy strengthens its monsters beside the lane until the hero breaks it.
	var war_totems := WarTotems.new()
	war_totems.name = "WarTotems"
	war_totems.monster_manager = _monster_manager
	war_totems.tower_system = _tower_system
	_gameplay_root.add_child(war_totems)
	# Captives (2027-01-03): kill the monster that drags a villager and they man a tower.
	_captives = Captives.new()
	_captives.name = "Captives"
	_captives.monster_manager = _monster_manager
	_captives.tower_system = _tower_system
	_gameplay_root.add_child(_captives)
	_captive_view = CaptiveView.new()
	_captive_view.name = "CaptiveView"
	_captive_view.setup(_captives, _monster_manager)
	_dynamic_visuals_root.add_child(_captive_view)
	# Repairing towers (2026-12-24): hold the key beside a damaged tower.
	var hero_repair := HeroRepair.new()
	hero_repair.name = "HeroRepair"
	hero_repair.hero = _hero
	hero_repair.tower_system = _tower_system
	hero_repair.rubble = rubble_piles
	hero_repair.caravan = _escort_caravan
	hero_repair.totems = war_totems
	_gameplay_root.add_child(hero_repair)
	# Taunt (2026-12-24): the key pulls the monsters around onto the hero.
	_hero_taunt = HeroTaunt.new()
	_hero_taunt.name = "HeroTaunt"
	_hero_taunt.hero = _hero
	_hero_taunt.monster_manager = _monster_manager
	_gameplay_root.add_child(_hero_taunt)
	# Menagerie companion (2026-12-24): one owned creature follows the hero.
	var companion := MissionCompanion.new()
	companion.name = "MissionCompanion"
	companion.monster_manager = _monster_manager
	companion.hero_position_source = _living_hero_position
	companion.tower_at_source = func(at: Vector2) -> bool: return GGrid.get_occupant(GGrid.world_to_cell(at)) != -1
	companion.hero_heal_sink = _hero.apply_heal
	companion.hero_max_hp_source = _hero.get_max_hp
	companion.tower_rally_sink = _tower_system.rally_towers
	_companion_view = CompanionView.new()
	_companion_view.name = "CompanionView"
	_companion_view.setup(companion)
	_dynamic_visuals_root.add_child(_companion_view)
	_gameplay_root.add_child(companion)
	# Path traps (2026-12-13): traps laid on lane cells between waves.
	_path_traps = PathTraps.new()
	_path_traps.name = "PathTraps"
	_path_traps.monster_manager = _monster_manager
	_gameplay_root.add_child(_path_traps)
	# Mission events slice 2 (2026-12-08): ambush packs from the map edge.
	var ambush_groups := AmbushGroups.new()
	ambush_groups.name = "AmbushGroups"
	_gameplay_root.add_child(ambush_groups)
	# Map hazard (2026-12-25): boulders roll up the lane on the hill maps.
	_rolling_boulders = RollingBoulders.new()
	_rolling_boulders.name = "RollingBoulders"
	_rolling_boulders.monster_manager = _monster_manager
	_rolling_boulders.hero_position_source = _living_hero_position
	_rolling_boulders.hero_max_hp_source = _hero.get_max_hp
	_rolling_boulders.hero_invulnerable_source = _hero.is_invulnerable
	_gameplay_root.add_child(_rolling_boulders)
	# Map hazard (2026-12-25): vents on the lane erupt on the volcanic maps.
	_lava_vents = LavaVents.new()
	_lava_vents.name = "LavaVents"
	_lava_vents.monster_manager = _monster_manager
	_lava_vents.hero_position_source = _living_hero_position
	_lava_vents.hero_max_hp_source = _hero.get_max_hp
	_lava_vents.hero_invulnerable_source = _hero.is_invulnerable
	_gameplay_root.add_child(_lava_vents)
	# Map hazard (2026-12-25): the rivers flood the lane on The Mirefen.
	var rising_water := RisingWater.new()
	rising_water.name = "RisingWater"
	rising_water.monster_manager = _monster_manager
	_gameplay_root.add_child(rising_water)
	# Night missions (2026-12-25): towers only shoot what some light reaches.
	_night_lights = NightLights.new()
	_night_lights.name = "NightLights"
	_night_lights.monster_manager = _monster_manager
	_night_lights.tower_system = _tower_system
	_night_lights.hero_position_source = _living_hero_position
	_night_lights.caravan_position_source = _escort_caravan.get_position
	_gameplay_root.add_child(_night_lights)
	_tower_system.monster_in_dark_source = _night_lights.is_in_dark
	_night_overlay = NightOverlay.new()
	_night_overlay.name = "NightOverlay"
	_night_overlay.setup(_night_lights, _monster_manager, _terrain_lift)
	_dynamic_visuals_root.add_child(_night_overlay)
	# Fast-forward (1x/2x/3x); the HUD's speed button finds it via GameSpeed.GROUP_NAME.
	var game_speed := GameSpeed.new()
	game_speed.name = "GameSpeed"
	add_child(game_speed)
	# Mission outcome screen spec §4: the scene owns the mission-end exit (victory/defeat panel).
	var outcome_screen: MissionOutcomeScreen = (load("res://src/presentation/mission_outcome/MissionOutcomeScreen.tscn") as PackedScene).instantiate() as MissionOutcomeScreen
	outcome_screen.name = "MissionOutcomeScreen"
	self.add_child(outcome_screen)
	_gameplay_root.visible = false
	_hud.visible = false
	_gameplay_root.set_process(false)
	_gameplay_root.set_physics_process(false)

	GEventBus.grid_initialized.connect(_on_grid_initialized)
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.monster_spawned.connect(_on_monster_spawned)
	GEventBus.endless_wave_started.connect(_on_endless_wave_started)
	GEventBus.tower_blueprint_selected.connect(_on_tower_blueprint_selected)
	GEventBus.tower_placed.connect(_on_tower_placed)
	GEventBus.tower_removed.connect(_on_tower_removed)
	GEventBus.resources_changed.connect(_on_resources_changed_for_sell)
	GEventBus.tower_destroyed.connect(_on_tower_destroyed)
	GEventBus.tower_projectile_fired.connect(_on_tower_projectile_fired)
	GEventBus.tower_chain_arced.connect(_on_tower_chain_arced)
	GEventBus.tower_quaked.connect(_on_tower_quaked)
	GEventBus.tower_boulder_thrown.connect(_on_tower_boulder_thrown)
	GEventBus.tower_spirits_changed.connect(_on_tower_spirits_changed)
	GEventBus.tower_spirits_loosed.connect(_on_tower_spirits_loosed)
	GEventBus.tower_moth_hatched.connect(_on_tower_moth_hatched)
	GEventBus.tower_moth_bit.connect(_on_tower_moth_bit)
	GEventBus.tower_tongue_lashed.connect(_on_tower_tongue_lashed)
	GEventBus.monster_spat.connect(_on_monster_spat)
	GEventBus.tower_eggs_changed.connect(_on_tower_eggs_changed)
	GEventBus.tower_hatchling_sent.connect(_on_tower_hatchling_sent)
	GEventBus.tower_hatchling_bit.connect(_on_tower_hatchling_bit)
	GEventBus.shadows_bound.connect(_on_shadows_bound)
	GEventBus.road_wall_raised.connect(_on_road_wall_raised)
	GEventBus.toadstool_sprouted.connect(_on_toadstool_sprouted)
	GEventBus.prism_ray_lit.connect(_on_prism_ray_lit)
	GEventBus.rift_opened.connect(_on_rift_opened)
	GEventBus.monster_finished.connect(_on_monster_finished)
	GEventBus.elemental_reaction.connect(_on_elemental_reaction)
	GEventBus.tower_damaged.connect(_on_tower_damaged)
	GEventBus.tower_repaired.connect(_on_tower_repaired)
	GEventBus.tower_jam_shortened.connect(_on_tower_jam_shortened)
	GEventBus.hero_repair_target_changed.connect(_on_hero_repair_target_changed)
	GEventBus.tower_wave_summary.connect(_on_tower_wave_summary)
	GEventBus.tower_sabotaged.connect(_on_tower_sabotaged)
	GEventBus.tower_besieged.connect(_on_tower_besieged)
	GEventBus.gold_stolen.connect(_on_thief_gold_burst)
	GEventBus.stolen_gold_recovered.connect(_on_thief_gold_burst)
	GEventBus.tower_inspected.connect(_on_tower_inspected)
	GEventBus.crew_send_requested.connect(_on_crew_send_requested)
	GEventBus.hero_dashed.connect(_on_hero_dashed)
	GEventBus.hero_skill_cast.connect(_on_hero_skill_cast)
	GEventBus.wave_started.connect(_on_wave_started)
	GEventBus.hero_combo_struck.connect(_on_hero_combo_struck)
	GEventBus.hero_bolt_shot.connect(_on_hero_bolt_shot)
	GEventBus.hero_stance_changed.connect(_on_hero_stance_changed)
	GEventBus.hero_leveled_up.connect(_on_hero_leveled_up)
	GEventBus.hero_ultimate_unleashed.connect(_on_hero_ultimate_unleashed)
	GEventBus.hero_taunted.connect(_on_hero_taunted)
	GEventBus.hero_emoted.connect(_on_hero_emoted)
	GEventBus.hero_rolled.connect(_on_hero_rolled)
	GEventBus.hero_sprint_changed.connect(_on_hero_sprint_changed)
	GEventBus.hero_dodged_blow.connect(_on_hero_dodged_blow)
	GEventBus.hero_bomb_thrown.connect(_on_hero_bomb_thrown)
	GEventBus.hero_bomb_exploded.connect(_on_hero_bomb_exploded)
	GEventBus.hero_ward_planted.connect(_on_hero_ward_planted)
	GEventBus.supply_cache_dropped.connect(_on_supply_cache_dropped)
	GEventBus.supply_cache_collected.connect(_on_supply_cache_collected)
	GEventBus.supply_cache_expired.connect(_on_supply_cache_expired)
	GEventBus.loot_dropped.connect(_on_loot_dropped)
	GEventBus.boss_chest_dropped.connect(_on_boss_chest_dropped)
	GEventBus.ambush_announced.connect(_on_ambush_announced)
	GEventBus.ambush_sprung.connect(_on_ambush_sprung)
	GEventBus.ambush_cancelled.connect(_on_ambush_cancelled)
	GEventBus.boulder_announced.connect(_on_boulder_announced)
	GEventBus.boulder_released.connect(_on_boulder_released)
	GEventBus.boulder_struck.connect(_on_boulder_struck)
	GEventBus.boulder_ended.connect(_on_boulder_ended)
	GEventBus.lava_vents_opened.connect(_on_lava_vents_opened)
	GEventBus.lava_vents_warned.connect(_on_lava_vents_warned)
	GEventBus.lava_vents_erupted.connect(_on_lava_vents_erupted)
	GEventBus.lava_vents_cooled.connect(_on_lava_vents_cooled)
	GEventBus.flood_warned.connect(_on_flood_warned)
	GEventBus.flood_risen.connect(_on_flood_risen)
	GEventBus.flood_receded.connect(_on_flood_receded)
	GEventBus.flood_doused.connect(_on_flood_doused)
	GEventBus.rubble_placed.connect(_on_rubble_placed)
	GEventBus.rubble_struck.connect(_on_rubble_struck)
	GEventBus.rubble_cleared.connect(_on_rubble_cleared)
	GEventBus.hero_rubble_target_changed.connect(_on_hero_rubble_target_changed)
	GEventBus.war_totem_rose.connect(_on_war_totem_rose)
	GEventBus.war_totem_struck.connect(_on_war_totem_struck)
	GEventBus.war_totem_gripped.connect(_on_war_totem_gripped)
	GEventBus.war_totems_bound.connect(_on_war_totems_bound)
	GEventBus.war_totem_fell.connect(_on_war_totem_fell)
	GEventBus.war_totem_stood_up.connect(_on_war_totem_stood_up)
	GEventBus.war_totem_ended.connect(_on_war_totem_ended)
	GEventBus.hero_war_totem_in_reach_changed.connect(_on_hero_war_totem_in_reach_changed)
	GEventBus.gates_placed.connect(_on_gates_placed)
	GEventBus.gate_marked.connect(_on_gate_marked)
	GEventBus.boss_phase_changed.connect(_on_boss_phase_changed)
	GEventBus.gate_strength_changed.connect(_on_gate_strength_changed)
	GEventBus.gate_lost.connect(_on_gate_lost)
	GEventBus.gate_reached.connect(_on_gate_reached)
	GEventBus.endless_gate_changed.connect(_on_endless_gate_changed)
	GEventBus.caravan_set_out.connect(_on_caravan_set_out)
	GEventBus.caravan_strength_changed.connect(_on_caravan_strength_changed)
	GEventBus.caravan_lost.connect(_on_caravan_lost)
	GEventBus.caravan_delivered.connect(_on_caravan_delivered)
	GEventBus.hero_caravan_in_reach_changed.connect(_on_hero_caravan_in_reach_changed)
	GEventBus.lane_fork_placed.connect(_on_lane_fork_placed)
	GEventBus.lane_switched.connect(_on_lane_switched)
	GEventBus.lane_switch_denied.connect(_on_lane_switch_denied)
	GEventBus.lane_brambles_changed.connect(_on_lane_brambles_changed)
	GEventBus.tower_aura_pulse.connect(_on_tower_aura_pulse)
	GEventBus.pre_placement_perk_activated.connect(_on_pre_placement_perk_activated)
	GEventBus.tower_ranked_up.connect(_on_tower_ranked_up)
	GEventBus.tower_specialized.connect(_on_tower_specialized)
	GEventBus.tower_overcharged.connect(_on_tower_overcharged)
	GEventBus.trap_selected.connect(_on_trap_selected)
	GEventBus.trap_placed.connect(_on_trap_placed)
	GEventBus.trap_triggered.connect(_on_trap_triggered)
	GEventBus.trap_removed.connect(_on_trap_removed)
	GEventBus.tower_overcharge_denied.connect(_on_tower_overcharge_denied)
	GEventBus.monster_died.connect(_on_monster_died)
	GEventBus.monsters_died_batch.connect(_on_monsters_died_batch)


func _exit_tree() -> void:
	GEventBus.grid_initialized.disconnect(_on_grid_initialized)
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.monster_spawned.disconnect(_on_monster_spawned)
	GEventBus.endless_wave_started.disconnect(_on_endless_wave_started)
	GEventBus.tower_blueprint_selected.disconnect(_on_tower_blueprint_selected)
	GEventBus.tower_placed.disconnect(_on_tower_placed)
	GEventBus.tower_removed.disconnect(_on_tower_removed)
	GEventBus.resources_changed.disconnect(_on_resources_changed_for_sell)
	GEventBus.tower_destroyed.disconnect(_on_tower_destroyed)
	GEventBus.tower_projectile_fired.disconnect(_on_tower_projectile_fired)
	GEventBus.tower_chain_arced.disconnect(_on_tower_chain_arced)
	GEventBus.tower_quaked.disconnect(_on_tower_quaked)
	GEventBus.tower_boulder_thrown.disconnect(_on_tower_boulder_thrown)
	GEventBus.tower_spirits_changed.disconnect(_on_tower_spirits_changed)
	GEventBus.tower_spirits_loosed.disconnect(_on_tower_spirits_loosed)
	GEventBus.tower_moth_hatched.disconnect(_on_tower_moth_hatched)
	GEventBus.tower_moth_bit.disconnect(_on_tower_moth_bit)
	GEventBus.tower_tongue_lashed.disconnect(_on_tower_tongue_lashed)
	GEventBus.monster_spat.disconnect(_on_monster_spat)
	GEventBus.tower_eggs_changed.disconnect(_on_tower_eggs_changed)
	GEventBus.tower_hatchling_sent.disconnect(_on_tower_hatchling_sent)
	GEventBus.tower_hatchling_bit.disconnect(_on_tower_hatchling_bit)
	GEventBus.shadows_bound.disconnect(_on_shadows_bound)
	GEventBus.road_wall_raised.disconnect(_on_road_wall_raised)
	GEventBus.toadstool_sprouted.disconnect(_on_toadstool_sprouted)
	GEventBus.prism_ray_lit.disconnect(_on_prism_ray_lit)
	GEventBus.rift_opened.disconnect(_on_rift_opened)
	GEventBus.monster_finished.disconnect(_on_monster_finished)
	GEventBus.elemental_reaction.disconnect(_on_elemental_reaction)
	GEventBus.tower_damaged.disconnect(_on_tower_damaged)
	GEventBus.tower_repaired.disconnect(_on_tower_repaired)
	GEventBus.tower_jam_shortened.disconnect(_on_tower_jam_shortened)
	GEventBus.hero_repair_target_changed.disconnect(_on_hero_repair_target_changed)
	GEventBus.tower_wave_summary.disconnect(_on_tower_wave_summary)
	GEventBus.tower_sabotaged.disconnect(_on_tower_sabotaged)
	GEventBus.tower_besieged.disconnect(_on_tower_besieged)
	GEventBus.gold_stolen.disconnect(_on_thief_gold_burst)
	GEventBus.stolen_gold_recovered.disconnect(_on_thief_gold_burst)
	GEventBus.tower_inspected.disconnect(_on_tower_inspected)
	GEventBus.crew_send_requested.disconnect(_on_crew_send_requested)
	GEventBus.hero_dashed.disconnect(_on_hero_dashed)
	GEventBus.hero_skill_cast.disconnect(_on_hero_skill_cast)
	GEventBus.wave_started.disconnect(_on_wave_started)
	GEventBus.hero_combo_struck.disconnect(_on_hero_combo_struck)
	GEventBus.hero_bolt_shot.disconnect(_on_hero_bolt_shot)
	GEventBus.hero_stance_changed.disconnect(_on_hero_stance_changed)
	GEventBus.hero_leveled_up.disconnect(_on_hero_leveled_up)
	GEventBus.hero_ultimate_unleashed.disconnect(_on_hero_ultimate_unleashed)
	GEventBus.hero_taunted.disconnect(_on_hero_taunted)
	GEventBus.hero_emoted.disconnect(_on_hero_emoted)
	GEventBus.hero_rolled.disconnect(_on_hero_rolled)
	GEventBus.hero_sprint_changed.disconnect(_on_hero_sprint_changed)
	GEventBus.hero_dodged_blow.disconnect(_on_hero_dodged_blow)
	GEventBus.hero_bomb_thrown.disconnect(_on_hero_bomb_thrown)
	GEventBus.hero_bomb_exploded.disconnect(_on_hero_bomb_exploded)
	GEventBus.hero_ward_planted.disconnect(_on_hero_ward_planted)
	GEventBus.supply_cache_dropped.disconnect(_on_supply_cache_dropped)
	GEventBus.supply_cache_collected.disconnect(_on_supply_cache_collected)
	GEventBus.supply_cache_expired.disconnect(_on_supply_cache_expired)
	GEventBus.loot_dropped.disconnect(_on_loot_dropped)
	GEventBus.boss_chest_dropped.disconnect(_on_boss_chest_dropped)
	GEventBus.ambush_announced.disconnect(_on_ambush_announced)
	GEventBus.ambush_sprung.disconnect(_on_ambush_sprung)
	GEventBus.ambush_cancelled.disconnect(_on_ambush_cancelled)
	GEventBus.boulder_announced.disconnect(_on_boulder_announced)
	GEventBus.boulder_released.disconnect(_on_boulder_released)
	GEventBus.boulder_struck.disconnect(_on_boulder_struck)
	GEventBus.boulder_ended.disconnect(_on_boulder_ended)
	GEventBus.lava_vents_opened.disconnect(_on_lava_vents_opened)
	GEventBus.lava_vents_warned.disconnect(_on_lava_vents_warned)
	GEventBus.lava_vents_erupted.disconnect(_on_lava_vents_erupted)
	GEventBus.lava_vents_cooled.disconnect(_on_lava_vents_cooled)
	GEventBus.flood_warned.disconnect(_on_flood_warned)
	GEventBus.flood_risen.disconnect(_on_flood_risen)
	GEventBus.flood_receded.disconnect(_on_flood_receded)
	GEventBus.flood_doused.disconnect(_on_flood_doused)
	GEventBus.rubble_placed.disconnect(_on_rubble_placed)
	GEventBus.rubble_struck.disconnect(_on_rubble_struck)
	GEventBus.rubble_cleared.disconnect(_on_rubble_cleared)
	GEventBus.hero_rubble_target_changed.disconnect(_on_hero_rubble_target_changed)
	GEventBus.war_totem_rose.disconnect(_on_war_totem_rose)
	GEventBus.war_totem_struck.disconnect(_on_war_totem_struck)
	GEventBus.war_totem_gripped.disconnect(_on_war_totem_gripped)
	GEventBus.war_totems_bound.disconnect(_on_war_totems_bound)
	GEventBus.war_totem_fell.disconnect(_on_war_totem_fell)
	GEventBus.war_totem_stood_up.disconnect(_on_war_totem_stood_up)
	GEventBus.war_totem_ended.disconnect(_on_war_totem_ended)
	GEventBus.hero_war_totem_in_reach_changed.disconnect(_on_hero_war_totem_in_reach_changed)
	GEventBus.gates_placed.disconnect(_on_gates_placed)
	GEventBus.gate_marked.disconnect(_on_gate_marked)
	GEventBus.boss_phase_changed.disconnect(_on_boss_phase_changed)
	GEventBus.gate_strength_changed.disconnect(_on_gate_strength_changed)
	GEventBus.gate_lost.disconnect(_on_gate_lost)
	GEventBus.gate_reached.disconnect(_on_gate_reached)
	GEventBus.endless_gate_changed.disconnect(_on_endless_gate_changed)
	GEventBus.caravan_set_out.disconnect(_on_caravan_set_out)
	GEventBus.caravan_strength_changed.disconnect(_on_caravan_strength_changed)
	GEventBus.caravan_lost.disconnect(_on_caravan_lost)
	GEventBus.caravan_delivered.disconnect(_on_caravan_delivered)
	GEventBus.hero_caravan_in_reach_changed.disconnect(_on_hero_caravan_in_reach_changed)
	GEventBus.lane_fork_placed.disconnect(_on_lane_fork_placed)
	GEventBus.lane_switched.disconnect(_on_lane_switched)
	GEventBus.lane_switch_denied.disconnect(_on_lane_switch_denied)
	GEventBus.lane_brambles_changed.disconnect(_on_lane_brambles_changed)
	GEventBus.tower_aura_pulse.disconnect(_on_tower_aura_pulse)
	GEventBus.pre_placement_perk_activated.disconnect(_on_pre_placement_perk_activated)
	GEventBus.tower_ranked_up.disconnect(_on_tower_ranked_up)
	GEventBus.tower_specialized.disconnect(_on_tower_specialized)
	GEventBus.tower_overcharged.disconnect(_on_tower_overcharged)
	GEventBus.trap_selected.disconnect(_on_trap_selected)
	GEventBus.trap_placed.disconnect(_on_trap_placed)
	GEventBus.trap_triggered.disconnect(_on_trap_triggered)
	GEventBus.trap_removed.disconnect(_on_trap_removed)
	GEventBus.tower_overcharge_denied.disconnect(_on_tower_overcharge_denied)
	GEventBus.monster_died.disconnect(_on_monster_died)
	GEventBus.monsters_died_batch.disconnect(_on_monsters_died_batch)


## Real bug fix, 2026-08-09 — see grid_initialized's own doc comment
## (event_bus.gd) for the full ordering race this closes: camera position/
## zoom and GridVisual.configure() used to run inside _on_mission_launched
## below, but mission_launched's subscriber order always ran WaveManager's
## synchronous templates_ready -> route-render cascade BEFORE this scene's
## own handler, so every Planning Cluster screen-space overlay (route line,
## blocked-cell markers, boss-lane telegraph) computed its position against
## a camera still at its Node defaults. grid_initialized fires before
## mission_launched at every call site, closing the gap structurally.
func _on_grid_initialized(cols: int, rows: int, cell_size: float) -> void:
	if _grid_visual.has_method(&"configure"):
		var cells: Dictionary = {}
		for row: int in range(rows):
			for col: int in range(cols):
				var cell := Vector2i(col, row)
				cells[cell] = GGrid.get_cell_type(cell)
		# Per-mission terrain/prop flavour (2026-08-15): _current_mission_id
		# is already set by the time GGrid.initialize() (and therefore this
		# handler) runs -- confirm_launch()/retry_current_mission() both set
		# it before calling GGrid.initialize(), which is what synchronously
		# fires grid_initialized. Direct Autoload call, matches this file's
		# own established ADR-0020 Criterion A/B precedent elsewhere.
		_grid_visual.call(&"configure", cols, rows, cell_size, cells, GMissionSelect.get_current_mission_id())
	else:
		push_error("[MissionScene] GridVisual node has no configure() method — grid will not render.")

	# UX overhaul 2026-10-09: the map is fitted ("contain") into the space
	# between the HUD's two side panels, so no HUD element covers a cell.
	# Mission grids are 4:3 to match that 960x720 area exactly.
	var map_size := Vector2(cols * cell_size, rows * cell_size)
	var play_area: Vector2 = get_viewport().get_visible_rect().size - Vector2(2.0 * MissionHud.SIDE_PANEL_WIDTH, 0.0)
	var fit: float = minf(play_area.x / map_size.x, play_area.y / map_size.y)
	_camera.position = map_size / 2.0
	_camera.zoom = Vector2(fit, fit)
	_build_scenery(cols, rows, cell_size)
	_spawn_scenery_birds()


## ADR-0042 HD-2D scenery: 3D ground/grass/trees/props for the current
## mission, rendered under the unchanged 2D gameplay canvas. Looks up
## SCENERY_PROFILE_DIR/<mission_id>_scenery.tres; with no profile the flat 2D
## GridVisual terrain stays. Rebuilt on every grid_initialized (retry or a
## different mission) and kept inactive until mission_launched reveals the
## gameplay subtree, so it never renders behind the Mission Select screen.
func _build_scenery(cols: int, rows: int, cell_size: float) -> void:
	var path: String = SCENERY_PROFILE_DIR + "%s_scenery.tres" % GMissionSelect.get_current_mission_id()
	var profile: Hd2dSceneryProfile = load(path) as Hd2dSceneryProfile if ResourceLoader.exists(path) else null
	if profile == null:
		if _scenery != null:
			_scenery.set_active(false)
		_grid_visual.visible = true
		_monster_manager.scenery = null
		_hero.set_scenery(null)
		_companion_view.set_scenery(null)
		_captive_view.set_scenery(null)
		Hd2dScenery.apply_unit_light(_gameplay_root, Color.WHITE)
		return
	if _scenery == null:
		_scenery = Hd2dScenery.new()
		_scenery.name = "Hd2dScenery"
		_scenery.has_gatehouses = true
		$PresentationRoot3D.add_child(_scenery)
	_scenery.profile = profile
	var cells: Dictionary = {}
	# Terrain (ADR-0044): mirror the grid's hills and water into a config for
	# the smooth surface. A grid without them (e.g. The Gap's direct boot) stays flat.
	var terrain := GridConfig.new()
	terrain.cols = cols
	terrain.rows = rows
	terrain.cell_size = cell_size
	for row: int in range(rows):
		for col: int in range(cols):
			var c := Vector2i(col, row)
			cells[c] = GGrid.get_cell_type(c)
			terrain.cells[c] = cells[c]
			if GGrid.get_height_level(c) > 0:
				terrain.heights[c] = GGrid.get_height_level(c)
			if GGrid.is_water(c):
				terrain.water[c] = true
	_scenery.set_terrain(TerrainSurface.from_config(terrain, TerrainTuning.load_default()))
	_scenery.build(cols, rows, cell_size, cells)
	_scenery.follow_camera(_camera)
	_scenery.set_active(_gameplay_root.visible)
	_grid_visual.visible = false
	_monster_manager.scenery = _scenery  # 3D creatures (ADR-0045)
	_hero.set_scenery(_scenery)
	_companion_view.set_scenery(_scenery)
	_captive_view.set_scenery(_scenery)
	if _monster_dust == null:
		_monster_dust = MonsterDustTrails.new()
		_monster_dust.name = "MonsterDustTrails"
		_monster_dust.setup(_scenery, func() -> Array[MonsterEntity]: return _monster_manager.active_monsters)
		_wading_ripples = WadingRipples.new()
		_wading_ripples.name = "WadingRipples"
		_wading_ripples.setup(_scenery, func() -> Array[MonsterEntity]: return _monster_manager.active_monsters,
				func() -> Array[Vector2]: return [_hero_world_position(), _companion_view.get_walking_position(),
						_escort_caravan.get_position()])
		_shot_marks = ShotMarks.new()
		_shot_marks.name = "ShotMarks"
		_shot_marks.setup(_scenery)
	else:
		_monster_dust.reset()
		_wading_ripples.reset()
		_shot_marks.reset()
	Hd2dScenery.apply_unit_light(_gameplay_root, profile.unit_tint)


## Swaps from the Mission Select screen to the live gameplay assembly.
## Grid/camera/GridVisual are already set up by _on_grid_initialized() above
## by the time this fires — this handler only reveals the gameplay subtree
## and positions the Hero, mirroring the_gap.gd's own _ready() assembly.
func _on_mission_launched(_mission_id: String, modifiers: PackedStringArray, difficulty_tier: int) -> void:
	if _mission_select_screen.has_method(&"disconnect_own_subscriptions"):
		_mission_select_screen.disconnect_own_subscriptions()
	_mission_select_screen.visible = false
	_mission_select_screen.set_process_unhandled_input(false)
	_pad_cursor.reset()
	# Who is to be saved must be seen from afar, also in the dark.
	_captive_view.z_index = NightOverlay.OVERLAY_Z + 1 if modifiers.has(NightLights.MODIFIER_ID) else 1

	_gameplay_root.visible = true
	_hud.visible = true
	_gameplay_root.set_process(true)
	_gameplay_root.set_physics_process(true)
	if _scenery != null and not _grid_visual.visible:
		_scenery.set_active(true)
		if modifiers.has(NightLights.MODIFIER_ID):
			_scenery.show_night()

	var spawn_cells: Array[Vector2i] = GGrid.get_spawn_cells()
	_hero.global_position = GGrid.cell_to_world(spawn_cells[0]) if not spawn_cells.is_empty() else Vector2.ZERO
	if not modifiers.has(EscortCaravan.MODIFIER_ID) and is_instance_valid(_caravan_visual):
		_caravan_visual.queue_free()
	_gates_have_strength = not modifiers.has(EscortCaravan.MODIFIER_ID)
	_set_hero_placeholder_stats()
	var reward_multiplier: float = DifficultyRewards.multiplier_for_tier(difficulty_tier) \
			* NightLights.reward_mult_for(modifiers) * EscortCaravan.reward_mult_for(modifiers) \
			* TwoGates.reward_mult_for(modifiers)
	_hero.set_reward_multiplier(reward_multiplier)
	_resource_economy.set_tier_reward_multiplier(reward_multiplier)
	_tier_reward_multiplier = reward_multiplier


## Endless waves pay the hero a share of the usual XP (EndlessTuning.xp_mult).
func _on_endless_wave_started(_wave_number: int, _waves_past: int) -> void:
	var tuning: EndlessTuning = load(EndlessTuning.PATH)
	_hero.set_reward_multiplier(_tier_reward_multiplier * tuning.xp_mult)


## Stopgap, unchanged from the_gap.gd's own identical, already-flagged gap:
## no HeroResource pipeline exists yet to author these values externally.
## Deduplicated 2026-09-17: both this and the_gap.gd's identical method now
## delegate to Hero.apply_placeholder_base_stats() (see its own doc comment)
## instead of each poking _base_stats with its own copy of the literal.
func _set_hero_placeholder_stats() -> void:
	_hero.apply_placeholder_base_stats()
	# Hero Combat & Stats Redesign (2026-09-18), Section 3.4.1 — see
	# the_gap.gd's identical wiring for the full rationale.
	_resource_economy.set_hero_luck_drop_bonus(_hero.get_effective_stat(&"luck"))


## Mirrors the_gap.gd's own identical visual-grouping handler. Player-
## reported 2026-08-16: the flat-colored placeholder ColorRect this handler
## used to attach here was drawn on top of the real, already-wired
## MonsterInstance sprite (MonsterManager._spawn_entity() instances it and
## calls configure() for every spawn, monster_manager.gd:485-487) — the
## player was seeing that opaque square, not a real hitbox (this project has
## no collision-shape debug rendering anywhere). Removed; MonsterManager's
## own presentation layer is the sole visual now.
func _on_monster_spawned(payload: MonsterSpawnedEvent) -> void:
	var entity: MonsterEntity = _monster_manager._entity_lookup.get(payload.entity_id) as MonsterEntity
	if entity == null:
		return
	entity.reparent(_monsters_container)


## GGrid.cell_to_world() returns a cell's CENTER — TowerInstance is a Node2D
## whose Sprite2D is centered on it by construction, so this is the correct
## placement. Footprint >1 (no current blueprint uses one) centers on the
## whole footprint, not just its top-left cell — mirrors the_gap.gd's
## identical handler.
func _on_tower_placed(payload: TowerPlacedEvent) -> void:
	var vis: TowerInstance = TowerInstanceScene.instantiate()
	_dynamic_visuals_root.add_child(vis)
	# Free placement: the square's true centre. make()-built payloads carry none.
	vis.position = payload.world_position if payload.world_position != Vector2.ZERO \
			else GGrid.cell_to_world(payload.grid_position) + Vector2(payload.footprint - Vector2i.ONE) * CELL_SIZE * 0.5
	# state.weapon is already populated in _tower_system.placed_towers by the
	# time tower_placed fires (TowerSystem sets it before emitting) -- same
	# access pattern already used by _on_tower_attacked. Looked up BEFORE
	# configure() (2026-08-17 fix) so the real element can be passed in --
	# see TowerInstance.ELEMENT_TEXTURES's own doc comment for the bug this
	# closes (every elemental tower silently rendered as ice art).
	var state: TowerMissionState = _tower_system.placed_towers.get(payload.tower_id) as TowerMissionState
	var element: String = state.weapon.element if state != null else ""
	# ADR-0043: 3D tower model in the scenery world when this mission has one
	# (no profile -> flat 2D terrain is showing -> 2D tower sprites).
	vis.set_scenery(_scenery if _scenery != null and not _grid_visual.visible else null)
	vis.set_ground_position(vis.position)  # lifts it onto a hill (ADR-0044)
	vis.skin = GTowerSkins.worn(payload.blueprint_id)
	vis.configure(payload.archetype, element, payload.foundation_component_id, payload.weapon_component_id,
			state.foundation.tier if state != null else 1)
	if state != null:
		vis.element = state.weapon.element
		vis.set_idle_ambient(state.weapon.element)
	_tower_visuals[payload.tower_id] = vis
	vis.play_build_animation()
	_spawn_placement_confirm_ripple(vis.position, payload.footprint)


## design/gdd/tower.md "Placement Confirmed" Visual/Audio Requirements: "Ghost
## solidifies to full opacity with a brief outward scale ripple on footprint
## cells (~0.3s). Tower immediately enters IDLE appearance." The IDLE
## appearance half is already satisfied by `vis` itself appearing
## immediately above — this only adds the ripple. Reuses AoeRingVisual (the
## same "expanding ring" shape as the AoE detonation/aura pulse VFX) at a
## shorter, configurable duration rather than building a distinct node.
func _spawn_placement_confirm_ripple(world_position: Vector2, footprint: Vector2i) -> void:
	var ripple: Node2D = AoeRingVisualScene.instantiate()
	_dynamic_visuals_root.add_child(ripple)
	ripple.global_position = world_position
	var radius: float = maxf(footprint.x, footprint.y) * CELL_SIZE * 0.6
	ripple.configure(radius, PLACEMENT_CONFIRM_COLOR, "", PLACEMENT_CONFIRM_DURATION)


## design/gdd/tower.md "Tower Voluntarily Removed": calm dissolve, no debris,
## no flash — TowerInstance animates and frees itself; see
## play_remove_animation()'s own doc comment.
func _on_tower_removed(tower_id: int, _grid_position: Vector2i, _archetype: String, _constellation_eligibility_tag: String) -> void:
	var refund: int = _pending_sell_refund
	_pending_sell_refund = -1
	var vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
	if vis == null:
		return
	_tower_visuals.erase(tower_id)
	if refund >= 0:
		_spawn_sell_coins(vis, refund)
	vis.play_remove_animation()


## Sell (2026-12-10): TowerSystem.sell_tower emits resources_changed(refund,
## &"tower_sold") right before tower_removed; the refund is held for the coin
## burst. Removals without it (mission reset) get no coins.
func _on_resources_changed_for_sell(gold: int, source: StringName) -> void:
	if source == TowerSystem.SOLD_SOURCE:
		_pending_sell_refund = gold


## Thieves (2026-12-16): a coin burst where a thief grabs gold at the gate
## and again where it drops it back when killed.
func _on_thief_gold_burst(entity_id: int, amount: int, world_position: Vector2) -> void:
	var fx := CoinBurst.new()
	_dynamic_visuals_root.add_child(fx)
	fx.global_position = world_position
	fx.setup(amount, SELL_COIN_START_HEIGHT_PX * 0.5, entity_id)


func _spawn_sell_coins(vis: TowerInstance, refund: int) -> void:
	var fx := CoinBurst.new()
	_dynamic_visuals_root.add_child(fx)
	fx.global_position = vis.global_position
	fx.setup(refund, SELL_COIN_START_HEIGHT_PX, vis.get_instance_id())


## design/gdd/tower.md "Tower DESTROYED (Terminal)": the sudden/violent
## counterpart to voluntary removal — red flash then an archetype-appropriate
## particle burst (TowerDestroyVFX). The TowerInstance itself is freed
## immediately (no lingering wreckage on the grid — GDD step 3, "no visual
## remnant on cells") and the VFX node spawns in its place. footprint size is
## approximated at one cell (CELL_SIZE) — no current blueprint uses a
## footprint larger than 1x1 (see tower_placed's own precedent for this
## simplification), and the destroyed-event payload carries occupied cells,
## not a footprint size, so there is nothing more precise to read here anyway.
func _on_tower_destroyed(tower_id: int, _grid_position: Vector2i, archetype: String,
		_footprint: Array, _constellation_eligibility_tag: String) -> void:
	var vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
	if vis == null:
		return
	_tower_visuals.erase(tower_id)
	var vfx: Node2D = TowerDestroyVFXScene.instantiate()
	_dynamic_visuals_root.add_child(vfx)
	vfx.global_position = vis.global_position
	vfx.configure(archetype, vis.element, Vector2(CELL_SIZE, CELL_SIZE))
	vis.queue_free()


## Visual-only first pass (design/gdd/tower.md "Projectile Types"): spawns a
## purely cosmetic flight-path visual, colored/shaped by the firing tower's
## archetype and WeaponComponent.projectile_type. Does not gate or delay
## damage — damage_status.gd's existing one-frame resolution is unchanged.
## Support archetype towers never fire a projectile (Rule 5a — they emit
## tower_aura_pulse instead), so are skipped here. BALLISTIC weapons with a
## nonzero aoe_radius_cells also get a ground-plane detonation ring on
## arrival ("AoE Detonation" section) — ProjectileVisual spawns that itself
## once the flight completes.
##
## ADR-0019 fix (2026-08-24): moved here from _on_tower_attacked(), which
## used to carry both this fire-time cosmetic work AND the damage-arrival
## signal in one event fired at the same (unconditionally immediate) moment.
## Now that HOMING/BALLISTIC weapons have a real flight delay, those two
## concerns need two different events — this one still fires the instant the
## shot leaves the tower (so the tower's own recoil/punch animation and the
## cosmetic projectile sprite are never delayed by the logical flight time),
## while tower_attacked now fires at real arrival. See event_bus.gd's doc
## comments on both signals for the full split rationale. _on_tower_attacked
## itself is gone from this file — nothing else in it needed the signal.
func _on_tower_projectile_fired(tower_id: int, target_monster_id: int, is_armored: bool) -> void:
	var tower_vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
	if tower_vis == null:
		return
	var state: TowerMissionState = _tower_system.placed_towers.get(tower_id) as TowerMissionState
	if state == null or state.foundation.archetype == "support":
		return
	var target: MonsterEntity = _monster_manager._entity_lookup.get(target_monster_id) as MonsterEntity
	if target == null:
		return
	# Attack effects per weapon type (2026-12-08): the shot leaves the crown
	# (upper part of the tower's on-screen bounds) with a style muzzle flash.
	var style: StringName = AttackStyle.resolve(state.foundation.archetype, state.foundation.tier,
			state.weapon.component_id)
	if style == AttackStyle.RAY:  # PrismRayVisual draws it
		tower_vis.play_targeting_orientation(target.global_position, AttackStyle.params(style)["flash"],
				1.0 / state.weapon.attack_speed, target)
		return
	var muzzle: Vector2 = tower_vis.global_position - Vector2(0.0, _muzzle_height(tower_vis))
	var projectile: ProjectileVisual = ProjectileVisualScene.instantiate()
	_dynamic_visuals_root.add_child(projectile)
	var aoe_radius_world: float = WorldRange.radius_px(state.weapon.aoe_radius_cells) if state.weapon.aoe_radius_cells > 0 else 0.0
	projectile.configure(state.foundation.archetype, state.weapon.projectile_type,
			muzzle, target, aoe_radius_world, state.weapon.element, is_armored, style, state.specialization)
	if state.weapon.projectile_type == "BALLISTIC":
		# Lead the shot: the shell lands where the monster will be when the
		# damage lands (the logical flight time), not where it stood.
		var flight: float = ProjectileManager.BASE_FLIGHT_TIME_SEC
		var aim: Vector2 = _monster_manager.predict_monster_world_position(target_monster_id, flight)
		if aim != Vector2.INF:
			projectile.set_ballistic_aim(aim, flight)
	if _shot_marks != null:
		_shot_marks.follow(projectile, state.world_position)
	projectile.landed.connect(_on_shot_landed.bind(projectile))
	var flash := AttackBurstVfx.new()
	flash.name = "MuzzleFlash"
	_dynamic_visuals_root.add_child(flash)
	flash.global_position = muzzle
	flash.setup(style, AttackBurstVfx.Kind.MUZZLE, _resolve_tower_color(state.foundation.archetype, state.weapon.element),
			target.global_position - muzzle)

	# design/gdd/tower.md "Tower TARGETING/ATTACKING States" — both fire from
	# this same event; see TowerInstance's own TARGETING consts for why they
	# can't be triggered any earlier in this codebase's actual state machine.
	var tower_color: Color = _resolve_tower_color(state.foundation.archetype, state.weapon.element)
	tower_vis.play_targeting_orientation(target.global_position, tower_color, 1.0 / state.weapon.attack_speed, target)
	tower_vis.play_attack_punch(tower_color)


## Height of the middle of an ordinary 3D monster's body above its feet.
const BODY_MIDDLE_PX: float = 15.0


## Chain lightning (backlog 2026-12-13): crackling arcs from the first
## target through every monster the shot jumped to. Monsters that are gone
## already are skipped; nothing shows with fewer than two left.
func _on_tower_chain_arced(tower_id: int, entity_ids: PackedInt32Array) -> void:
	var state: TowerMissionState = _tower_system.placed_towers.get(tower_id) as TowerMissionState
	if state == null:
		return
	var fx := ChainLightningVfx.new()
	fx.name = "ChainLightning"
	_dynamic_visuals_root.add_child(fx)
	var points := PackedVector2Array()
	for entity_id: int in entity_ids:
		var monster: MonsterEntity = _monster_manager._entity_lookup.get(entity_id) as MonsterEntity
		if monster != null and is_instance_valid(monster):
			points.append(fx.to_local(_body_middle(monster)))
	fx.setup(points, _resolve_tower_color(state.foundation.archetype, state.weapon.element))


## The middle of a monster's body: a 3D body stands on its position, a flat one is
## centred on it.
static func _body_middle(monster: MonsterEntity) -> Vector2:
	var body: MonsterInstance = monster.monster_instance
	if not is_instance_valid(body) or body.get_model_3d() == null:
		return monster.global_position
	var up: float = BODY_MIDDLE_PX * body.get_body_scale()
	if monster.resource.is_flying():
		up += MonsterInstance.FLY_HEIGHT_PX
	return monster.global_position - Vector2(0.0, up)


## Boss towers (2026-12-27): the maul drops and the ground cracks open around it.
func _on_tower_quaked(tower_id: int, radius: float) -> void:
	var tower_vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
	if tower_vis == null:
		return
	tower_vis.play_attack_punch(TowerQuakeEffect.RING_COLOR)
	var fx := TowerQuakeEffect.new()
	fx.name = "TowerQuakeEffect"
	_dynamic_visuals_root.add_child(fx)
	fx.position = tower_vis.position
	fx.setup(radius)


## How far over its foot a tower's shots leave it (screen px).
func _muzzle_height(tower_vis: TowerInstance) -> float:
	return -tower_vis.get_layered_visual_bounds().position.y * MUZZLE_HEIGHT_FRACTION * tower_vis.scale.y


## Boss towers (2026-12-27): the ramp turns to the road and lets its stone go.
func _on_tower_boulder_thrown(tower_id: int, boulder: RefCounted) -> void:
	var tower_vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
	var state: TowerMissionState = _tower_system.placed_towers.get(tower_id) as TowerMissionState
	if tower_vis == null or state == null:
		return
	var stone: TowerBoulder = boulder as TowerBoulder
	var color: Color = AttackStyle.params(AttackStyle.ROLL)["flash"]
	tower_vis.play_targeting_orientation(stone.position(), color, 1.0 / state.weapon.attack_speed)
	tower_vis.play_attack_punch(color)
	var fx := TowerBoulderVisual.new()
	fx.name = "TowerBoulder"
	_dynamic_visuals_root.add_child(fx)
	fx.landed.connect(_on_boulder_landed)
	fx.setup(stone, state.world_position, _muzzle_height(tower_vis), _terrain_lift, _scenery if _terrain_showing() else null)


## Boss towers (2026-12-27): a fallen monster's spirit joins the Wraithwood, or
## they all leave at the end of the wave.
func _on_tower_spirits_changed(tower_id: int, count: int, from: Vector2) -> void:
	var tower_vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
	if tower_vis == null:
		return
	var spirits: TowerSpirits = tower_vis.get_node_or_null(^"Spirits") as TowerSpirits
	if spirits == null:
		spirits = TowerSpirits.new()
		spirits.name = "Spirits"
		tower_vis.add_child(spirits)
		spirits.position = Vector2(0.0, -_muzzle_height(tower_vis) / tower_vis.scale.y)
	if count > 0:
		spirits.gather(from - Vector2(0.0, _terrain_lift(from)))
	else:
		spirits.release()


## Boss towers (2026-12-27): each spirit's wisp flies from where that spirit is.
func _on_tower_spirits_loosed(tower_id: int, target_ids: PackedInt32Array) -> void:
	var tower_vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
	var spirits: TowerSpirits = tower_vis.get_node_or_null(^"Spirits") as TowerSpirits if tower_vis != null else null
	if spirits == null:
		return
	spirits.flare()
	for i: int in target_ids.size():
		var target: MonsterEntity = _monster_manager._entity_lookup.get(target_ids[i]) as MonsterEntity
		if target == null or not is_instance_valid(target):
			continue
		var wisp: ProjectileVisual = ProjectileVisualScene.instantiate()
		_dynamic_visuals_root.add_child(wisp)
		wisp.configure("elemental", "HOMING", spirits.wisp_position(i), target, 0.0, "", false, AttackStyle.SPIRIT)
		wisp.scale = Vector2.ONE * 0.75
		if _shot_marks != null:
			_shot_marks.follow(wisp, (_tower_system.placed_towers[tower_id] as TowerMissionState).world_position)


## Boss towers (2026-12-27): the moth of the crown comes to life.
func _on_tower_moth_hatched(tower_id: int, moth: RefCounted) -> void:
	var tower_vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
	if tower_vis == null:
		return
	var model: TowerModel3D = tower_vis.get_model_3d()
	var fx := TowerMothVisual.new()
	fx.name = "TowerMoth"
	_dynamic_visuals_root.add_child(fx)
	fx.setup(moth as TowerMoth, model.take_load() if model != null else _muzzle_height(tower_vis), _terrain_lift,
			_scenery if _terrain_showing() else null)


## Boss towers (2026-12-27): embers fly where a moth bites.
func _on_tower_moth_bit(_tower_id: int, entity_id: int) -> void:
	var target: MonsterEntity = _monster_manager._entity_lookup.get(entity_id) as MonsterEntity
	if target != null and is_instance_valid(target):
		_spawn_impact(AttackStyle.MOTH, target.global_position, "MothBite")


## Boss towers (2026-12-27): the maw's tongue shoots out; what it swallows comes
## back on it.
func _on_tower_tongue_lashed(tower_id: int, entity_id: int, swallowed: bool) -> void:
	var tower_vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
	var state: TowerMissionState = _tower_system.placed_towers.get(tower_id) as TowerMissionState
	var target: MonsterEntity = _monster_manager._entity_lookup.get(entity_id) as MonsterEntity
	if tower_vis == null or state == null or target == null or not is_instance_valid(target):
		return
	var color: Color = AttackStyle.params(AttackStyle.TONGUE)["flash"]
	tower_vis.play_targeting_orientation(target.global_position, color, 1.0 / state.weapon.attack_speed)
	tower_vis.play_attack_punch(color)
	var fx := TowerTongueVisual.new()
	fx.name = "TowerTongue"
	_dynamic_visuals_root.add_child(fx)
	var mouth: Vector2 = tower_vis.global_position - Vector2(0.0, _muzzle_height(tower_vis))
	fx.global_position = mouth
	fx.setup(fx.to_local(target.global_position - Vector2(0.0, _terrain_lift(target.global_position) + MOUTHFUL_PX)))
	if swallowed and target.monster_instance != null:
		target.monster_instance.play_swallowed(state.world_position, MAW_HEIGHT)
	elif not swallowed:
		_spawn_impact(AttackStyle.TONGUE, target.global_position, "TongueLash")


## Boss towers (2026-12-27): the maw heaves, and slime splashes where the monster
## comes down.
func _on_monster_spat(entity_id: int, tower_id: int, landed: bool) -> void:
	if not landed:
		var tower_vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
		if tower_vis != null:
			tower_vis.play_attack_punch(AttackStyle.params(AttackStyle.TONGUE)["flash"])
		return
	var monster: MonsterEntity = _monster_manager._entity_lookup.get(entity_id) as MonsterEntity
	if monster != null and is_instance_valid(monster):
		_spawn_impact(AttackStyle.TONGUE, monster.global_position, "SlimeSplash")


## Boss towers (2026-12-27): the nest shows as many eggs as it holds.
func _on_tower_eggs_changed(tower_id: int, count: int) -> void:
	var tower_vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
	if tower_vis != null and tower_vis.get_model_3d() != null:
		tower_vis.get_model_3d().show_parts("Egg", count)


## Boss towers (2026-12-27): a hatchling hops out and runs for its prey.
func _on_tower_hatchling_sent(tower_id: int, hatchling: RefCounted) -> void:
	var tower_vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
	if tower_vis == null:
		return
	tower_vis.play_attack_punch(AttackStyle.params(AttackStyle.BROOD)["flash"])
	var fx := TowerHatchlingVisual.new()
	fx.name = "TowerHatchling"
	_dynamic_visuals_root.add_child(fx)
	fx.setup(hatchling as TowerHatchling, NEST_HEIGHT, _terrain_lift, _scenery if _terrain_showing() else null)


## Boss towers (2026-12-27): it bites and bursts.
func _on_tower_hatchling_bit(_tower_id: int, entity_id: int) -> void:
	var target: MonsterEntity = _monster_manager._entity_lookup.get(entity_id) as MonsterEntity
	if target != null and is_instance_valid(target):
		_spawn_impact(AttackStyle.BROOD, target.global_position, "HatchlingBite")


## Boss towers (2026-12-27): dark ropes between the monsters a Duskbinder tied.
func _on_shadows_bound(bond: RefCounted) -> void:
	var fx := ShadowBondVisual.new()
	fx.name = "ShadowBond"
	_dynamic_visuals_root.add_child(fx)
	fx.setup(bond as ShadowBond, _monster_foot_on_screen)


## Boss towers (2026-12-27): the two heads roar and their wall bursts out of the road.
func _on_road_wall_raised(wall: RefCounted) -> void:
	var road_wall: RoadWall = wall as RoadWall
	var tower_vis: TowerInstance = _tower_visuals.get(road_wall.tower_id) as TowerInstance
	if tower_vis != null:
		var color: Color = AttackStyle.params(AttackStyle.WALL)["flash"]
		tower_vis.play_targeting_orientation(road_wall.at, color, road_wall.seconds)
		tower_vis.play_attack_punch(color)
	var fx := RoadWallVisual.new()
	fx.name = "RoadWall"
	_dynamic_visuals_root.add_child(fx)
	fx.setup(road_wall, _terrain_lift, _scenery if _terrain_showing() else null)


## Boss towers (2026-12-27): a toadstool pops up where an infected monster fell.
func _on_toadstool_sprouted(toadstool: RefCounted) -> void:
	var fx := ToadstoolVisual.new()
	fx.name = "Toadstool"
	_dynamic_visuals_root.add_child(fx)
	fx.setup(toadstool as Toadstool, TowerSystem.TOADSTOOL_BURST_PX, _terrain_lift, _scenery if _terrain_showing() else null)


## Boss towers (2026-12-28): the Prism Horn's ray, from its horn to its monster.
func _on_prism_ray_lit(ray: RefCounted) -> void:
	var prism: PrismRay = ray as PrismRay
	var tower_vis: TowerInstance = _tower_visuals.get(prism.tower_id) as TowerInstance
	if tower_vis == null:
		return
	var fx := PrismRayVisual.new()
	fx.name = "PrismRay"
	_dynamic_visuals_root.add_child(fx)
	fx.setup(prism, tower_vis.position - Vector2(0.0, _muzzle_height(tower_vis)), _monster_foot_on_screen, tower_vis.get_model_3d())


## Boss towers (2026-12-28): a rift opens over a monster and drops a stone blade.
func _on_rift_opened(strike: RefCounted) -> void:
	var rift: RiftStrike = strike as RiftStrike
	var tower_vis: TowerInstance = _tower_visuals.get(rift.tower_id) as TowerInstance
	if tower_vis != null:
		tower_vis.play_attack_punch(AttackStyle.params(AttackStyle.RIFT)["flash"])
	var fx := RiftStrikeVisual.new()
	fx.name = "RiftStrike"
	_dynamic_visuals_root.add_child(fx)
	fx.setup(rift, _terrain_lift)


## Where a monster's feet are drawn on the map, Vector2.INF when it is gone.
func _monster_foot_on_screen(entity_id: int) -> Vector2:
	var at: Vector2 = _monster_manager.get_monster_world_position(entity_id)
	return at if at == Vector2.INF else at - Vector2(0.0, _terrain_lift(at))


## An impact burst of `style` at a point on the map.
func _spawn_impact(style: StringName, at: Vector2, node_name: String) -> void:
	var fx := AttackBurstVfx.new()
	fx.name = node_name
	_dynamic_visuals_root.add_child(fx)
	fx.position = at - Vector2(0.0, _terrain_lift(at))
	fx.setup(style, AttackBurstVfx.Kind.IMPACT, Color.WHITE, Vector2.UP)


## Boss towers (2026-12-27): the slash that finished a weakened monster.
func _on_monster_finished(_entity_id: int, world_position: Vector2) -> void:
	var at: Vector2 = world_position - Vector2(0.0, _terrain_lift(world_position))
	var fx := FinishSlashVfx.new()
	fx.name = "FinishSlash"
	_dynamic_visuals_root.add_child(fx)
	fx.position = at
	TowerOverchargeGlow.spawn_note(_dynamic_visuals_root, at + REACTION_NOTE_OFFSET, tr("TOWER_FINISHED"),
			FinishSlashVfx.COLOR)


## Elemental reactions (backlog 2026-12-13): a burst where two statuses
## combined, the reaction's name rising over it, and a small shake.
func _on_elemental_reaction(reaction: StringName, world_position: Vector2, _entity_id: int) -> void:
	var fx := ElementalReactionVfx.new()
	fx.name = "ElementalReaction"
	_dynamic_visuals_root.add_child(fx)
	fx.position = world_position
	fx.setup(reaction)
	var key: String = "REACTION_%s" % String(reaction).to_upper()
	TowerOverchargeGlow.spawn_note(_dynamic_visuals_root, world_position + REACTION_NOTE_OFFSET,
			tr(key), ElementalReactionVfx.color_for(reaction))
	var impact: ImpactFeedback = ImpactFeedback.find(get_tree())
	if impact != null:
		impact.shake(REACTION_TRAUMA)


## Art & Animation Pipeline Upgrade, vertical slice (2026-08-17) — real gap
## found during the audit: this scene never subscribed to tower_damaged at
## all (only mission_hud.gd's HP-bar text reacted to it), so a tower being
## hit by a monster had zero sprite-level feedback. See TowerInstance.
## play_hit_flash()'s own doc comment for why this is a separate shader-
## driven channel from play_attack_punch()'s modulate/scale flash.
func _on_tower_damaged(tower_id: int, _damage_dealt: float, current_hp: float, max_hp: float) -> void:
	var tower_vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
	if tower_vis == null:
		return
	tower_vis.play_hit_flash()
	var bar: TowerHealthBar = _tower_health_bar(tower_id)
	if bar == null:
		bar = TowerHealthBar.new()
		tower_vis.add_child(bar)
	bar.set_health(current_hp, max_hp)
	bar.show_hint(tower_id == _repair_target_id)


## The bar over a damaged tower, or null.
func _tower_health_bar(tower_id: int) -> TowerHealthBar:
	var tower_vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
	if tower_vis == null:
		return null
	return tower_vis.get_node_or_null(^"TowerHealthBar") as TowerHealthBar


## Repairing towers (2026-12-24): sparks fly off the blow and the bar refills.
func _on_tower_repaired(tower_id: int, _amount: float, current_hp: float, max_hp: float) -> void:
	var bar: TowerHealthBar = _tower_health_bar(tower_id)
	if bar != null:
		bar.set_health(current_hp, max_hp)
		if tower_id == _repair_target_id and _tower_system.is_tower_sabotaged(tower_id):
			bar.show_hint(true)
	var tower_vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
	if tower_vis == null:
		return
	var done: bool = current_hp >= max_hp
	var fx := TowerRepairSparks.new()
	fx.name = "TowerRepairSparks"
	_dynamic_visuals_root.add_child(fx)
	fx.position = tower_vis.position
	# A blow the hero didn't strike is the smith's at the tower's foot.
	var striker: Vector2 = _hero_feet_on_screen() if tower_id == _repair_target_id \
			else fx.global_position + _tower_system.get_crew_spot(tower_id) - _tower_system.get_tower_position(tower_id)
	fx.setup(striker - fx.global_position, done)
	if done:
		TowerOverchargeGlow.spawn_note(_dynamic_visuals_root, tower_vis.position + REPAIR_NOTE_OFFSET,
				tr("REPAIR_DONE"), TowerRepairSparks.MEND_COLOR)


## Moves the repair key hint to the tower the hero can work on now.
## Hammering a jammed tower shakes the jinx loose: its smoke ends sooner.
func _on_tower_jam_shortened(tower_id: int, seconds_left: float) -> void:
	var tower_vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
	if tower_vis == null:
		return
	for child: Node in tower_vis.get_children():
		if child is SabotageEffect:
			(child as SabotageEffect).shorten_to(seconds_left)
	var fx := TowerRepairSparks.new()
	fx.name = "TowerRepairSparks"
	_dynamic_visuals_root.add_child(fx)
	fx.position = tower_vis.position
	fx.setup(_hero_feet_on_screen() - fx.global_position, false)


func _on_hero_repair_target_changed(tower_id: int) -> void:
	var previous: TowerHealthBar = _tower_health_bar(_repair_target_id)
	if previous != null:
		previous.show_hint(false)
	_repair_target_id = tower_id
	var bar: TowerHealthBar = _tower_health_bar(tower_id)
	if bar == null and _tower_system.is_tower_sabotaged(tower_id) and _tower_visuals.get(tower_id) != null:
		bar = TowerHealthBar.new()
		(_tower_visuals[tower_id] as TowerInstance).add_child(bar)
	if bar != null:
		bar.show_hint(true)


## Tower HP refills silently at wave end (tower.md Rule 23): the bars go.
func _on_tower_wave_summary(summary: TowerWaveSummary) -> void:
	var bar: TowerHealthBar = _tower_health_bar(summary.tower_id)
	if bar != null:
		bar.set_health(summary.max_hp, summary.max_hp)


## Saboteurs (2026-12-07): the jinx bomb arcs from the saboteur onto the
## tower, then smoke, sparks and a jammed-cog icon sit on it until the jam
## ends. A child of the tower visual, so selling or losing the tower ends it.
func _on_tower_sabotaged(tower_id: int, duration: float, source_position: Vector2) -> void:
	var tower_vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
	if tower_vis == null:
		return
	var fx := SabotageEffect.new()
	fx.name = "SabotageEffect"
	tower_vis.add_child(fx)
	if source_position == Vector2.INF:
		fx.setup_unthrown(duration)
	else:
		fx.setup(source_position - tower_vis.position, duration)


## Siege breakers (2026-12-18): cracks, dust and stone chips at the tower's
## foot plus a small shake. Added to the dynamic visuals, not the tower, so
## the effect survives a slam that destroys the tower.
func _on_tower_besieged(tower_id: int, _damage: float, source_position: Vector2) -> void:
	var tower_vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
	if tower_vis == null or _dynamic_visuals_root == null:
		return
	var fx := SiegeSlamEffect.new()
	fx.name = "SiegeSlamEffect"
	_dynamic_visuals_root.add_child(fx)
	fx.position = tower_vis.position
	fx.setup(source_position - tower_vis.position)
	var impact: ImpactFeedback = ImpactFeedback.find(get_tree())
	if impact != null:
		impact.shake(SIEGE_SLAM_TRAUMA)


## Hero skills (2026-12-23): the cast's swing, shot, burst or ring. Where it lands,
## heavy blows shake the ground a little and zones and lightning leave a mark.
func _on_hero_skill_cast(skill_id: StringName, origin: Vector2, aim: Vector2, effect: HeroSkillEffectResource) -> void:
	var fx := HeroSkillEffect.new()
	fx.name = "HeroSkillEffect"
	_dynamic_visuals_root.add_child(fx)
	fx.global_position = origin - Vector2(0.0, _terrain_lift(origin))
	var aim_on_screen: Vector2 = aim - Vector2(0.0, _terrain_lift(aim))
	fx.setup(effect, aim_on_screen - fx.global_position, GGrid.get_cell_size(), _hero_feet_on_screen,
			func() -> bool: return _hero.get_shield(StringName("skill:%s" % skill_id)) > 0)
	fx.landed.connect(_on_hero_skill_landed.bind(aim if effect.zone_at_target or effect.delivery == "beam" else origin, effect))


func _on_hero_skill_landed(at: Vector2, effect: HeroSkillEffectResource) -> void:
	var impact: ImpactFeedback = ImpactFeedback.find(get_tree())
	if impact != null and effect.damage_type != "" and effect.skill_power_coefficient >= 1.5:
		impact.shake(HERO_SLAM_TRAUMA)
	if effect.delivery == "aoe_zone" and effect.zone_at_target and effect.damage_type != "":
		GEventBus.hero_skill_landed.emit(effect.damage_type, at)
	_night_overlay.flash(at, maxf(HeroSkillEffect.mark_radius(effect, GGrid.get_cell_size()) * 2.2, SKILL_FLASH_PX))
	var kind: ShotMarks.Kind = HeroSkillEffect.mark_kind(effect)
	if _shot_marks != null and kind != ShotMarks.Kind.NONE:
		_shot_marks.add_mark(at, kind, HeroSkillEffect.mark_radius(effect, GGrid.get_cell_size()), HeroSkillEffect.color_for(effect))


## Dash Strike (2026-12-08): an afterimage streak back along the dash.
func _on_hero_dashed(from_position: Vector2, to_position: Vector2) -> void:
	var fx := HeroDashTrail.new()
	fx.name = "HeroDashTrail"
	_dynamic_visuals_root.add_child(fx)
	fx.global_position = to_position
	fx.setup(from_position - to_position)


## Three-hit combo (2026-12-23): the blow travels to its target; the slam
## shakes the ground a little.
func _on_hero_combo_struck(step: int, target_position: Vector2, splash_radius: float) -> void:
	var fx := HeroComboEffect.new()
	fx.name = "HeroComboEffect"
	_dynamic_visuals_root.add_child(fx)
	fx.global_position = target_position - Vector2(0.0, _terrain_lift(target_position))
	fx.setup(step, _hero_feet_on_screen() - fx.global_position, splash_radius)
	var impact: ImpactFeedback = ImpactFeedback.find(get_tree())
	if step == Hero.COMBO_FINISHER and impact != null:
		impact.shake(HERO_SLAM_TRAUMA)


## Longshot stance (2026-12-24): the bolt's flight; the piercing one kicks.
func _on_hero_bolt_shot(step: int, from_position: Vector2, end_position: Vector2) -> void:
	var fx := HeroBoltEffect.new()
	fx.name = "HeroBoltEffect"
	_dynamic_visuals_root.add_child(fx)
	fx.global_position = from_position - Vector2(0.0, _terrain_lift(from_position))
	fx.setup(end_position - Vector2(0.0, _terrain_lift(end_position)) - fx.global_position,
			step == Hero.COMBO_FINISHER)
	var impact: ImpactFeedback = ImpactFeedback.find(get_tree())
	if step == Hero.COMBO_FINISHER and impact != null:
		impact.shake(HERO_SLAM_TRAUMA * 0.6)


## The new stance's reach, drawn around the hero for a moment.
func _on_hero_stance_changed(longshot: bool, reach: float, switched: bool) -> void:
	if not switched:
		return
	var fx := HeroStanceRing.new()
	fx.name = "HeroStanceRing"
	_dynamic_visuals_root.add_child(fx)
	fx.setup(longshot, reach, _hero_feet_on_screen)


## Taunt (2026-12-24): the hero roars and the challenge rolls out to its reach.
func _on_hero_taunted(_world_position: Vector2, radius: float, seconds: float, _cooldown: float) -> void:
	_hero.play_taunt(Vector2.DOWN)
	var fx := HeroTauntEffect.new()
	fx.name = "HeroTauntEffect"
	_dynamic_visuals_root.add_child(fx)
	fx.setup(radius, seconds, _hero_feet_on_screen)
	var impact: ImpactFeedback = ImpactFeedback.find(get_tree())
	if impact != null:
		impact.shake(TAUNT_TRAUMA)


## Emotes (2026-12-24): the hero's words in a bubble; a new one replaces it.
func _on_hero_emoted(emote: StringName) -> void:
	if is_instance_valid(_emote_bubble):
		_emote_bubble.queue_free()
	_emote_bubble = HeroEmoteBubble.new()
	_emote_bubble.name = "HeroEmoteBubble"
	_dynamic_visuals_root.add_child(_emote_bubble)
	_emote_bubble.setup(emote, _hero_feet_on_screen)


## Dodge roll (2026-12-23): dust kicked up along the way.
func _on_hero_rolled(direction: Vector2, duration: float, _cooldown: float) -> void:
	var fx := HeroRollDust.new()
	fx.name = "HeroRollDust"
	_dynamic_visuals_root.add_child(fx)
	fx.setup(direction, duration, _hero_feet_on_screen, _is_hero_wading)
	_splash(_hero.global_position, SHOT_SPLASH_PX * 1.4)


## Sprint (2026-12-24): a dust trail for as long as the hero sprints.
func _on_hero_sprint_changed(active: bool) -> void:
	if is_instance_valid(_sprint_dust):
		_sprint_dust.stop()
	_sprint_dust = null
	if not active:
		return
	_sprint_dust = HeroSprintDust.new()
	_sprint_dust.name = "HeroSprintDust"
	_dynamic_visuals_root.add_child(_sprint_dust)
	_sprint_dust.setup(_hero_feet_on_screen, _is_hero_wading)


## Dodge roll: a blow passed through the hero.
func _on_hero_dodged_blow(_entity_id: int) -> void:
	var fx := HeroDodgeFlash.new()
	fx.name = "HeroDodgeFlash"
	_dynamic_visuals_root.add_child(fx)
	fx.setup(_hero_feet_on_screen)


## Throws a bomb where `event` aims: at the pointer, or for a gamepad at the
## nearest monster in reach. Returns false when nothing was thrown.
func _throw_bomb(event: InputEvent) -> bool:
	if event is InputEventJoypadMotion or event is InputEventJoypadButton:
		return _hero_bombs.throw_at(_hero_bombs.auto_aim())
	var pointer: Vector2 = get_global_mouse_position()
	return _hero_bombs.throw_at(_scenery.screen_to_ground(pointer) if _terrain_showing() else pointer)


## The hero's position while it lives, else Vector2.INF.
func _living_hero_position() -> Vector2:
	return Vector2.INF if _hero.get_current_hp() <= 0.0 else _hero_world_position()


## Bombs (2026-12-24): the hero's arm swings and the bomb arcs to its landing point.
func _on_hero_bomb_thrown(from: Vector2, to: Vector2, flight_seconds: float, radius: float) -> void:
	_hero.play_throw(to - from)
	var fx := HeroBombEffect.new()
	fx.name = "HeroBombEffect"
	_dynamic_visuals_root.add_child(fx)
	fx.global_position = to - Vector2(0.0, _terrain_lift(to))
	fx.draws_scorch = _shot_marks == null
	fx.setup(_hero_feet_on_screen() - fx.global_position, flight_seconds, radius)


func _on_hero_bomb_exploded(at: Vector2, radius: float, hits: int) -> void:
	_night_overlay.flash(at, radius * 1.6)
	if not _splash(at, radius * 0.5) and _shot_marks != null:
		_shot_marks.add_mark(at, ShotMarks.Kind.BURN, radius * 0.5, Color(1.0, 0.5, 0.12))
	var impact: ImpactFeedback = ImpactFeedback.find(get_tree())
	if impact != null:
		impact.shake(BOMB_TRAUMA)
		if hits > 0:
			impact.hit_stop(BOMB_HIT_STOP)


## Level-up: a pillar of light on the hero. One XP grant can cross several
## levels at once; they share one effect that names the last.
func _on_hero_leveled_up(new_level: int) -> void:
	if is_instance_valid(_level_up_effect) and _level_up_effect.is_fresh():
		_level_up_effect.add_level(new_level)
		return
	_level_up_effect = HeroLevelUpEffect.new()
	_level_up_effect.name = "HeroLevelUpEffect"
	_level_up_effect.earns_skill_points = _hero.get_primary_class() != &""
	_dynamic_visuals_root.add_child(_level_up_effect)
	_level_up_effect.setup(new_level, _hero_feet_on_screen)
	var impact: ImpactFeedback = ImpactFeedback.find(get_tree())
	if impact != null:
		impact.shake(LEVEL_UP_TRAUMA)


## A shot that falls into water throws up drops; at night a fire or lightning shot
## lights the spot for a moment.
func _on_shot_landed(at: Vector2, shot: ProjectileVisual) -> void:
	if not shot.hits_in_the_air():
		_splash(at, SHOT_SPLASH_PX)
	if ShotMarks.BURNING.has(shot.get_element()):
		_night_overlay.flash(at, SHOT_FLASH_PX, 0.25)


## Rockslide: the stone comes down on the lane and leaves a hole, or a splash.
func _on_boulder_landed(at: Vector2) -> void:
	if not _splash(at, SHOT_SPLASH_PX * 1.6) and _shot_marks != null:
		_shot_marks.add_mark(at, ShotMarks.Kind.HOLE, BOULDER_MARK_PX, Color.WHITE)


## Drops and a ring where something hits the water at map point `at`; false on dry land.
func _splash(at: Vector2, reach: float) -> bool:
	if _wading_ripples == null or not _wading_ripples.splash(at, reach):
		return false
	var fx := WaterSplash.new()
	fx.name = "WaterSplash"
	_dynamic_visuals_root.add_child(fx)
	fx.global_position = at - Vector2(0.0, _terrain_lift(at))
	fx.setup(reach)
	return true


## Ultimate: the blast out to its reach, a hard shake and a beat of hit stop.
func _on_hero_ultimate_unleashed(ultimate_id: StringName, world_position: Vector2, radius: float) -> void:
	var fx := HeroUltimateEffect.new()
	fx.name = "HeroUltimateEffect"
	_dynamic_visuals_root.add_child(fx)
	fx.global_position = world_position - Vector2(0.0, _terrain_lift(world_position))
	fx.setup(ultimate_id, radius)
	_night_overlay.flash(world_position, radius, 1.0)
	var impact: ImpactFeedback = ImpactFeedback.find(get_tree())
	if impact != null:
		impact.shake(ULTIMATE_TRAUMA)
		impact.hit_stop(ULTIMATE_HIT_STOP)


## The hero's feet where the terrain draws them.
func _hero_feet_on_screen() -> Vector2:
	return _hero.global_position - Vector2(0.0, _terrain_lift(_hero.global_position))


## Whether the hero stands in a river or a flood.
func _is_hero_wading() -> bool:
	return GGrid.is_wading(GGrid.world_to_cell(_hero.global_position))


## Warding Stone (2026-12-08): the rune stone and its pulse rings.
func _on_hero_ward_planted(ward_position: Vector2, radius: float, duration: float, pulse_interval: float,
		damage_type: String, totem: bool) -> void:
	var fx := HeroWardEffect.new()
	fx.name = "HeroWardEffect"
	_dynamic_visuals_root.add_child(fx)
	fx.global_position = ward_position
	fx.setup(radius, duration, pulse_interval, damage_type, totem)


## Supply caches (2026-12-08): the crate drops in at the cache.
func _on_supply_cache_dropped(cache_id: int, world_position: Vector2, lifetime: float) -> void:
	var fx := SupplyCacheVisual.new()
	fx.name = "SupplyCache_%d" % cache_id
	_dynamic_visuals_root.add_child(fx)
	fx.global_position = world_position - Vector2(0.0, _terrain_lift(world_position))
	fx.setup(lifetime)
	_supply_cache_visuals[cache_id] = fx


## Loot (2026-12-10): a kill's drop bursts out of the corpse and flies to
## the hero (cosmetic; the material is already granted).
func _on_loot_dropped(world_position: Vector2, material_id: StringName, quantity: int) -> void:
	var fx := LootBurst.new()
	_dynamic_visuals_root.add_child(fx)
	fx.global_position = world_position - Vector2(0.0, _terrain_lift(world_position))
	fx.setup(material_id, quantity, loot_target_point)


## Boss loot chest (2026-12-23): a boss's drops come in a chest that pops out
## of the body and bursts open (cosmetic; already granted).
func _on_boss_chest_dropped(world_position: Vector2, contents: Dictionary[StringName, int]) -> void:
	var fx := BossLootChest.new()
	fx.name = "BossLootChest"
	_dynamic_visuals_root.add_child(fx)
	fx.global_position = world_position - Vector2(0.0, _terrain_lift(world_position))
	fx.setup(contents, loot_target_point, _scenery if _terrain_showing() else null, world_position)


## Living scenery (2026-12-10): a fresh set of bird flocks per grid
## (retry or new mission), perched beside the lane, and (2026-12-11) rabbits
## and frogs near the map edges and riverbanks. Both flee monsters and the
## hero.
func _spawn_scenery_birds() -> void:
	if _dynamic_visuals_root == null:
		return
	if is_instance_valid(_scenery_birds):
		_scenery_birds.queue_free()
	_scenery_birds = SceneryBirds.new()
	_scenery_birds.name = "SceneryBirds"
	_flood_points.clear()
	_scenery_birds.threat_source = _scenery_threat_positions
	_scenery_birds.lift_source = _terrain_lift
	_dynamic_visuals_root.add_child(_scenery_birds)
	_scenery_birds.setup(GGrid)
	if is_instance_valid(_scenery_critters):
		_scenery_critters.queue_free()
	_scenery_critters = SceneryCritters.new()
	_scenery_critters.name = "SceneryCritters"
	_scenery_critters.threat_source = _scenery_threat_positions
	_scenery_critters.lift_source = _terrain_lift
	_scenery_critters.on_dive = func(at: Vector2) -> void: _splash(at, FROG_SPLASH_PX)
	_dynamic_visuals_root.add_child(_scenery_critters)
	_scenery_critters.setup(GGrid)


## What grass bends away from, and birds and critters flee from: the hero first (so it
## always bends grass), then every live monster (flat-map points).
func _scenery_pusher_positions() -> PackedVector2Array:
	var out := PackedVector2Array()
	var hero: Vector2 = _hero_world_position()
	if hero != Vector2.INF:
		out.append(hero)
	for entity: MonsterEntity in _monster_manager.active_monsters:
		if is_instance_valid(entity):
			out.append(entity.global_position)
	return out


## The same, and the rising water.
func _scenery_threat_positions() -> PackedVector2Array:
	var out: PackedVector2Array = _scenery_pusher_positions()
	out.append_array(_flood_points)
	return out


## Where loot gems fly to: the hero's chest on screen (terrain lift included),
## or Vector2.INF while the hero is down or missing.
func loot_target_point() -> Vector2:
	if not is_instance_valid(_hero) or _hero.get_current_hp() <= 0.0:
		return Vector2.INF
	var feet: Vector2 = _hero.global_position
	return feet - Vector2(0.0, _terrain_lift(feet) + LOOT_TARGET_CHEST_PX)


func _on_supply_cache_collected(cache_id: int, _world_position: Vector2, gold: int, _heal: int) -> void:
	var fx: Variant = _supply_cache_visuals.get(cache_id)
	_supply_cache_visuals.erase(cache_id)
	if is_instance_valid(fx):
		(fx as SupplyCacheVisual).open(gold)


## Ambush groups (2026-12-08): the warning marker at the map-edge entry.
func _on_ambush_announced(approach: PackedVector2Array, warning_seconds: float, _pack_size: int) -> void:
	if approach.is_empty():
		return
	if is_instance_valid(_ambush_visual):
		_ambush_visual.dismiss()
	var origin: Vector2 = approach[0]
	var local := PackedVector2Array()
	for p: Vector2 in approach:
		local.append(p - origin)
	_ambush_visual = AmbushWarningVisual.new()
	_ambush_visual.name = "AmbushWarning"
	_dynamic_visuals_root.add_child(_ambush_visual)
	_ambush_visual.global_position = origin - Vector2(0.0, _terrain_lift(origin))
	var panels: Array[Control] = []
	for panel: NodePath in [^"CombatCluster/RightColumn", ^"CombatCluster/UltimateButton"]:
		if _hud.has_node(panel):
			panels.append(_hud.get_node(panel) as Control)
	_ambush_visual.setup(local, warning_seconds, panels)


func _on_ambush_sprung(_entry_position: Vector2, _pack_size: int) -> void:
	if is_instance_valid(_ambush_visual):
		_ambush_visual.burst()
	_ambush_visual = null


func _on_ambush_cancelled() -> void:
	if is_instance_valid(_ambush_visual):
		_ambush_visual.dismiss()
	_ambush_visual = null


## Rubble piles (2026-12-25): they lie on the best spots from the mission's start.
func _on_rubble_placed(cells: Array[Vector2i]) -> void:
	for fx: RubblePileVisual in _rubble_visuals.values():
		if is_instance_valid(fx):
			fx.queue_free()
	_rubble_visuals.clear()
	for cell: Vector2i in cells:
		var fx := RubblePileVisual.new()
		fx.name = "RubblePile"
		_dynamic_visuals_root.add_child(fx)
		fx.setup(GGrid.cell_to_world(cell), _terrain_lift, _scenery if _terrain_showing() else null)
		_rubble_visuals[cell] = fx


func _on_rubble_struck(cell: Vector2i, blows_left: int, blows_total: int) -> void:
	_rubble_visuals[cell].strike(blows_left, blows_total)


func _on_rubble_cleared(cell: Vector2i) -> void:
	var fx: RubblePileVisual = _rubble_visuals[cell]
	fx.clear()
	TowerOverchargeGlow.spawn_note(_dynamic_visuals_root, fx.position + Vector2(0.0, -RubblePileVisual.BAR_RISE),
			tr("RUBBLE_CLEARED"), Color(1.0, 0.86, 0.5))
	var impact: ImpactFeedback = ImpactFeedback.find(get_tree())
	if impact != null:
		impact.shake(RUBBLE_CLEARED_TRAUMA)


## Moves the key hint to the pile the hero can work on now.
func _on_hero_rubble_target_changed(target: Vector2i) -> void:
	for cell: Vector2i in _rubble_visuals:
		_rubble_visuals[cell].show_hint(cell == target)


## War totems (2027-01-03): it breaks out of the ground beside the lane.
func _on_war_totem_rose(kind: StringName, at: Vector2, reach: float, rise_seconds: float) -> void:
	var visual := WarTotemVisual.new()
	visual.name = "WarTotem"
	_dynamic_visuals_root.add_child(visual)
	visual.setup(kind, at, reach, rise_seconds, _terrain_lift, _scenery if _terrain_showing() else null)
	_lift_above_night(visual)
	_totem_visuals[at] = visual
	_shake(TOTEM_RISE_TRAUMA)


func _on_war_totem_struck(at: Vector2, blows_left: int, blows_total: int) -> void:
	_totem_visuals[at].strike(blows_left, blows_total)


func _on_war_totem_gripped(at: Vector2, towers: Array[Vector2]) -> void:
	_totem_visuals[at].grip(towers.map(func(tower: Vector2) -> Vector2:
			return tower - Vector2(0.0, _terrain_lift(tower)) - _totem_visuals[at].position))


func _on_war_totems_bound(first: Vector2, second: Vector2, _window_seconds: float) -> void:
	_totem_visuals[first].bind_to(_totem_visuals[second])
	_totem_visuals[second].bind_to(_totem_visuals[first])


func _on_war_totem_fell(at: Vector2, window_seconds: float) -> void:
	_totem_visuals[at].topple(window_seconds)
	_spawn_totem_note(at, tr("WAR_TOTEM_FELL"))


func _on_war_totem_stood_up(at: Vector2, rise_seconds: float) -> void:
	_totem_visuals[at].stand_up(rise_seconds)
	_shake(TOTEM_RISE_TRAUMA)


## A broken pair ends together; only the last to fall reports the gold.
func _on_war_totem_ended(at: Vector2, broken: bool, gold: int) -> void:
	_totem_visuals[at].finish(broken)
	if gold > 0:
		_spawn_totem_note(at, tr("WAR_TOTEM_BROKEN") % gold)
	_totem_visuals.erase(at)


func _spawn_totem_note(at: Vector2, text: String) -> void:
	TowerOverchargeGlow.spawn_note(_dynamic_visuals_root, _totem_visuals[at].position - Vector2(0.0, WarTotemVisual.BAR_RISE),
			text, Color(1.0, 0.86, 0.5))
	_shake(TOTEM_BROKEN_TRAUMA)


func _on_hero_war_totem_in_reach_changed(at: Vector2) -> void:
	for center: Vector2 in _totem_visuals:
		_totem_visuals[center].show_hint(center == at)


## Forked lanes (2026-12-25): the signpost stands from the mission's start.
func _on_lane_fork_placed(fork: Vector2i) -> void:
	if is_instance_valid(_lane_fork_visual):
		_lane_fork_visual.queue_free()
	_lane_fork_visual = null
	if fork == GridConfig.NO_FORK:
		return
	_lane_fork_visual = LaneForkVisual.new()
	_lane_fork_visual.name = "LaneFork"
	_dynamic_visuals_root.add_child(_lane_fork_visual)
	_lane_fork_visual.setup(GGrid, _lane_switch.get_cooldown_left, _terrain_lift,
			_scenery if _terrain_showing() else null)


func _on_lane_switched(_fork: Vector2i, open_lane: int) -> void:
	_lane_fork_visual.show_open(open_lane)
	_show_lane_note(tr("LANE_SWITCHED"), Color(1.0, 0.86, 0.5))
	var impact: ImpactFeedback = ImpactFeedback.find(get_tree())
	if impact != null:
		impact.shake(LANE_SWITCH_TRAUMA)


func _on_lane_switch_denied(seconds_left: float) -> void:
	_show_lane_note(tr("OVERCHARGE_NOTE_COOLING") % ceili(seconds_left) if seconds_left > 0.0 else tr("LANE_SWITCH_CARAVAN"))


var _lane_note: Label = null


## One note over the signpost at a time; a new one takes the old one's place.
func _show_lane_note(text: String, color: Color = Color(1.0, 0.9, 0.7)) -> void:
	if is_instance_valid(_lane_note):
		_lane_note.queue_free()
	_lane_note = TowerOverchargeGlow.spawn_note(_dynamic_visuals_root, _lane_fork_visual.get_note_spot(), text, color)


## A gatehouse on each gate, blue on the main lane. `gates` is empty outside
## two-gate missions; those get one on their only gate, unless the ground is flat 2D.
func _on_gates_placed(gates: Array[Vector2i], _strength: int) -> void:
	for visual: GateVisual in _gate_visuals.values():
		visual.queue_free()
	_gate_visuals.clear()
	if gates.is_empty() and _terrain_showing():
		gates = GGrid.get_goal_cells()
	for gate: Vector2i in gates:
		var visual := GateVisual.new()
		visual.name = "GateVisual%d" % _gate_visuals.size()
		_dynamic_visuals_root.add_child(visual)
		visual.setup(gate, not _gate_visuals.is_empty(), GGrid, _terrain_lift, _scenery if _terrain_showing() else null)
		_gate_visuals[gate] = visual


## Sporemaw's caps puff a cloud of spores as its brood hatches.
func _on_boss_phase_changed(_entity_id: int, monster_id: StringName, _phase: int, world_position: Vector2) -> void:
	if monster_id == &"sporemaw_boss":
		PaintedVfx.play_element(_dynamic_visuals_root, "poison", world_position - Vector2(0.0, _terrain_lift(world_position)),
				SPORE_PUFF_PX, Color.WHITE, 5)


func _on_gate_marked(gate: Vector2i, _wave_number: int) -> void:
	for each: Vector2i in _gate_visuals:
		_gate_visuals[each].show_marked(each == gate)
		_lift_above_night(_gate_visuals[each])


func _on_gate_strength_changed(gate: Vector2i, strength: int, max_strength: int, change: int) -> void:
	if not _gate_visuals.has(gate):
		return
	_gate_visuals[gate].show_strength(strength, max_strength, change)


## The map's one gate wears down; gate_lost makes it fall.
func _on_endless_gate_changed(strength: int, max_strength: int) -> void:
	for visual: GateVisual in _gate_visuals.values():
		visual.show_strength(strength, max_strength, -1)


## A monster got through. Where the gate has no strength of its own, the damage
## it shows follows the count that would break any other gate.
func _on_gate_reached(gate: Vector2i, tier: int, _swarmling: bool) -> void:
	if not _gate_visuals.has(gate):
		return  # a thief got home with its loot
	_shake(GATE_HIT_TRAUMA[clampi(tier, 0, GATE_HIT_TRAUMA.size() - 1)])
	if _gates_have_strength:
		return
	var tuning: EndlessTuning = load(EndlessTuning.PATH)
	_gate_visuals[gate].take_leak(tuning.leak_cost(tier), tuning.gate_strength)


func _on_gate_lost(gate: Vector2i) -> void:
	if _gate_visuals.has(gate):
		_gate_visuals[gate].fall()
	_shake(BOULDER_LAND_TRAUMA)


## Escort missions (2026-12-25): the wagon stands at the gate from the mission's start.
func _on_caravan_set_out(_at: Vector2) -> void:
	if is_instance_valid(_caravan_visual):
		_caravan_visual.queue_free()
	_caravan_visual = EscortCaravanVisual.new()
	_caravan_visual.name = "EscortCaravanVisual"
	_dynamic_visuals_root.add_child(_caravan_visual)
	_caravan_visual.setup(_escort_caravan, _terrain_lift, _scenery if _terrain_showing() else null)


func _on_caravan_strength_changed(strength: int, max_strength: int, change: int) -> void:
	if not is_instance_valid(_caravan_visual):
		return
	_caravan_visual.show_strength(strength, max_strength, change)
	if change < 0:
		_shake(CARAVAN_HIT_TRAUMA)


func _on_caravan_lost(_at: Vector2) -> void:
	if is_instance_valid(_caravan_visual):
		_caravan_visual.wreck()
	_shake(BOULDER_LAND_TRAUMA)


func _on_caravan_delivered(_at: Vector2) -> void:
	if is_instance_valid(_caravan_visual):
		TowerOverchargeGlow.spawn_note(_dynamic_visuals_root, _caravan_visual.position + Vector2(0.0, -90.0),
				tr("CARAVAN_SAFE"), Color(1.0, 0.86, 0.5))


func _on_hero_caravan_in_reach_changed(in_reach: bool) -> void:
	if is_instance_valid(_caravan_visual):
		_caravan_visual.show_hint(in_reach)


func _on_lane_brambles_changed(cells: Array[Vector2i]) -> void:
	if _lane_fork_visual != null:
		_lane_fork_visual.show_brambles(cells)


## Rolling boulders (2026-12-25): the lane is marked, then the boulder drops in and rolls.
func _on_boulder_announced(from: Vector2, to: Vector2, warning_seconds: float) -> void:
	_boulder_visual = RollingBoulderVisual.new()
	_boulder_visual.name = "RollingBoulder"
	_dynamic_visuals_root.add_child(_boulder_visual)
	_boulder_visual.setup(from, to, warning_seconds,
			_rolling_boulders.boulder.hit_radius_cells * GGrid.get_cell_size(), _rolling_boulders.get_boulder_position,
			_terrain_lift, _scenery if _terrain_showing() else null)
	_lift_above_night(_boulder_visual)


## Warnings the player must read stay bright in a night mission.
func _lift_above_night(warning: CanvasItem) -> void:
	if _night_lights.night:
		warning.z_index = NightOverlay.OVERLAY_Z + 1


func _on_boulder_released(_from: Vector2, _to: Vector2) -> void:
	if is_instance_valid(_boulder_visual):
		_boulder_visual.z_index = 1
		_boulder_visual.release()
	_shake(BOULDER_LAND_TRAUMA)


func _on_boulder_struck(at: Vector2) -> void:
	if is_instance_valid(_boulder_visual):
		_boulder_visual.strike(at)
	_shake(BOULDER_HIT_TRAUMA)


func _on_boulder_ended(at: Vector2, rolled: bool) -> void:
	if is_instance_valid(_boulder_visual):
		_boulder_visual.finish(at, rolled)
	_boulder_visual = null
	if rolled:
		_shake(BOULDER_END_TRAUMA)


## Lava vents (2026-12-25): the vents lie on the lane from the start of the mission.
func _on_lava_vents_opened(centers: PackedVector2Array) -> void:
	for fx: LavaVentVisual in _lava_vent_visuals:
		if is_instance_valid(fx):
			fx.queue_free()
	_lava_vent_visuals.clear()
	for center: Vector2 in centers:
		var fx := LavaVentVisual.new()
		fx.name = "LavaVent"
		_dynamic_visuals_root.add_child(fx)
		fx.setup(center, _lava_vents.get_radius(), _terrain_lift, _scenery if _terrain_showing() else null)
		_lava_vent_visuals.append(fx)


func _on_lava_vents_warned(indices: PackedInt32Array, warning_seconds: float) -> void:
	for index: int in indices:
		_lava_vent_visuals[index].warn(warning_seconds)


func _on_lava_vents_erupted(indices: PackedInt32Array, _pool_seconds: float) -> void:
	for index: int in indices:
		_lava_vent_visuals[index].erupt()
		_night_overlay.flash(_lava_vents.get_centers()[index], LAVA_FLASH_PX, 1.2)
	_shake(LAVA_ERUPT_TRAUMA)


func _on_lava_vents_cooled(indices: PackedInt32Array) -> void:
	for index: int in indices:
		_lava_vent_visuals[index].cool()


## Rising water (2026-12-25): the rivers creep over their banks, then withdraw.
func _on_flood_warned(cells: Array[Vector2i], warning_seconds: float) -> void:
	if is_instance_valid(_flood_visual):
		_flood_visual.queue_free()
	_flood_visual = RisingWaterVisual.new()
	_flood_visual.name = "RisingWater"
	_dynamic_visuals_root.add_child(_flood_visual)
	_flood_visual.setup(cells, GGrid, _terrain_lift, _scenery if _terrain_showing() else null)
	_flood_visual.warn(warning_seconds)
	_flood_points.clear()
	for cell: Vector2i in cells:
		_flood_points.append(GGrid.cell_to_world(cell))


func _on_flood_risen(_flood_seconds: float) -> void:
	if is_instance_valid(_flood_visual):
		_flood_visual.rise()
	if _wading_ripples != null:
		for i: int in range(0, _flood_points.size(), 2):
			_wading_ripples.splash(_flood_points[i] + Vector2(randf_range(-20.0, 20.0), randf_range(-20.0, 20.0)), FLOOD_RING_PX)


func _on_flood_receded() -> void:
	_flood_points.clear()
	if is_instance_valid(_flood_visual):
		_flood_visual.recede()


func _on_flood_doused(world_position: Vector2) -> void:
	if is_instance_valid(_flood_visual):
		_flood_visual.puff(world_position)


func _shake(trauma: float) -> void:
	var impact: ImpactFeedback = ImpactFeedback.find(get_tree())
	if impact != null:
		impact.shake(trauma)


func _on_supply_cache_expired(cache_id: int) -> void:
	var fx: Variant = _supply_cache_visuals.get(cache_id)
	_supply_cache_visuals.erase(cache_id)
	if is_instance_valid(fx):
		(fx as SupplyCacheVisual).vanish()


## Shared color resolution for tower-owned VFX (TARGETING glow, ATTACKING
## punch) — matches ProjectileVisual's own ARCHETYPE_COLORS/ELEMENT_COLORS
## exactly (referenced directly, not duplicated) so a tower's own visual
## reaction to firing always matches the color of what it just fired.
func _resolve_tower_color(archetype: String, element: String) -> Color:
	if archetype == "elemental" and ProjectileVisual.ELEMENT_COLORS.has(element):
		return ProjectileVisual.ELEMENT_COLORS[element]
	return ProjectileVisual.ARCHETYPE_COLORS.get(archetype, Color.WHITE)


## design/gdd/tower.md "Support aura visibility requirements": "Per-pulse VFX
## (required): On each tower_aura_pulse emission, the Mission HUD must
## trigger a brief visual pulse effect (expanding ring, burst, or glow) at
## the Support tower's grid position. This VFX is the player's only
## confirmation that the aura is firing during WAVE_ACTIVE. Without it, the
## player cannot know whether the Support tower is contributing." Was
## entirely unimplemented before this pass — reuses AoeRingVisual (an
## expanding-then-fading ring is one of the GDD's own 3 sanctioned options)
## rather than building a distinct effect from scratch.
func _on_tower_aura_pulse(payload: TowerAuraPulseEvent) -> void:
	var tower_vis: TowerInstance = _tower_visuals.get(payload.tower_id) as TowerInstance
	if tower_vis == null:
		return
	var ring: Node2D = AoeRingVisualScene.instantiate()
	_dynamic_visuals_root.add_child(ring)
	ring.global_position = tower_vis.global_position
	ring.configure(WorldRange.radius_px(payload.aura_radius_cells),
			SUPPORT_AURA_COLORS.get(payload.aura_effect_type, SUPPORT_AURA_COLOR))


## design/gdd/tower.md "Pre-Placement Perk Indicator" — see
## TowerInstance.set_perk_badge()'s own doc comment for why no "forfeit"
## path is needed here: a voluntarily-removed tower's TowerInstance is freed
## entirely, and TowerSystem's own fix (2026-08-13, found while implementing
## this) already guarantees this event never fires for an Intermission
## placement or a tower with no perk configured.
func _on_pre_placement_perk_activated(tower_id: int, _perk_type: String) -> void:
	var tower_vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
	if tower_vis == null:
		return
	tower_vis.set_perk_badge(true)


## Tower veterancy: rank chevrons on the ranked tower's visual.
## Tower veterancy: rank chevrons on the tower plus a gold "Rank N!" note
## rising over it (the rank-up chime is AudioCueDispatcher's).
func _on_tower_ranked_up(tower_id: int, rank: int) -> void:
	var tower_vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
	if tower_vis == null:
		return
	tower_vis.set_rank(rank)
	TowerOverchargeGlow.spawn_note(tower_vis, _overcharge_note_spot(tower_vis),
			tr("VETERANCY_NOTE_RANK_UP") % "★".repeat(rank), VETERANCY_NOTE_COLOR)


## Tower upgrade branches: the branch emblem and pick flourish on the tower.
func _on_tower_specialized(tower_id: int, path: StringName) -> void:
	var tower_vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
	if tower_vis != null:
		tower_vis.set_specialization(path, true)


## design/gdd/monster.md "Death VFX — death_vfx_scene Specification":
## "Death VFX is NOT instantiated on breach." monster_died/monsters_died_batch
## only fire for real kills — a breach frees the entity via a completely
## separate path (monster_breached, MonsterManager's Pass 3) that this scene
## never subscribes to, so that exclusion is already structurally satisfied
## without any extra check here.
func _on_monster_died(payload: MonsterDiedEvent) -> void:
	_spawn_monster_death_vfx(payload)


## ADR-0033: batches into one event when > DEATH_BATCH_THRESHOLD deaths
## land in a single frame. Same per-death VFX either way — this handler
## just unpacks the array.
func _on_monsters_died_batch(payloads: Array[MonsterDiedEvent]) -> void:
	for payload: MonsterDiedEvent in payloads:
		_spawn_monster_death_vfx(payload)


func _spawn_monster_death_vfx(payload: MonsterDiedEvent) -> void:
	var vfx: Node2D = MonsterDeathVFXScene.instantiate()
	_dynamic_visuals_root.add_child(vfx)
	vfx.global_position = payload.world_position
	vfx.configure(payload.monster_id, payload.tier,
			_monster_manager.is_splitter_monster(payload.monster_id), not payload.body_3d)
	if payload.affix == MonsterManager.AFFIX_GOLDEN:
		_on_thief_gold_burst(payload.entity_id, GOLDEN_SHOWER_GOLD, payload.world_position)
	# Boss/elite kill shake and hit stop live in ImpactFeedback.


func _on_tower_blueprint_selected(blueprint_id: StringName) -> void:
	_selected_blueprint_id = blueprint_id
	_captive_view.sending_from = Captives.NO_TOWER
	if blueprint_id != &"":
		_selected_trap_kind = &""
		_on_pad_choice(blueprint_id)
	# UX spec (design/ux/mission-hud.md line 267): "placement cursor
	# activates" the instant an entry is selected — not deferred until the
	# next mouse-motion event.
	_update_placement_preview()


## ADR-0044: the hero sprite rides the terrain under them, so they visibly walk
## up slopes (gameplay position and collision stay on the flat map).
func _process(_delta: float) -> void:
	_refresh_pad_target()
	_refresh_pad_prompts()
	_refresh_holds_line()
	_refresh_crew_shown()
	_follow_camera_with_ghost()
	_update_tower_reach(_hovered_tower_id())
	if not is_instance_valid(_hero):
		return
	_hero.set_visual_lift(_terrain_lift(_hero.global_position))
	if _scenery != null and _scenery.visible:
		_scenery.set_grass_benders(_scenery_pusher_positions())


## The placement ghost stays under the pointer while the camera moves.
func _follow_camera_with_ghost() -> void:
	var canvas: Transform2D = get_canvas_transform()
	if canvas == _ghost_canvas:
		return
	_ghost_canvas = canvas
	if _selected_blueprint_id != &"" or _selected_trap_kind != &"":
		_update_placement_preview()


## Screen lift of the terrain at flat-map point `p` (ADR-0044); 0 when no
## terrain scenery is showing (no profile -> flat 2D GridVisual instead).
func _terrain_lift(p: Vector2) -> float:
	if not _terrain_showing():
		return 0.0
	return _scenery.screen_lift(p)


func _terrain_showing() -> bool:
	return _scenery != null and _scenery.get_terrain() != null and not (_grid_visual != null and _grid_visual.visible)


func _unhandled_input(event: InputEvent) -> void:
	if not _gameplay_root.visible:
		return
	if _pad_cursor.is_active() and not event.is_action(&"game_speed_cycle") \
			and (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return  # the build cursor has the gamepad; the hero does not
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _selected_trap_kind != &"":
			attempt_trap_at(get_global_mouse_position())
			return
		if _selected_blueprint_id == &"":
			if _captive_view.sending_from != Captives.NO_TOWER:
				pick_crew_tower(_tower_id_at(get_global_mouse_position()))
			elif _lane_switch.is_signpost_at(_ground_under(get_global_mouse_position())):
				_lane_switch.try_switch()
			elif _tower_system.is_wave_active():
				overcharge_tower_at(get_global_mouse_position())
			else:
				inspect_tower_at(get_global_mouse_position())
			return
		var pointer: Vector2 = get_global_mouse_position()
		var center: Vector2 = _placement_center(pointer)
		if center != Vector2.INF:
			_attempt_placement_at_world(center)
	elif event is InputEventMouseMotion:
		_update_placement_preview()
	elif event is InputEventKey and event.is_action_pressed(&"start_wave"):
		GEventBus.player_ready.emit()
	elif event is InputEventKey and event.is_action_pressed(&"hold_countdown"):
		GEventBus.countdown_hold_toggled.emit()
	elif event is InputEventKey and event.is_action_pressed(&"auto_start_waves"):
		(_hud as MissionHud).toggle_auto_start()
	elif event is InputEventKey and event.is_action_pressed(&"take_dare"):
		GEventBus.wave_dare_toggle_requested.emit()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"dodge"):
		if _hero.try_roll():
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"switch_stance"):
		if _hero.toggle_stance():
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"switch_lane"):
		if _lane_switch.try_switch():
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"taunt"):
		if _hero_taunt.try_taunt():
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"emote"):
		if _hero.try_emote():
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"throw_bomb"):
		if _throw_bomb(event):
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ultimate"):
		GEventBus.hero_ultimate_activated.emit()
		get_viewport().set_input_as_handled()
	elif _pressed_skill_slot(event) != -1:
		GEventBus.hero_skill_cast_requested.emit(_pressed_skill_slot(event))
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"undo_placement"):
		GEventBus.tower_undo_requested.emit()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"game_speed_cycle"):
		var game_speed: GameSpeed = GameSpeed.find(get_tree())
		if game_speed != null:
			game_speed.cycle()
			get_viewport().set_input_as_handled()


## The skill slot (0-3) `event` casts, or -1: keys 1-4, or gamepad X, LB, RB, RT.
static func _pressed_skill_slot(event: InputEvent) -> int:
	for slot: int in SKILL_ACTIONS.size():
		if event.is_action_pressed(SKILL_ACTIONS[slot]):
			return slot
	return -1


## Attempts to place the currently-selected blueprint on the grid-aligned
## footprint at `cell`. Split out from _unhandled_input so tests can exercise
## the placement-then-cleanup logic without simulating mouse position (see
## mission_scene_test.gd's
## test_successful_placement_clears_selection_and_returns_to_free_cursor).
func _attempt_placement_at(cell: Vector2i) -> bool:
	var data: TowerBlueprintData = GGameDataRegistry.get_all_tower_blueprints().get(_selected_blueprint_id) as TowerBlueprintData
	var size: Vector2i = data.foundation.footprint if data != null else Vector2i.ONE
	return _attempt_placement_at_world(GGrid.footprint_center(cell, size))


## Free placement: attempts to place the selected blueprint's square centred
## on `center` (world units).
func _attempt_placement_at_world(center: Vector2) -> bool:
	var blueprint_id: StringName = _selected_blueprint_id
	var placed: bool = _tower_system.place_tower_at(blueprint_id, center)
	if placed:
		# design/ux/interaction-patterns.md line 61: "Confirm action ...
		# returns cursor to free-cursor mode." Without this, the stale
		# selection kept showing the invalid-placement (red) cursor over
		# the tower just placed the next time the mouse crossed its cell.
		_selected_blueprint_id = &""
		_update_placement_preview()
	else:
		_spawn_placement_reject_flash(center, blueprint_id)
	return placed


## Selects the placed tower under `pointer` (world units, height-aware on
## terrain) and emits tower_inspected with its targeting mode; a click on
## anything else emits tower_inspected(-1, "") to clear the selection. Then
## offers the tower's upgrade branches (tower_specialization_offered) and
## shows its veterancy (tower_veterancy_shown). Returns the selected tower id or -1.
## Example: inspect_tower_at(get_global_mouse_position())
func inspect_tower_at(pointer: Vector2) -> int:
	var tower_id: int = _tower_id_at(pointer)
	_inspect_tower(tower_id)
	return tower_id


## The tower on the card and the line shown for it.
var _inspected_id: int = -1
var _holds_line: String = ""


## Keeps the card's "Eggs: 2 of 4" line up to date.
func _refresh_holds_line() -> void:
	var line: String = _tower_system.holds_line(_inspected_id) if _inspected_id != -1 else ""
	if line != _holds_line:
		_holds_line = line
		GEventBus.tower_holds_shown.emit(line)


# ---------------------------------------------------------------------------
# Sending a villager to another tower (captives spec, slice 3)
# ---------------------------------------------------------------------------

var _crew_shown: Array = [&"", false]


## Keeps the card's Send button up to date, and ends the picking once nobody can go.
func _refresh_crew_shown() -> void:
	if _captives.get_send_targets(_captive_view.sending_from).is_empty():
		_captive_view.sending_from = Captives.NO_TOWER
	var sending: bool = _captive_view.sending_from != Captives.NO_TOWER
	_captive_view.send_to = _hovered_tower_id() if sending else Captives.NO_TOWER
	var can_go: bool = not _captives.get_send_targets(_inspected_id).is_empty()
	var shown: Array = [_captives.crew_at(_inspected_id).trade if can_go else &"", sending]
	if shown != _crew_shown:
		_crew_shown = shown
		GEventBus.tower_crew_shown.emit(shown[0], shown[1])


func _on_crew_send_requested(tower_id: int) -> void:
	var starts: bool = _captive_view.sending_from == Captives.NO_TOWER
	_disarm()
	if starts:
		_captive_view.sending_from = tower_id
		if _pad_cursor.is_active():
			_pad_cursor.release_hud()


## The tower picked for the villager: they go there and its card opens. A tower they are no
## use to says so and the picking goes on; their own or none (-1) ends it.
## Example: pick_crew_tower(tower_id)
func pick_crew_tower(tower_id: int) -> void:
	var from: int = _captive_view.sending_from
	if tower_id == from or tower_id == -1:
		_captive_view.sending_from = Captives.NO_TOWER
	elif _captives.send_crew(from, tower_id):
		_captive_view.sending_from = Captives.NO_TOWER
		GEventBus.cue_requested.emit(&"hero_emoted_wave")
		_inspect_tower(tower_id)
	else:
		GEventBus.cue_requested.emit(&"ui_denied")
		var tower_vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
		TowerOverchargeGlow.spawn_note(tower_vis, _overcharge_note_spot(tower_vis), tr("CREW_NO_USE"), Color(1.0, 0.62, 0.5))


func _inspect_tower(tower_id: int) -> void:
	_inspected_id = tower_id
	GEventBus.tower_inspected.emit(tower_id, _tower_system.get_targeting_mode(tower_id))
	GEventBus.tower_specialization_offered.emit(tower_id,
			_tower_system.specialization_paths_for(tower_id), _tower_system.specialization_cost(tower_id),
			_tower_system.get_specialization(tower_id))
	GEventBus.tower_veterancy_shown.emit(tower_id, _tower_system.get_rank(tower_id),
			_tower_system.get_kills(tower_id))
	GEventBus.tower_sell_value_shown.emit(tower_id, _tower_system.sell_refund(tower_id))


## The placed tower under `pointer` (world units, height-aware on terrain), or -1.
func _tower_id_at(pointer: Vector2) -> int:
	var tower_id: int = GGrid.get_occupant(GGrid.world_to_cell(_ground_under(pointer)))
	return tower_id if _tower_system.placed_towers.has(tower_id) else _tower_body_at(pointer)


## A tower stands taller than its cell: the one whose body is drawn under `pointer`, the
## front one if two overlap, or -1.
func _tower_body_at(pointer: Vector2) -> int:
	var found: int = -1
	var front: float = -INF
	for tower_id: int in _tower_visuals:
		var vis: TowerInstance = _tower_visuals[tower_id] as TowerInstance
		if vis == null or not is_instance_valid(vis) or not _tower_system.placed_towers.has(tower_id):
			continue
		var top: float = SabotageEffect.crown_y_for(vis)
		var body := Rect2(vis.position + Vector2(-TOWER_BODY_HALF_WIDTH, top), Vector2(TOWER_BODY_HALF_WIDTH * 2.0, -top))
		if body.has_point(pointer) and vis.position.y > front:
			front = vis.position.y
			found = tower_id
	return found


## The tower under the mouse. -1 for none, while a tower or trap is being placed (the
## placement preview shows ranges then) and when the pointer is on the HUD.
func _hovered_tower_id() -> int:
	if _pad_cursor.is_active():
		return _tower_in_cell(_pad_cursor.get_cell())
	if not _gameplay_root.visible or _selected_blueprint_id != &"" or _selected_trap_kind != &"" \
			or get_viewport().gui_get_hovered_control() != null:
		return -1
	return _tower_id_at(get_global_mouse_position())


## Shows the reach of the selected tower and of `hovered` (-1 = none).
func _update_tower_reach(hovered: int) -> void:
	var rings: Array[Dictionary] = []
	if _selected_blueprint_id == &"" and _selected_trap_kind == &"":
		for tower_id: int in _tower_visuals:
			var vis: TowerInstance = _tower_visuals[tower_id] as TowerInstance
			if vis != null and is_instance_valid(vis) and (tower_id == hovered or vis.is_selected()):
				rings.append_array(_tower_system.reach_rings(tower_id, vis.position, _effect_spot(tower_id, vis)))
	_reach_overlay.show_rings(rings)


## Where a tower's effect circle is drawn: on its target, else on the nearest road it
## can hit, else on the rim of its range.
func _effect_spot(tower_id: int, vis: TowerInstance) -> Vector2:
	var state: TowerMissionState = _tower_system.placed_towers.get(tower_id) as TowerMissionState
	if state == null or _tower_system.effect_radius_px(state) <= 0.0:
		return vis.position
	var spot: Vector2 = vis.get_aim_position()
	if spot == Vector2.INF:
		var from: Vector2 = state.world_position
		var reach: float = WorldRange.radius_px(_tower_system.reach_cells_of(state))
		var blind: float = _blind_radius_px(state.focus.min_range_cells)
		var best: float = reach
		spot = from + Vector2(reach, 0.0)
		for cell: Vector2i in GGrid.get_walkable_cell_map():
			if GGrid.get_cell_type(cell) != GGrid.CellType.PATH:
				continue
			var road: Vector2 = GGrid.cell_to_world(cell)
			var away: float = from.distance_to(road)
			if away <= best and away > blind:
				best = away
				spot = road
	return spot - Vector2(0.0, _terrain_lift(spot))


## The ground point drawn under `pointer` (world units).
func _ground_under(pointer: Vector2) -> Vector2:
	return _scenery.screen_to_ground(pointer) if _terrain_showing() else pointer


## Overcharge (2026-12-12): during a wave a click on a placed tower
## overcharges it (TowerSystem.overcharge_tower). Returns the result, or
## TowerSystem.OVERCHARGE_UNKNOWN when no tower is under the pointer.
## Example: overcharge_tower_at(get_global_mouse_position())
func overcharge_tower_at(pointer: Vector2) -> StringName:
	var tower_id: int = _tower_id_at(pointer)
	if tower_id == -1:
		return TowerSystem.OVERCHARGE_UNKNOWN
	return _tower_system.overcharge_tower(tower_id)


func _on_tower_overcharged(tower_id: int, duration: float) -> void:
	var tower_vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
	if tower_vis == null:
		return
	tower_vis.play_overcharge(duration)
	TowerOverchargeGlow.spawn_note(tower_vis, _overcharge_note_spot(tower_vis),
			tr("OVERCHARGE_NOTE_ACTIVE"), TowerOverchargeGlow.CORE_COLOR)


## A refused overcharge says why over the tower ("Ready in 12s", "Need 4g").
func _on_tower_overcharge_denied(tower_id: int, reason: StringName, cooldown_left: float, cost: int) -> void:
	var tower_vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
	if tower_vis == null:
		return
	var text: String = ""
	match reason:
		TowerSystem.OVERCHARGE_COOLING:
			text = tr("OVERCHARGE_NOTE_COOLING") % ceili(cooldown_left)
		TowerSystem.OVERCHARGE_NO_GOLD:
			text = tr("OVERCHARGE_NOTE_NO_GOLD") % cost
		TowerSystem.OVERCHARGE_NO_EFFECT:
			text = tr("OVERCHARGE_NOTE_NO_EFFECT")
		_:
			return
	TowerOverchargeGlow.spawn_note(tower_vis, _overcharge_note_spot(tower_vis), text, Color(1.0, 0.62, 0.5))


func _overcharge_note_spot(tower_vis: TowerInstance) -> Vector2:
	return Vector2(0.0, SabotageEffect.crown_y_for(tower_vis) - TowerOverchargeGlow.RING_RADIUS - 4.0)


## Selected-tower highlight (2026-12-09): the tower picked by a click shows
## a gold ring at its foot; every other tower's ring clears (-1 clears all).
func _on_tower_inspected(tower_id: int, _targeting_mode: String) -> void:
	for id: int in _tower_visuals:
		var vis: TowerInstance = _tower_visuals[id] as TowerInstance
		if vis != null and is_instance_valid(vis):
			vis.set_selected(id == tower_id)


# ---------------------------------------------------------------------------
# Gamepad building (2027-01-01)
# ---------------------------------------------------------------------------

func _setup_pad_cursor() -> void:
	_pad_cursor = PadBuildCursor.new()
	_pad_cursor.name = "PadBuildCursor"
	_pad_cursor.can_open = func() -> bool: return _gameplay_root.visible
	_pad_cursor.lift_source = _terrain_lift
	_dynamic_visuals_root.add_child(_pad_cursor)
	_pad_cursor.opened.connect(_on_pad_opened)
	_pad_cursor.closed.connect(_on_pad_closed)
	_pad_cursor.moved.connect(func(_cell: Vector2i) -> void: _update_placement_preview())
	_pad_cursor.confirmed.connect(_on_pad_confirmed)
	_pad_cursor.cancelled.connect(_on_pad_cancelled)
	_pad_cursor.hud_left.connect(_on_pad_hud_left)
	_pad_cursor.wave_action_pressed.connect(_on_pad_overcharge)
	_pad_cursor.undo_pressed.connect(func() -> void: GEventBus.tower_undo_requested.emit())
	_pad_cursor.ready_pressed.connect(func() -> void: GEventBus.player_ready.emit())
	_pad_cursor.hold_pressed.connect(func() -> void: GEventBus.countdown_hold_toggled.emit())
	_pad_cursor.auto_start_pressed.connect(func() -> void: (_hud as MissionHud).toggle_auto_start())


func _is_armed() -> bool:
	return _selected_blueprint_id != &"" or _selected_trap_kind != &"" or _captive_view.sending_from != Captives.NO_TOWER


## The placed tower standing in `cell`, or -1.
func _tower_in_cell(cell: Vector2i) -> int:
	var tower_id: int = GGrid.get_occupant(cell)
	return tower_id if _tower_system.placed_towers.has(tower_id) else -1


## An open boon offer comes first; B leaves it for the map.
func _on_pad_opened() -> void:
	_hero.input_enabled = false
	(_hud as MissionHud).focus_boon_offer()


func _on_pad_closed() -> void:
	_hero.input_enabled = true
	_disarm()


## A on the map: place what is armed, else open the tower's options, the lane switch or
## the build list for this cell.
func _on_pad_confirmed(cell: Vector2i) -> void:
	if _selected_blueprint_id != &"":
		_attempt_placement_at(cell)
		return
	if _selected_trap_kind != &"":
		_attempt_trap(cell)
		return
	var tower_id: int = _tower_in_cell(cell)
	if _captive_view.sending_from != Captives.NO_TOWER:
		pick_crew_tower(tower_id)
		return
	_inspect_tower(tower_id)
	if tower_id != -1:
		(_hud as MissionHud).focus_tower_actions()
	elif _lane_switch.is_signpost_at(GGrid.cell_to_world(cell)):
		_lane_switch.try_switch()
	else:
		(_hud as MissionHud).focus_build_list(_pad_last_choice, GGrid.get_cell_type(cell) == Grid.CellType.PATH)


func _on_pad_cancelled() -> void:
	if _is_armed():
		_disarm()
	else:
		_pad_cursor.close()


func _on_pad_hud_left() -> void:
	_inspect_tower(-1)
	_disarm()


## A tile was pressed: the map takes the gamepad back, with the ghost on the cursor's cell.
func _on_pad_choice(choice: StringName) -> void:
	if _pad_cursor.is_active():
		_pad_last_choice = choice
		_pad_cursor.release_hud()


## Back to the free cursor; also hides the stats of a tile that was only looked at.
func _disarm() -> void:
	if _selected_trap_kind != &"":
		GEventBus.trap_selected.emit(&"")
	_captive_view.sending_from = Captives.NO_TOWER
	_selected_blueprint_id = &""
	_update_placement_preview()


## Nothing can be built during a wave, and a tower still armed would keep its range
## circles up and swallow the clicks that overcharge towers. The next break starts with no
## tower selected, as its new card does.
func _on_wave_started(_wave_number: int, _total_waves: int, _difficulty: float) -> void:
	_disarm()
	_inspect_tower(-1)


## During a wave A overcharges the tower nearest the hero, ready ones first.
func _on_pad_overcharge() -> void:
	_refresh_pad_target()
	if _pad_target_id != -1:
		_tower_system.overcharge_tower(_pad_target_id)


## Rings that tower, so the player sees what A will do before pressing it.
func _refresh_pad_target() -> void:
	var target: int = -1
	if _pad_cursor.is_wave_action_available() and _living_hero_position() != Vector2.INF:
		target = _tower_system.overcharge_target(_living_hero_position())
	var vis: TowerInstance = _tower_visuals.get(target) as TowerInstance
	if not is_instance_valid(vis):
		target = -1
	if target == _pad_target_id:
		return
	_pad_target_id = target
	if _pad_target_ring != null:
		_pad_target_ring.queue_free()
		_pad_target_ring = null
	if target == -1:
		return
	_pad_target_ring = TowerSelectionRing.new()
	_pad_target_ring.name = "PadTargetRing"
	_pad_target_ring.crown_y = SabotageEffect.crown_y_for(vis)
	_pad_target_ring.position = vis.position
	_dynamic_visuals_root.add_child(_pad_target_ring)


func _pad_overcharge_text() -> String:
	var wait: float = _tower_system.overcharge_cooldown_remaining(_pad_target_id)
	if wait > 0.0:
		return tr("HUD_PAD_OVERCHARGE_WAIT") % ceili(wait)
	return tr("HUD_PAD_OVERCHARGE") % _tower_system.overcharge_cost(_pad_target_id)


func _refresh_pad_prompts() -> void:
	_pad_cursor.show_marker = not _is_armed()
	var prompts: Array = []
	if _pad_target_id != -1:
		prompts = [["A", _pad_overcharge_text()]]
	elif not _pad_cursor.wants_prompts():
		pass
	elif not _pad_cursor.is_active():
		prompts = [["A", "HUD_PAD_BUILD"]]
	elif _pad_cursor.is_in_hud():
		prompts = [["A", "HUD_PAD_SELECT"], ["B", "HUD_PAD_BACK"]]
	elif _is_armed():
		prompts = [["A", "HUD_PAD_PLACE"], ["B", "HUD_PAD_CANCEL"]]
	else:
		var on_tower: bool = _tower_in_cell(_pad_cursor.get_cell()) != -1
		prompts = [["A", "HUD_PAD_TOWER" if on_tower else "HUD_PAD_BUILD_HERE"], ["B", "HUD_PAD_DONE"],
				["X", "HUD_PAD_UNDO"], ["Y", "HUD_PAD_START_WAVE"], ["LB", "HUD_HOLD"]]
	(_hud as MissionHud).show_pad_prompts(prompts)


## The Hero's live world position for gridless range checks (Vector2.INF if gone).
func _hero_world_position() -> Vector2:
	if _hero == null or not is_instance_valid(_hero):
		return Vector2.INF
	return _hero.global_position


## Where the selected blueprint's square would go for a pointer at `pointer`
## (world units): centred under it, snapped to the grid within
## placement_snap_cells. Vector2.INF when nothing is selected.
func _placement_center(pointer: Vector2) -> Vector2:
	var data: TowerBlueprintData = GGameDataRegistry.get_all_tower_blueprints().get(_selected_blueprint_id) as TowerBlueprintData
	if data == null:
		return Vector2.INF
	# Height-aware picking (ADR-0044): the ground point drawn under the pointer,
	# so clicking a hilltop places on the hilltop, not the flat cell behind it.
	if _terrain_showing():
		pointer = _scenery.screen_to_ground(pointer)
	return GGrid.snap_center(pointer, data.foundation.footprint, placement_snap_cells)


## design/gdd/tower.md "Placement Rejected" Visual/Audio Requirements:
## "Footprint cells flash red (2–3 rapid pulses, ~0.4s), then return to
## normal grid state." Fires for every rejection gate (phase/resource/
## footprint/path) uniformly — place_tower() collapses all 4 into a single
## bool, so this can't (and per the GDD doesn't need to) distinguish why.
func _spawn_placement_reject_flash(center: Vector2, blueprint_id: StringName) -> void:
	var blueprints: Dictionary = GGameDataRegistry.get_all_tower_blueprints()
	var data: TowerBlueprintData = blueprints.get(blueprint_id) as TowerBlueprintData
	if data == null:
		return
	var footprint: Vector2i = data.foundation.footprint
	var flash: Node2D = PlacementRejectFlashScene.instantiate()
	_dynamic_visuals_root.add_child(flash)
	flash.global_position = center - Vector2(0.0, _terrain_lift(center))  # on the hilltop clicked
	flash.configure(Vector2(footprint) * CELL_SIZE)


## Grid Placement Cursor (design/ux/interaction-patterns.md) — this scene
## owns the real TowerSystem reference, so it computes the hover preview and
## forwards the result via EventBus rather than Mission HUD holding a direct
## TowerSystem reference of its own (see tower_placement_preview_updated's
## own doc comment in event_bus.gd for the full rationale).
func _update_placement_preview() -> void:
	_night_overlay.show_ghost_light(Vector2.ZERO, 0.0)
	if _selected_blueprint_id == &"" or _selected_trap_kind != &"":
		_constellation_overlay.show_ghost([], Vector2.ZERO)
	if _selected_trap_kind != &"":
		_range_overlay.clear_rings()
		_update_trap_preview()
		return
	if _selected_blueprint_id == &"":
		_range_overlay.clear_rings()
		GEventBus.tower_placement_preview_updated.emit(Vector2i(-1, -1), Vector2i.ZERO, false)
		return
	var blueprints: Dictionary = GGameDataRegistry.get_all_tower_blueprints()
	var data: TowerBlueprintData = blueprints.get(_selected_blueprint_id) as TowerBlueprintData
	if data == null:
		return
	var size: Vector2i = data.foundation.footprint
	var center: Vector2 = GGrid.footprint_center(_pad_cursor.get_cell(), size) if _pad_cursor.is_active() \
			else _placement_center(get_global_mouse_position())
	var preview: PlacementPreview = _tower_system.get_placement_preview_at(_selected_blueprint_id, center)
	var lift: float = _terrain_lift(center)
	GEventBus.tower_placement_preview_updated.emit(GGrid.logical_top_left(center, size), size, preview.valid,
			center, GGrid.covered_cells(GGrid.square_rect(center, size)), lift, preview.cost)
	_update_range_overlay(center, lift, preview.valid)
	var formed: Array[ConstellationInstance] = []
	if preview.valid:
		formed = _constellation.would_form(GGrid.logical_top_left(center, size), TowerSystem.star_sign(data))
	_constellation_overlay.show_ghost(formed, center - Vector2(0.0, lift))
	_night_overlay.show_ghost_light(center,
			WorldRange.radius_px(_night_lights.tower_light_cells(data.weapon, data.focus)))


## Where a placed tower stands on the screen, for ConstellationOverlay; INF without a visual.
func _tower_foot(tower_id: int) -> Vector2:
	var vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
	return vis.position if vis != null and is_instance_valid(vis) else Vector2.INF


## Placement range preview: the ghost's reach at `center` (drawn `lift` px up
## the screen, on the hilltop) and every placed tower's reach at its visual.
func _update_range_overlay(center: Vector2, lift: float, valid: bool) -> void:
	var reach: int = _tower_system.preview_reach_cells(_selected_blueprint_id, center)
	if reach <= 0:
		_range_overlay.clear_rings()
		return
	var data: TowerBlueprintData = GGameDataRegistry.get_all_tower_blueprints().get(_selected_blueprint_id) as TowerBlueprintData
	var ghost_aura: bool = data != null and data.weapon != null and data.weapon.projectile_type == "AURA"
	var others: Array[Dictionary] = []
	for tower_id: int in _tower_system.placed_towers:
		var state: TowerMissionState = _tower_system.placed_towers[tower_id] as TowerMissionState
		var vis: TowerInstance = _tower_visuals.get(tower_id) as TowerInstance
		if reach >= TowerSystem.WHOLE_MAP_CELLS or state.focus != null and state.focus.whole_map:
			continue  # the whole map overlaps with everything
		others.append({
			"center": vis.position if vis != null else state.world_position,
			"radius": WorldRange.radius_px(_tower_system.reach_cells_of(state)),
			"aura": state.weapon != null and state.weapon.projectile_type == "AURA",
			"min_radius": _blind_radius_px(state.focus.min_range_cells if state.focus != null else 0),
		})
	_range_overlay.show_rings(center - Vector2(0.0, lift), WorldRange.radius_px(reach), ghost_aura, valid, others,
			_blind_radius_px(_tower_system.min_reach_cells(_selected_blueprint_id)))


## World radius of a siege tower's blind zone; 0 when it has none.
func _blind_radius_px(cells: int) -> float:
	return WorldRange.radius_px(cells) if cells > 0 else 0.0


# ---------------------------------------------------------------------------
# Path traps (2026-12-13)
# ---------------------------------------------------------------------------

func _on_trap_selected(trap_kind: StringName) -> void:
	_selected_trap_kind = trap_kind
	if trap_kind != &"":
		_selected_blueprint_id = &""
		_captive_view.sending_from = Captives.NO_TOWER
		_on_pad_choice(trap_kind)
	_update_placement_preview()


## The lane cell under `pointer` (world units, height-aware on terrain).
func _trap_cell_at(pointer: Vector2) -> Vector2i:
	if _terrain_showing():
		pointer = _scenery.screen_to_ground(pointer)
	return GGrid.world_to_cell(pointer)


## Lays the armed trap on the lane cell under `pointer`. Success disarms it
## (back to the free cursor, like a tower); a refusal flashes the cell red.
## Returns the new trap id or -1.
## Example: attempt_trap_at(get_global_mouse_position())
func attempt_trap_at(pointer: Vector2) -> int:
	return _attempt_trap(_trap_cell_at(pointer))


func _attempt_trap(cell: Vector2i) -> int:
	var trap_id: int = _path_traps.place_trap(_selected_trap_kind, cell)
	if trap_id == -1:
		var center: Vector2 = GGrid.cell_to_world(cell)
		var flash: Node2D = PlacementRejectFlashScene.instantiate()
		_dynamic_visuals_root.add_child(flash)
		flash.global_position = center - Vector2(0.0, _terrain_lift(center))
		flash.configure(Vector2.ONE * CELL_SIZE)
		return -1
	_selected_trap_kind = &""
	GEventBus.trap_selected.emit(&"")
	return trap_id


func _update_trap_preview() -> void:
	var cell: Vector2i = _pad_cursor.get_cell() if _pad_cursor.is_active() \
			else _trap_cell_at(get_global_mouse_position())
	var res: TrapResource = PathTraps.catalog().get(_selected_trap_kind) as TrapResource
	if res == null or not GGrid.is_in_bounds(cell):
		GEventBus.tower_placement_preview_updated.emit(Vector2i(-1, -1), Vector2i.ZERO, false)
		return
	var center: Vector2 = GGrid.cell_to_world(cell)
	GEventBus.tower_placement_preview_updated.emit(cell, Vector2i.ONE,
			_path_traps.can_place(_selected_trap_kind, cell), center, [cell], _terrain_lift(center), res.cost)


func _on_trap_placed(trap_id: int, trap_kind: StringName, world_position: Vector2) -> void:
	var res: TrapResource = PathTraps.catalog().get(trap_kind) as TrapResource
	var vis := PathTrapVisual.new()
	vis.name = "PathTrap_%d" % trap_id
	_dynamic_visuals_root.add_child(vis)
	vis.global_position = world_position - Vector2(0.0, _terrain_lift(world_position))
	vis.configure(trap_kind, res.charges if res != null else 1)
	vis.set_lane_horizontal(_lane_comes_sideways(GGrid.world_to_cell(world_position)))
	_trap_visuals[trap_id] = vis


## True when monsters walk into `cell` from its left or right; on a corner that is the
## stretch before the turn.
func _lane_comes_sideways(cell: Vector2i) -> bool:
	for spawn: Vector2i in GGrid.get_spawn_cells():
		for goal: Vector2i in GGrid.get_goal_cells():
			var lane: Array[Vector2i] = [spawn]
			lane.append_array(GPathfindingSystem.find_path_to(spawn, goal))
			var at: int = lane.find(cell)
			if at > 0:
				return lane[at].y == lane[at - 1].y
	return _path_traps.lane_runs_horizontal(cell)


func _on_trap_triggered(trap_id: int, hit_count: int, charges_left: int) -> void:
	var vis: PathTrapVisual = _trap_visuals.get(trap_id) as PathTrapVisual
	if vis != null and is_instance_valid(vis):
		vis.trigger(charges_left, hit_count)


func _on_trap_removed(trap_id: int, broken: bool) -> void:
	var vis: PathTrapVisual = _trap_visuals.get(trap_id) as PathTrapVisual
	_trap_visuals.erase(trap_id)
	if vis != null and is_instance_valid(vis):
		vis.remove(broken)
