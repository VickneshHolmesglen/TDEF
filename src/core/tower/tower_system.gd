class_name TowerSystem
extends Node

## Scene-instanced Tower System. NOT an Autoload.
##
## Control manifest rule: Autoloads must not own per-mission state.
## TowerSystem owns _current_phase, _placed_towers, _monster_cache —
## all per-mission state — so it is scene-instanced (same pattern as MonsterManager).
##
## Gold balance is NOT owned here — GMissionEconomy (Autoload, ADR-0018) is the
## sole owner. Gate 2 reads it live via GMissionEconomy.can_afford(); place_tower()/
## sell_tower() emit signed resources_changed deltas (never absolute balances) —
## TowerSystem does not subscribe to resources_changed.
##
## ADR-0008: 4-gate placement, duplicate_deep() component isolation at commit,
##   get_placement_preview() runs Gates 1–3 only (never Gate 4).
## Amendment 2026-07-19 (implementation catch-up): _tower_table now holds
##   TowerBlueprintData (4-component-composed) instead of the flat TowerData;
##   duplicate_deep() is genuinely called at placement commit now, not deferred.

enum Phase { UNKNOWN, SCOUT, INTERMISSION, WAVE_ACTIVE, MISSION_COMPLETE, DEFEAT }

## 2026-08-17 (Tower Components mission-end surplus grant): ResourceEconomy
## (an Autoload, with no existing reference to the scene-instanced
## TowerSystem) discovers the one real per-mission instance via this group at
## MISSION_COMPLETE, matching the discovery pattern crafting.gd/
## tower_assembly.gd already use for the reverse direction (a scene-instanced
## system finding another shell-owned instance).
const GROUP_NAME: StringName = &"tower_system"
## resources_changed source of a sale or undo refund.
const SOLD_SOURCE: StringName = &"tower_sold"

## Formula 1c (design/gdd/tower.md) — splash damage fraction at the outer edge
## of a BALLISTIC weapon's aoe_radius_cells. 1.0 at distance 0 (the primary
## target, handled separately) linearly interpolates down to this value at
## distance == aoe_radius_cells.
const MIN_SPLASH_FALLOFF: float = 0.40

## TD-tower-008 fix — Support/AURA buff duration. A Support tower's pulse
## refreshes every allied TowerMissionState.damage_buff_remaining in its
## radius to this many seconds; _tick_combat() decays it toward 0 every
## frame. Deliberately NOT "reapply forever until a pulse stops reaching
## you" (that would need no timer, but would also mean a buffed tower that
## walks out of every Support tower's radius mid-wave keeps its bonus
## forever with nothing to ever clear it -- there's no monster_died-style
## terminal event for "this tower stopped being in range"). A flat buffer
## comfortably longer than any authored Support weapon's own attack
## interval (Rally Banner: attack_speed=1.0 -> 1.0s between pulses) means a
## tower still in range never visibly flickers the buff off between pulses,
## while one that leaves range fades out within one duration window instead
## of holding the bonus indefinitely.
const AURA_BUFF_DURATION: float = 2.0

## TD-tower-008 fix — safety clamp on aura_effect_value applied at
## consumption time, not authoring time (WeaponComponent.validate() leaves
## this field's upper bound unbounded on purpose -- tower.md's own schema
## table says "Upper bound is effect-type-dependent; D&S System owns the
## valid range per effect_id" -- this constant is that owned range for the
## one effect_id actually implemented so far, "damage_buff").
const MAX_DAMAGE_BUFF_FRACTION: float = 1.0

## Support aura variety (2026-12-12): the War Drum's "haste" aura adds this
## fraction of attack speed at most (+50%), and the Seer's Lantern's
## "range_buff" aura adds at most this many whole cells of attack range.
## Like the damage cap, applied at consumption time.
const MAX_HASTE_FRACTION: float = 0.5
const MAX_RANGE_BUFF_CELLS: int = 2

## Tower veterancy (design/quick-specs/tower-veterancy-2026-11-04.md): kills
## needed for ranks 1, 2 and 3, and the damage bonus per rank (multiplies
## the final hit, like the aura buff). Rank 3 = +24% damage.
const VETERANCY_KILL_THRESHOLDS: Array[int] = [5, 15, 30]
const VETERANCY_DAMAGE_PER_RANK: float = 0.08
## Attack speed bonus per veterancy rank (2026-12-13), on top of the damage
## bonus. Rank 3 = +15% attack speed (x1.43 DPS together with +24% damage).
const VETERANCY_ATTACK_SPEED_PER_RANK: float = 0.05

## Chain lightning (backlog 2026-12-13): how far (cells, WorldRange) a hit can
## arc to the next monster, and the share of the previous jump's damage each
## jump keeps (15 -> 9.75 -> 6.3 -> 4.1 for the Storm Turret's three jumps).
const CHAIN_RANGE_CELLS: int = 2
const CHAIN_DAMAGE_FALLOFF: float = 0.65

## Projectile types that never reach a flying monster.
const GROUND_ONLY_TYPES: Array[String] = ["BALLISTIC", "QUAKE", "ROLL", "SWALLOW", "BROOD", "WALL"]

## Boss towers (boss-blueprints spec 2026-12-27): how far from its middle a rolling
## boulder hits (px; the lane is a cell wide), and the share of the tower's hit
## that the wisp of one spirit deals.
const BOULDER_REACH_PX: float = 40.0
const SPIRIT_DAMAGE_SHARE: float = 0.5
## The Mire Maw spits a monster out this many cells back up the road. It holds it
## for this share of its attack interval, but never shorter than the seconds.
const SPIT_CELLS: int = 3
const MOTH_PERCH_GAP_PX: float = 34.0  ## a second moth sits this far beside the first
const SWALLOW_SHARE: float = 0.95
const MIN_SWALLOW_SECONDS: float = 0.9
## Hatchlings of a Brood Nest leave one after another, this many seconds apart.
const HATCH_GAP: float = 0.16
## A Duskbinder ties its target to monsters up to this far from it, for this long.
const BIND_REACH_PX: float = 2.5 * WorldRange.CELL_PX
const BIND_SECONDS: float = 4.0
## A Warden's Wall rests this long before it raises the next one, looks for
## someone to stop this often, and strikes first this long after it rose.
const WALL_REST: float = 4.0
const WALL_LOOK_GAP: float = 0.2
const WALL_FIRST_BLOW: float = 0.7
## A boss that smashes the wall runs onto its spikes: this many of the tower's hits.
const WALL_SMASH_SHARE: float = 3.0
## How far a Sporecap's toadstool bursts, and how many one tower keeps growing;
## one more and its oldest withers.
const TOADSTOOL_BURST_PX: float = 1.3 * WorldRange.CELL_PX
const TOADSTOOL_CAP: int = 8
## Reach of a FocusComponent.whole_map tower, in cells: farther than any map.
const WHOLE_MAP_CELLS: int = 100
## A Rift Obelisk's hit grows with distance up to this many cells.
const RIFT_FAR_CELLS: float = 10.0
## When its monster falls first, the blade takes another one this near.
const RIFT_CATCH_PX: float = 1.0 * WorldRange.CELL_PX

## Anti-air (backlog 2026-12-15): the FoundationComponent.bonus_damage_vs_tags
## key every flying monster matches, whatever its archetype tag.
const FLYING_TAG: StringName = &"flying"

# ---------------------------------------------------------------------------
# Public state — readable by tests and other mission-scene systems
# ---------------------------------------------------------------------------

## Placed towers keyed by integer instance id (auto-increments from 1).
var placed_towers: Dictionary = {}  # int tower_id → TowerMissionState

## Blueprint lookup table. Populated from GGameDataRegistry in production
## (_ready(), S5-01) if empty at that point; tests inject directly into this
## table before add_child() triggers _ready(), which leaves it non-empty and
## therefore skips the production population step below.
var _tower_table: Dictionary = {}   # StringName blueprint_id → TowerBlueprintData

# ---------------------------------------------------------------------------
# Internal state
# ---------------------------------------------------------------------------

var _tower_id_counter: int = 0
var _current_phase: Phase = Phase.UNKNOWN

## Entity position/HP cache (TR-tower-003: no direct MonsterEntity refs).
## Keyed by entity_id: int → {cell: Vector2i, hp: float, is_armored: bool,
## archetype_tag: StringName, elemental_resistances: Dictionary}. The last 2
## keys added by Tower Stats System Phase 1 (player-requested 2026-08-16) —
## see _on_monster_spawned()'s own doc comment for the is_armored bugfix
## that came with them.
var _monster_cache: Dictionary = {}
## Night missions (2026-12-25): monster_in_dark_source(entity_id) -> bool, true
## while no light reaches the monster (NightLights.is_in_dark). Unset = daylight.
var monster_in_dark_source: Callable = Callable()
## Hero cell for the stealth reveal rule (2026-11-02). (-1, -1) = no living Hero.
var _hero_cell: Vector2i = Vector2i(-1, -1)

## Gridless ranges (option C, 2026-11-04): every range, splash, aura and
## reveal check is a WorldRange circle between true positions. These sources
## give live positions and are injected by MissionScene:
##   monster_position_source(entity_id) -> Vector2 (Vector2.INF when unknown)
##   hero_position_source() -> Vector2 (Vector2.INF when unknown)
## When unset (unit fixtures) a monster or the Hero is measured from the centre
## of its cached cell.
var monster_position_source: Callable = Callable()
## Leading shots (2026-12-14): monster_lead_source(entity_id, seconds) -> Vector2,
## where the monster will be after `seconds` (Vector2.INF when unknown). Lobbed
## (BALLISTIC) shots aim there. Unset = aim at the live position.
var monster_lead_source: Callable = Callable()
## Burrowers (2026-12-07): monster_targetable_source(entity_id) -> bool, false
## while the monster is underground. Injected by MissionScene; unset = all targetable.
var monster_targetable_source: Callable = Callable()

const RULES = preload("res://src/core/combat_rules.tres")
const CombatRegistry = preload("res://src/core/monster/combat_registry.gd")
## Bound by the mission. Standalone consumers can still use event snapshots.
var combat_registry: CombatRegistry
var hero_position_source: Callable = Callable()
## Boss towers (2026-12-27): monster_health_source(entity_id) -> float, the share
## of its health a monster has left. An executioner tower goes for those it can
## finish. Injected by MissionScene; unset = no preference.
var monster_health_source: Callable = Callable()
## Boss towers: monster_trail_source(entity_id, distance_px) -> PackedVector2Array,
## the road behind a monster, nearest point first. A boulder rolls back along it.
var monster_trail_source: Callable = Callable()
## Boulders in the air or rolling.
var _boulders: Array[TowerBoulder] = []

## MonsterManager.swallow: (entity_id, tower_id, seconds, cells back) -> bool.
## Injected by MissionScene; without it a Mire Maw only lashes.
var monster_swallow_sink: Callable = Callable()

var _moths: Array[TowerMoth] = []

## Hatchlings on the run.
var _hatchlings: Array[TowerHatchling] = []

## MonsterManager.bind_shadows: (entity_ids, tower_id, share, seconds) -> bool.
## Injected by MissionScene; without it a Duskbinder only strikes.
var shadow_bind_sink: Callable = Callable()

## MonsterManager.raise_wall: (entity_id, tower_id, seconds) -> RoadWall or null.
## Injected by MissionScene; without it a Warden's Wall does nothing.
var road_wall_sink: Callable = Callable()

## Monsters with spores on them -> the Sporecap they are from.
var _spored: Dictionary[int, int] = {}
var _toadstools: Array[Toadstool] = []

## The ray of each Prism Horn that has fired, by tower id.
var _rays: Dictionary[int, PrismRay] = {}
var _rift_strikes: Array[RiftStrike] = []

## DI seams — untyped so RefCounted stubs work in unit tests.
var _grid = null
var _pathfinding = null

## ADR-0019 fix — child node, TowerSystem's own owned domain (not a
## cross-system reference). Test harnesses may inject a stub here before
## add_child() triggers _ready(), same DI pattern as _grid/_pathfinding.
var _projectile_manager: ProjectileManager = null

# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

## Sell refund share for a tower that has already stood through a wave.
const SELL_REFUND_FRACTION: float = 0.4

## Build-phase undo (2026-12-14): towers placed since the last wave started,
## oldest first. They sell back at their full price, and undo_last_placement()
## takes back the newest one. Cleared when a wave starts and on a fresh grid.
var _undo_ids: Array[int] = []

## Between-wave boons (wave-boons spec 2026-12-07): mission-long damage,
## attack speed, range and crit bonuses for every tower. Injected by
## MissionScene; null (no boons) in tests and the_gap.
var boons: MissionBoons = null


## Bonuses for towers that stand in a constellation together. Injected by MissionScene;
## null (none) in tests.
var constellation: Constellation = null


func _constellation_bonus(state: TowerMissionState, bonus_type: String) -> float:
	return constellation.bonus_for(state.tower_id, bonus_type) if constellation != null else 0.0


## The sign towers need in common to form a constellation, the one on the badge of their
## build tile: the element, or else the archetype. Support towers have none ("").
## Example: star_sign(firebolt_turret) == "fire"; star_sign(archer) == "physical"
static func star_sign(data: TowerBlueprintData) -> String:
	if data.foundation.archetype == "support":
		return ""
	return data.weapon.element if data.weapon.element != "" else String(data.foundation.archetype)


func _boon_attack_speed_mult() -> float:
	return boons.attack_speed_mult() if boons != null else 1.0


func _ready() -> void:
	add_to_group(GROUP_NAME)
	_grid = GGrid
	_pathfinding = GPathfindingSystem
	if _tower_table.is_empty():
		_tower_table = GGameDataRegistry.get_all_tower_blueprints()
	if _projectile_manager == null:
		_projectile_manager = ProjectileManager.new()
		_projectile_manager.name = "ProjectileManager"
	_projectile_manager._tower_system = self
	if not _projectile_manager.is_inside_tree():
		add_child(_projectile_manager)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)
	GEventBus.monster_spawned.connect(_on_monster_spawned)
	GEventBus.monster_cell_entered.connect(_on_monster_cell_entered)
	GEventBus.monster_died.connect(_on_monster_died)
	GEventBus.monsters_died_batch.connect(_on_monsters_died_batch)
	GEventBus.monsters_cleared.connect(_on_monsters_cleared)
	GEventBus.monster_breached.connect(_on_monster_breached)
	GEventBus.wave_started.connect(_on_wave_started)
	GEventBus.wave_completed.connect(_on_wave_completed)
	GEventBus.boss_tower_attack_attempted.connect(_on_boss_tower_attack_attempted)
	GEventBus.tower_sell_requested.connect(_on_tower_sell_requested)
	GEventBus.tower_undo_requested.connect(undo_last_placement)
	GEventBus.tower_targeting_cycle_requested.connect(_on_tower_targeting_cycle_requested)
	GEventBus.tower_specialization_requested.connect(_on_tower_specialization_requested)
	GEventBus.hero_position_changed.connect(_on_hero_position_changed)
	GEventBus.hero_died.connect(_on_hero_died)
	GEventBus.grid_initialized.connect(_on_grid_initialized)
	GEventBus.hero_towers_rallied.connect(rally_towers)
	GEventBus.monster_spat.connect(_on_monster_spat)
	GEventBus.shadow_echoed.connect(_on_shadow_echoed)


func _exit_tree() -> void:
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)
	GEventBus.monster_spawned.disconnect(_on_monster_spawned)
	GEventBus.monster_cell_entered.disconnect(_on_monster_cell_entered)
	GEventBus.monster_died.disconnect(_on_monster_died)
	GEventBus.monsters_died_batch.disconnect(_on_monsters_died_batch)
	GEventBus.monsters_cleared.disconnect(_on_monsters_cleared)
	GEventBus.monster_breached.disconnect(_on_monster_breached)
	GEventBus.wave_started.disconnect(_on_wave_started)
	GEventBus.wave_completed.disconnect(_on_wave_completed)
	GEventBus.boss_tower_attack_attempted.disconnect(_on_boss_tower_attack_attempted)
	GEventBus.tower_sell_requested.disconnect(_on_tower_sell_requested)
	GEventBus.tower_undo_requested.disconnect(undo_last_placement)
	GEventBus.tower_targeting_cycle_requested.disconnect(_on_tower_targeting_cycle_requested)
	GEventBus.tower_specialization_requested.disconnect(_on_tower_specialization_requested)
	GEventBus.hero_position_changed.disconnect(_on_hero_position_changed)
	GEventBus.hero_died.disconnect(_on_hero_died)
	GEventBus.grid_initialized.disconnect(_on_grid_initialized)
	GEventBus.hero_towers_rallied.disconnect(rally_towers)
	GEventBus.monster_spat.disconnect(_on_monster_spat)
	GEventBus.shadow_echoed.disconnect(_on_shadow_echoed)


## Combat tick. Called by engine each physics frame. Public for test injection.
func _tick_combat(delta: float) -> void:
	_tick_boulders(delta)
	_tick_moths(delta)
	_tick_nests(delta)
	_tick_hatchlings(delta)
	_tick_toadstools(delta)
	_tick_rays()
	_tick_rifts(delta)
	if _current_phase != Phase.WAVE_ACTIVE:
		return
	for id: int in placed_towers:
		var state: TowerMissionState = placed_towers[id] as TowerMissionState
		# Aura buffs run out on time even while the tower is jammed.
		if not state.tick_modifiers(delta):
			continue
		if state.weapon.projectile_type in ["HUNT", "BROOD"]:
			continue  # its moths or hatchlings attack
		if state.weapon.projectile_type == "WALL":
			_tick_wall(state, delta)
			continue
		state.attack_timer_remaining -= delta
		var ready_target: int = -1
		if state.acquisition_retry >= 0.0:
			state.acquisition_retry = maxf(0.0, state.acquisition_retry - delta)
			if state.attack_timer_remaining > 0.0 and state.acquisition_retry <= 0.0:
				state.acquisition_retry = RULES.tower_retry_seconds
				# SCATTER advances on selection. Reuse this id when firing.
				ready_target = _find_target(state)
				if ready_target != -1:
					state.attack_timer_remaining = 0.0
		if state.attack_timer_remaining <= 0.0:
			state.acquisition_retry = -1.0 if _try_attack(state, ready_target) else RULES.tower_retry_seconds
			state.attack_timer_remaining = maxf(-delta, state.attack_timer_remaining) \
					+ 1.0 / (state.weapon.attack_speed * _haste_of(state))


## What every bonus together multiplies the tower's attack speed by.
func _haste_of(state: TowerMissionState) -> float:
	return _boon_attack_speed_mult() * _overcharge_mult(state) \
			* (1.0 + _constellation_bonus(state, Constellation.HASTE)) \
			* (1.0 + state.haste_buff_fraction + _rally_haste(state)) * veterancy_attack_speed_multiplier(state.rank) \
			* (1.0 + state.crew_haste) \
			* (1.0 - state.chill_slow if state.chill_remaining > 0.0 else 1.0)


func _physics_process(delta: float) -> void:
	_tick_combat(delta)


## Saboteurs prefer nearby threats and skip towers already disabled.
func sabotage_nearest_tower(source: Vector2, range_cells: float, duration: float) -> int:
	var best_id: int = -1
	var best_dist: float = INF
	for id: int in placed_towers:
		var state: TowerMissionState = placed_towers[id] as TowerMissionState
		if state.sabotaged_remaining > 0.0:
			continue
		var centre: Vector2 = _tower_center(state)
		if not WorldRange.within(source, centre, range_cells):
			continue
		# Compare distance in terms of disruption value. Standard towers
		# retain nearest-first order, veterans and active boosts draw aggro.
		var value: float = threat_value(id)
		var dist: float = source.distance_squared_to(centre) / (value * value)
		if dist < best_dist or (dist == best_dist and id < best_id):
			best_dist = dist
			best_id = id
	if best_id == -1:
		return -1
	(placed_towers[best_id] as TowerMissionState).sabotaged_remaining = duration
	GEventBus.tower_sabotaged.emit(best_id, duration, source)
	return best_id


## Siege breakers (2026-12-18): slams `tower_id` for `damage` HP from
## `source`. Emits tower_besieged first (so its effect can find the tower),
## then damages it via damage_tower. False when the tower is gone (sold or
## destroyed during the wind-up). MonsterManager picks the target when the
## wind-up starts; wired to its tower_siege_sink by MissionScene.
## Example: `siege_tower(tower_id, 25.0, monster_pos)`
func siege_tower(tower_id: int, damage: float, source: Vector2) -> bool:
	if not placed_towers.has(tower_id):
		return false
	GEventBus.tower_besieged.emit(tower_id, damage, source)
	damage_tower(tower_id, damage)
	return true


## Boss Wrath (2026-12-23): every tower whose centre is within range_cells of
## `source` is caught. The nearest loses damage_fraction of its max HP (through
## siege_tower), the others are knocked out for jam_seconds (a longer jam
## already running stays). Returns how many were caught. MonsterManager calls
## it via tower_smash_sink.
## Example: `smash_towers(boss_pos, 2.5, 0.6, 4.0)`
func smash_towers(source: Vector2, range_cells: float, damage_fraction: float, jam_seconds: float) -> int:
	var caught: Array[int] = []
	var nearest: int = -1
	var nearest_dist: float = INF
	for id: int in placed_towers:
		var centre: Vector2 = _tower_center(placed_towers[id] as TowerMissionState)
		if not WorldRange.within(source, centre, range_cells):
			continue
		caught.append(id)
		var dist: float = source.distance_squared_to(centre)
		if dist < nearest_dist:
			nearest_dist = dist
			nearest = id
	for id: int in caught:
		var state: TowerMissionState = placed_towers[id] as TowerMissionState
		if id == nearest:
			siege_tower(id, state.max_hp * damage_fraction, source)
		elif state.sabotaged_remaining < jam_seconds:
			state.sabotaged_remaining = jam_seconds
			GEventBus.tower_sabotaged.emit(id, jam_seconds, Vector2.INF)
	return caught.size()


## Shared weighting for saboteurs and boss scans. No scene references required.
func threat_value(id: int) -> float:
	var state: TowerMissionState = placed_towers.get(id) as TowerMissionState
	if state == null:
		return 1.0
	var boost: float = (1.0 + state.damage_buff_fraction + _rally_damage(state)) \
			* (1.0 + state.haste_buff_fraction + _rally_haste(state))
	return _overcharge_mult(state) * veterancy_multiplier(state.rank) * boost


func attack_element(id: int) -> StringName:
	var state: TowerMissionState = placed_towers.get(id) as TowerMissionState
	return StringName(state.weapon.element) if state != null and state.weapon != null else &""


## True while the tower is jammed (saboteur or boss Wrath).
func is_tower_sabotaged(tower_id: int) -> bool:
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	return state != null and state.sabotaged_remaining > 0.0

# ---------------------------------------------------------------------------
# Player-set targeting (auto-improve 2026-12-07)
# ---------------------------------------------------------------------------

## Targeting modes the player cycles through from the tower card, in order:
## First, Last, Strongest, Weakest, Closest. A tower whose blueprint ships
## another mode (SCATTER, SPAWN_ORDER) keeps it as an extra step in its cycle.
const PLAYER_TARGETING_MODES: Array[String] = [
	"CLOSEST_TO_GOAL", "FURTHEST_FROM_GOAL", "HIGHEST_HP", "LOWEST_HP", "CLOSEST_TO_TOWER"]


## The targeting modes `tower_id` cycles through (empty for an unknown id):
## PLAYER_TARGETING_MODES plus the blueprint's own mode if it isn't one of them.
func targeting_modes_for(tower_id: int) -> Array[String]:
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	if state == null:
		return []
	var modes: Array[String] = PLAYER_TARGETING_MODES.duplicate()
	if not modes.has(state.native_targeting_mode) and not state.native_targeting_mode.is_empty():
		modes.append(state.native_targeting_mode)
	return modes


## The tower's current targeting mode, or "" for an unknown id.
func get_targeting_mode(tower_id: int) -> String:
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	return state.focus.targeting_mode if state != null else ""


## Sets the tower's targeting mode for this mission (the mission copy of its
## Focus, never the blueprint). Rejects modes outside targeting_modes_for().
## Emits tower_targeting_mode_changed. Returns true when applied.
## Example: _tower_system.set_targeting_mode(3, "HIGHEST_HP")
func set_targeting_mode(tower_id: int, mode: String) -> bool:
	if not targeting_modes_for(tower_id).has(mode):
		return false
	var state: TowerMissionState = placed_towers[tower_id] as TowerMissionState
	state.focus.targeting_mode = mode
	state.scatter_index = 0
	state.last_scatter_target_id = -1
	if _rays.has(tower_id):
		_drop_ray(_rays[tower_id], state)  # let it go after the monster it is now told to
	GEventBus.tower_targeting_mode_changed.emit(tower_id, mode)
	return true


## Advances the tower to the next mode in its cycle and returns it ("" for an
## unknown id). A mode outside the cycle restarts it at First.
## Example: var mode: String = _tower_system.cycle_targeting_mode(3)
func cycle_targeting_mode(tower_id: int) -> String:
	var modes: Array[String] = targeting_modes_for(tower_id)
	if modes.is_empty():
		return ""
	var index: int = modes.find(get_targeting_mode(tower_id))
	var next: String = modes[(index + 1) % modes.size()]
	set_targeting_mode(tower_id, next)
	return next


func _on_tower_targeting_cycle_requested(tower_id: int) -> void:
	cycle_targeting_mode(tower_id)


# ---------------------------------------------------------------------------
# Upgrade branches (TowerSpecialization, backlog 2026-12-12)
# ---------------------------------------------------------------------------

## The two paths `tower_id` can still pick, or empty when the tower is unknown
## or already specialised.
## Example: _tower_system.specialization_paths_for(3) -> [&"mortar", &"rapid_shot"]
func specialization_paths_for(tower_id: int) -> Array[StringName]:
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	if state == null or state.specialization != &"":
		return []
	return TowerSpecialization.paths_for_style(TowerSpecialization.style_of(state))


## Gold to specialise `tower_id` (0 for an unknown id).
func specialization_cost(tower_id: int) -> int:
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	return TowerSpecialization.cost_for(state.placement_cost) if state != null else 0


## The path `tower_id` took this mission, or &"" for none / unknown.
func get_specialization(tower_id: int) -> StringName:
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	return state.specialization if state != null else &""


## Specialises the tower down `path` for this mission: only between waves,
## once per tower, a path of its own style, and only when the gold is there.
## The price is added to the tower's paid price, so selling refunds part of
## it too. Emits resources_changed (-cost, &"tower_specialized") and
## tower_specialized. Returns true when applied.
## Example: _tower_system.specialize_tower(3, &"mortar")
func specialize_tower(tower_id: int, path: StringName) -> bool:
	if _current_phase == Phase.WAVE_ACTIVE:
		return false
	if not specialization_paths_for(tower_id).has(path):
		return false
	var cost: int = specialization_cost(tower_id)
	if not GMissionEconomy.can_afford(cost):
		return false
	var state: TowerMissionState = placed_towers[tower_id] as TowerMissionState
	TowerSpecialization.apply(state, path)
	state.specialization = path
	state.placement_cost += cost
	GEventBus.resources_changed.emit(-cost, &"tower_specialized")
	GEventBus.tower_specialized.emit(tower_id, path)
	_emit_undo_changed()
	return true


func _on_tower_specialization_requested(tower_id: int, path: StringName) -> void:
	specialize_tower(tower_id, path)

# ---------------------------------------------------------------------------
# Overcharge (backlog 2026-12-12)
# ---------------------------------------------------------------------------

## Seconds an overcharge lasts.
const OVERCHARGE_DURATION: float = 5.0
## Fire-rate multiplier while overcharged.
const OVERCHARGE_ATTACK_SPEED_MULT: float = 2.0
## Seconds from activation until the tower can be overcharged again.
const OVERCHARGE_COOLDOWN: float = 20.0
## Gold price: this share of the tower's paid price, at least OVERCHARGE_MIN_COST.
const OVERCHARGE_COST_FRACTION: float = 0.25
const OVERCHARGE_MIN_COST: int = 3
## overcharge_tower() results.
const OVERCHARGE_OK: StringName = &"ok"
const OVERCHARGE_NOT_IN_WAVE: StringName = &"not_in_wave"
const OVERCHARGE_COOLING: StringName = &"cooling"
## Where the crew stands, as a share of the footprint from the centre.
const CREW_SPOT: Vector2 = Vector2(0.42, 0.46)
const OVERCHARGE_NO_GOLD: StringName = &"no_gold"
const OVERCHARGE_UNKNOWN: StringName = &"unknown"
const OVERCHARGE_NO_EFFECT: StringName = &"no_effect"


## Hero skills (2026-12-23): every tower whose centre is within `radius` world
## units of `center` fires `haste` faster and hits `damage` harder for `duration`
## s, on top of auras. A new cast replaces the old one's bonus and timer.
## Example: _tower_system.rally_towers(hero_pos, 256.0, 0.2, 0.0, 3.0)
func rally_towers(center: Vector2, radius: float, haste: float, damage: float, duration: float) -> void:
	for id: int in placed_towers:
		var state: TowerMissionState = placed_towers[id] as TowerMissionState
		if center.distance_to(_tower_center(state)) > radius:
			continue
		if haste > 0.0:
			state.rally_haste = haste
			state.rally_haste_remaining = duration
		if damage > 0.0:
			state.rally_damage = damage
			state.rally_damage_remaining = duration


## Frost Totem: every tower within `radius` world units of `center` attacks `slow` (a
## share) slower for `seconds`. Returns the centres of those towers.
## Example: chill_towers(center, 176.0, 0.3, 0.8)
func chill_towers(center: Vector2, radius: float, slow: float, seconds: float) -> Array[Vector2]:
	var chilled: Array[Vector2] = []
	for id: int in placed_towers:
		var state: TowerMissionState = placed_towers[id] as TowerMissionState
		if center.distance_to(_tower_center(state)) <= radius:
			state.chill_slow = slow
			state.chill_remaining = seconds
			chilled.append(_tower_center(state))
	return chilled


## The tower nearest to `center` within `radius` world units, or -1.
## Example: nearest_tower(center, 176.0)
func nearest_tower(center: Vector2, radius: float) -> int:
	var best_id: int = -1
	var best_distance: float = radius
	for id: int in placed_towers:
		var distance: float = center.distance_to(_tower_center(placed_towers[id] as TowerMissionState))
		if distance < best_distance or (best_id == -1 and distance <= radius):
			best_id = id
			best_distance = distance
	return best_id


## Captives (captives spec 2027-01-03): whether a villager is of use to the tower. Not to
## Support towers, those whose moths, hatchlings or wall do the work and, `for_range`, those
## that already reach the whole map.
## Example: can_crew(tower_id, captive.trade == Captives.TRADE_ELDER)
func can_crew(tower_id: int, for_range: bool = false) -> bool:
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	if state == null or state.weapon == null or state.weapon.projectile_type in ["AURA", "HUNT", "BROOD", "WALL"]:
		return false
	return not (for_range and state.focus != null and state.focus.whole_map)


## The tower nearest to `center` that a villager can man (can_crew), or -1. Skips `taken` ids.
## Example: nearest_crewable_tower(captive_position, [3])
func nearest_crewable_tower(center: Vector2, taken: Array[int], for_range: bool = false) -> int:
	var best_id: int = -1
	var best_distance: float = INF
	for id: int in placed_towers:
		if id in taken or not can_crew(id, for_range):
			continue
		var distance: float = center.distance_squared_to(_tower_center(placed_towers[id] as TowerMissionState))
		if distance < best_distance:
			best_id = id
			best_distance = distance
	return best_id


## A villager of `trade` (Captives.TRADES) mans the tower while it stands: it fires faster,
## hits harder or reaches further. A smith's mending is done by Captives.
## Example: crew_tower(tower_id, Captives.TRADE_ELDER, numbers)
func crew_tower(tower_id: int, trade: StringName, numbers: CaptiveResource) -> void:
	var state: TowerMissionState = placed_towers[tower_id] as TowerMissionState
	match trade:
		Captives.TRADE_SMITH:
			state.crew_damage = numbers.smith_damage
		Captives.TRADE_ELDER:
			state.crew_range_cells = numbers.elder_range_cells
		_:
			state.crew_haste = numbers.crew_haste


## The villager leaves the tower, and what they gave it goes with them.
## Example: dismiss_crew(tower_id)
func dismiss_crew(tower_id: int) -> void:
	var state: TowerMissionState = placed_towers[tower_id] as TowerMissionState
	state.crew_damage = 0.0
	state.crew_range_cells = 0
	state.crew_haste = 0.0


## What the villager manning the tower gives it, in words. "" = nobody.
## Example: crew_line(tower_id) -> "+25% speed"
func crew_line(tower_id: int) -> String:
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	if state == null:
		return ""
	if state.crew_damage > 0.0:
		return TranslationServer.translate(&"CREW_GIVES_SMITH") % roundi(state.crew_damage * 100.0)
	if state.crew_range_cells > 0:
		return TranslationServer.translate(&"CREW_GIVES_ELDER") % state.crew_range_cells
	if state.crew_haste > 0.0:
		return TranslationServer.translate(&"CREW_GIVES_HAND") % roundi(state.crew_haste * 100.0)
	return ""


## Where a villager stands to man the tower (world units): at its front right corner, or
## the left one when there is water or road on the right.
func get_crew_spot(tower_id: int) -> Vector2:
	var state: TowerMissionState = placed_towers[tower_id] as TowerMissionState
	var center: Vector2 = _tower_center(state)
	var size: Vector2 = Vector2(state.foundation.footprint) * _grid.get_cell_size()
	var beside: Vector2i = _grid.world_to_cell(center + Vector2(size.x * 0.5 + _grid.get_cell_size() * 0.25, 0.0))
	var side: float = -1.0 if _grid.is_water(beside) or _grid.get_cell_type(beside) == Grid.CellType.PATH else 1.0
	return center + size * CREW_SPOT * Vector2(side, 1.0)


## A placed tower's full health, 0 for an unknown id.
func get_tower_max_hp(tower_id: int) -> float:
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	return 0.0 if state == null else state.max_hp


func _rally_haste(state: TowerMissionState) -> float:
	return state.rally_haste if state.rally_haste_remaining > 0.0 else 0.0


func _rally_damage(state: TowerMissionState) -> float:
	return state.rally_damage if state.rally_damage_remaining > 0.0 else 0.0


func _overcharge_mult(state: TowerMissionState) -> float:
	return OVERCHARGE_ATTACK_SPEED_MULT if state.overcharge_remaining > 0.0 else 1.0


## True while a wave is being fought (towers attack, Overcharge works).
func is_wave_active() -> bool:
	return _current_phase == Phase.WAVE_ACTIVE


## Gold to overcharge `tower_id` (0 for an unknown id).
## Example: _tower_system.overcharge_cost(3) -> 4 for a 13-gold archer
func overcharge_cost(tower_id: int) -> int:
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	if state == null:
		return 0
	return maxi(OVERCHARGE_MIN_COST, ceili(state.placement_cost * OVERCHARGE_COST_FRACTION))


## Seconds until `tower_id` can be overcharged again (0 = ready / unknown).
func overcharge_cooldown_remaining(tower_id: int) -> float:
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	return state.overcharge_cooldown if state != null else 0.0


## A Support tower's pulse only renews a fixed buff, so firing faster gains it nothing:
## it can't be overcharged.
func _is_support(state: TowerMissionState) -> bool:
	return state.weapon != null and state.weapon.projectile_type == "AURA"


## The tower nearest `from` that can be overcharged now, else the nearest one still
## cooling down; -1 for none. The gamepad's pick, as it has no pointer. Support towers
## are skipped (_is_support).
## Example: _tower_system.overcharge_target(hero.global_position)
func overcharge_target(from: Vector2) -> int:
	var best: int = -1
	var best_ready: bool = false
	var best_distance: float = INF
	for tower_id: int in placed_towers:
		var state: TowerMissionState = placed_towers[tower_id] as TowerMissionState
		if _is_support(state):
			continue
		var is_ready: bool = state.overcharge_cooldown <= 0.0
		var distance: float = state.world_position.distance_squared_to(from)
		if best == -1 or (is_ready and not best_ready) or (is_ready == best_ready and distance < best_distance):
			best = tower_id
			best_ready = is_ready
			best_distance = distance
	return best


## True while `tower_id` fires at the overcharged rate.
func is_overcharged(tower_id: int) -> bool:
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	return state != null and state.overcharge_remaining > 0.0


## Overcharges the tower: OVERCHARGE_DURATION seconds of double fire rate for
## overcharge_cost() gold, only during a wave and off cooldown. The pending
## shot comes in at the new rate at once. Emits resources_changed
## (-cost, &"tower_overcharged") and tower_overcharged on success,
## tower_overcharge_denied otherwise. Returns one of the OVERCHARGE_* results.
## Example: if _tower_system.overcharge_tower(3) == TowerSystem.OVERCHARGE_OK: ...
func overcharge_tower(tower_id: int) -> StringName:
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	var result: StringName = OVERCHARGE_OK
	if state == null:
		return OVERCHARGE_UNKNOWN
	if _current_phase != Phase.WAVE_ACTIVE:
		result = OVERCHARGE_NOT_IN_WAVE
	elif _is_support(state):
		result = OVERCHARGE_NO_EFFECT
	elif state.overcharge_cooldown > 0.0:
		result = OVERCHARGE_COOLING
	elif not GMissionEconomy.can_afford(overcharge_cost(tower_id)):
		result = OVERCHARGE_NO_GOLD
	if result != OVERCHARGE_OK:
		GEventBus.tower_overcharge_denied.emit(tower_id, result, state.overcharge_cooldown,
				overcharge_cost(tower_id))
		return result
	var cost: int = overcharge_cost(tower_id)
	state.overcharge_remaining = OVERCHARGE_DURATION
	state.overcharge_cooldown = OVERCHARGE_COOLDOWN
	if state.attack_timer_remaining > 0.0:
		state.attack_timer_remaining /= OVERCHARGE_ATTACK_SPEED_MULT
	GEventBus.resources_changed.emit(-cost, &"tower_overcharged")
	GEventBus.tower_overcharged.emit(tower_id, OVERCHARGE_DURATION)
	return result

# ---------------------------------------------------------------------------
# Placement gate (ADR-0008)
# ---------------------------------------------------------------------------

## Place a tower blueprint on the grid-aligned footprint at top_left.
## Same as place_tower_at() with the footprint's centre. Returns true on success.
func place_tower(blueprint_id: StringName, top_left: Vector2i) -> bool:
	var size: Vector2i = Vector2i.ONE
	if _tower_table.has(blueprint_id):
		size = (_tower_table[blueprint_id] as TowerBlueprintData).foundation.footprint
	return place_tower_at(blueprint_id, _grid.footprint_center(top_left, size))


## Free placement (ADR-0008 amendment 2026-11-04): place a tower blueprint
## whose square is centred on `center` (world units, anywhere). Returns true
## on success.
##
## 4-gate sequence: Phase → Resource → Footprint → Path. Gate 3 checks the
## square (Grid.is_square_placeable); Gate 4 checks every cell the square
## covers. grid_position is the square's logical top-left cell.
## Emits tower_placed (and pre_placement_perk_activated if SCOUT).
##
## Example: tower_system.place_tower_at(&"archer_basic", Vector2(300.0, 210.0))
func place_tower_at(blueprint_id: StringName, center: Vector2) -> bool:
	# Gate 1 — Phase
	if _current_phase == Phase.WAVE_ACTIVE:
		return false
	if not _tower_table.has(blueprint_id):
		push_error("[TowerSystem] Unknown blueprint_id '%s'" % blueprint_id)
		return false
	var data: TowerBlueprintData = _tower_table[blueprint_id] as TowerBlueprintData
	var size: Vector2i = data.foundation.footprint
	# Hill price (spec 2026-11-07-3d-terrain §4.2). A mixed-height square (-1)
	# is rejected by Gate 3; its base price only matters for the gate order.
	var level: int = maxi(0, GGrid.square_height_level(center, size))
	var cost: int = terrain_cost(data.placement_cost, level, _grid.is_on_old_foundation(center, size))
	# Gate 2 — Resource
	if not GMissionEconomy.can_afford(cost):
		return false
	# Gate 3 — Grid footprint
	if not _grid.is_square_placeable(center, size):
		return false
	# Gate 4 — Path integrity (NEVER skipped on commit)
	var cells: Array[Vector2i] = _grid.covered_cells(_grid.square_rect(center, size))
	if _pathfinding.would_block_all_paths(cells):
		return false
	# Commit
	var top_left: Vector2i = _grid.logical_top_left(center, size)
	_tower_id_counter += 1
	var tower_id: int = _tower_id_counter
	var err: int = _grid.place_tower_at(tower_id, center, size)
	if err != OK:
		_tower_id_counter -= 1
		return false
	var state := TowerMissionState.new()
	state.tower_id = tower_id
	state.placement_cost = cost
	state.terrain_level = level
	# ADR-0008 Component Deep-Copy Policy: independent mission-instance copies,
	# isolated from the inventory-owned blueprint — mutations (e.g. `damaged`)
	# never write back to `data`.
	state.foundation = data.foundation.duplicate_deep()
	state.weapon = data.weapon.duplicate_deep()
	state.focus = data.focus.duplicate_deep()
	state.native_targeting_mode = state.focus.targeting_mode
	state.power = data.power.duplicate_deep()
	state.power.constellation_eligibility_tag = star_sign(data)
	# Shaft/Top (new 2026-09-01): data.shaft/data.top are nullable on
	# TowerBlueprintData (pre-existing static blueprints predate this
	# feature) -- substitute a fresh, inert ShaftComponent.new()/
	# TopComponent.new() rather than crashing on .duplicate_deep() of a null
	# reference. TowerMissionState.shaft/top are documented as never-null
	# for exactly this reason.
	state.shaft = data.shaft.duplicate_deep() if data.shaft != null else ShaftComponent.new()
	state.top = data.top.duplicate_deep() if data.top != null else TopComponent.new()
	state.grid_position = top_left
	state.world_position = center
	state.max_hp = state.foundation.hp_base * state.foundation.tier_multiplier
	state.current_hp = state.max_hp
	state.attack_timer_remaining = 0.0  # Fire on first combat frame
	placed_towers[tower_id] = state
	_undo_ids.append(tower_id)
	GEventBus.resources_changed.emit(-cost, &"tower_placed")
	var placed_in_scout: bool = _current_phase == Phase.SCOUT
	var payload := TowerPlacedEvent.new()
	payload.tower_id = tower_id
	payload.grid_position = top_left
	payload.world_position = center
	payload.covered_cells = cells
	payload.archetype = String(state.foundation.archetype)
	payload.footprint = state.foundation.footprint
	payload.placed_in_scout = placed_in_scout
	payload.constellation_eligibility_tag = state.power.constellation_eligibility_tag
	payload.foundation_component_id = state.foundation.component_id
	payload.weapon_component_id = state.weapon.component_id
	payload.focus_component_id = state.focus.component_id
	payload.power_component_id = state.power.component_id
	payload.display_name = data.display_name
	payload.blueprint_id = data.tower_id
	payload.tier = state.foundation.tier
	payload.element = state.weapon.element
	payload.terrain_level = level
	GEventBus.tower_placed.emit(payload)
	# Real bug fixed here (2026-08-13, found while implementing the
	# perk-badge VFX): this previously fired unconditionally for every
	# Scout-Phase placement, using the tower's ARCHETYPE as perk_type. Per
	# this file's own schema table ("pre_placement_perk: any perk type id,
	# or '' -- empty string = no perk") and Rule 12's own text ("A Foundation
	# component with pre_placement_perk = '' has no perk"), a tower with no
	# perk configured must not fire this event at all. No shipped blueprint
	# currently sets a non-empty pre_placement_perk, so this bug produced no
	# visibly wrong behavior yet -- it would have the moment content authors
	# added a real perk.
	if placed_in_scout and state.foundation.pre_placement_perk != "":
		_apply_pre_placement_perk(state)
		GEventBus.pre_placement_perk_activated.emit(tower_id, state.foundation.pre_placement_perk)
	_emit_undo_changed()
	return true


## TD-tower-004 fix — tower.md Rule 12/12a: applies the Foundation's
## pre_placement_perk to this tower's own already-duplicated (ADR-0008
## isolated, mission-instance-only) component copies, exactly once, at the
## moment of Scout-Phase placement. Mutating state.weapon/state.focus
## directly (rather than a separate multiplier field, unlike TD-tower-008's
## decaying aura buff) matches the GDD's own framing: "The perk enters an
## active/buffed state at placement and remains active for the tower's
## lifetime on that mission" -- a permanent, one-time, non-decaying change,
## so there's nothing to track or decay, only to apply once and forget.
## Silently no-ops if the tower's archetype isn't in the perk's
## archetype_restrictions -- a content-authoring contract, not a runtime
## error path (the equip-time cross-component "wasted benefit" WARNING for
## SPEED_BOOST/RANGE_BOOST/AURA_EXTEND lives on TowerBlueprintData.
## warn_if_perk_benefit_wasted() instead -- that Resource, not TowerSystem's
## single-instance TowerMissionState, already holds Foundation and Weapon/
## Focus simultaneously; TD-tower-004 in docs/tech-debt-register.md).
func _apply_pre_placement_perk(state: TowerMissionState) -> void:
	var registry: TowerPerkRegistry = GGameDataRegistry.get_perk_registry()
	if registry == null or not registry.entries.has(state.foundation.pre_placement_perk):
		return
	var entry: Dictionary = registry.entries[state.foundation.pre_placement_perk] as Dictionary
	var restrictions: Array = entry.get("archetype_restrictions", []) as Array
	if not restrictions.has(state.foundation.archetype.capitalize()):
		return
	var power: float = state.foundation.perk_power
	match state.foundation.pre_placement_perk:
		"DAMAGE_BOOST":
			state.weapon.weapon_damage *= (1.0 + power)
		"SPEED_BOOST":
			state.weapon.attack_speed = minf(4.0, state.weapon.attack_speed * (1.0 + power))
		"RANGE_BOOST":
			state.focus.attack_range_cells = mini(8, state.focus.attack_range_cells + roundi(power * 8.0))
		"AURA_EXTEND":
			state.weapon.aura_radius_cells = mini(6, state.weapon.aura_radius_cells + roundi(power * 6.0))


## Returns a preview result for hover display on a grid-aligned footprint.
## Same as get_placement_preview_at() with the footprint's centre.
func get_placement_preview(blueprint_id: StringName, top_left: Vector2i) -> PlacementPreview:
	var size: Vector2i = Vector2i.ONE
	if _tower_table.has(blueprint_id):
		size = (_tower_table[blueprint_id] as TowerBlueprintData).foundation.footprint
	return get_placement_preview_at(blueprint_id, _grid.footprint_center(top_left, size))


## Returns a preview result for hover display of a free-placed square.
##
## Runs Gates 1–3 only. Gate 4 (path integrity) is NEVER called here — AC-8.
func get_placement_preview_at(blueprint_id: StringName, center: Vector2) -> PlacementPreview:
	var preview := PlacementPreview.new()
	if not _tower_table.has(blueprint_id):
		preview.valid = false
		preview.reason = PlacementPreview.PlacementBlockReason.FOOTPRINT_BLOCKED
		return preview
	var data: TowerBlueprintData = _tower_table[blueprint_id] as TowerBlueprintData
	# Gate 1
	if _current_phase == Phase.WAVE_ACTIVE:
		preview.valid = false
		preview.reason = PlacementPreview.PlacementBlockReason.WAVE_ACTIVE
		return preview
	preview.cost = terrain_cost(data.placement_cost,
			maxi(0, GGrid.square_height_level(center, data.foundation.footprint)),
			_grid.is_on_old_foundation(center, data.foundation.footprint))
	# Gate 2
	if not GMissionEconomy.can_afford(preview.cost):
		preview.valid = false
		preview.reason = PlacementPreview.PlacementBlockReason.INSUFFICIENT_RESOURCES
		return preview
	# Gate 3
	if not _grid.is_square_placeable(center, data.foundation.footprint):
		preview.valid = false
		preview.reason = PlacementPreview.PlacementBlockReason.FOOTPRINT_BLOCKED
		return preview
	# Gate 4 intentionally omitted
	preview.valid = true
	preview.reason = PlacementPreview.PlacementBlockReason.NONE
	return preview


## Gold a sale of `tower_id` pays back right now, or -1 for an unknown tower.
## A tower placed since the last wave started pays back everything it cost
## (placement plus any branch bought); one that stood through a wave pays
## round(paid price x SELL_REFUND_FRACTION).
## Example: tower_system.sell_refund(id)  # 60 just after placing, 24 after a wave
func sell_refund(tower_id: int) -> int:
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	if state == null:
		return -1
	if _undo_ids.has(tower_id):
		return state.placement_cost
	return roundi(state.placement_cost * SELL_REFUND_FRACTION)


## Sell a placed tower for sell_refund(). Returns true on success.
##
## Blocked during WAVE_ACTIVE (AC-21). Emits tower_removed (not tower_destroyed).
func sell_tower(tower_id: int) -> bool:
	if _current_phase == Phase.WAVE_ACTIVE:
		return false
	if not placed_towers.has(tower_id):
		push_error("[TowerSystem] sell_tower: unknown tower_id %d" % tower_id)
		return false
	var state: TowerMissionState = placed_towers[tower_id] as TowerMissionState
	var refund: int = sell_refund(tower_id)
	_grid.remove_tower(tower_id)
	placed_towers.erase(tower_id)
	_undo_ids.erase(tower_id)
	GEventBus.resources_changed.emit(refund, SOLD_SOURCE)
	GEventBus.tower_removed.emit(tower_id, state.grid_position,
			String(state.foundation.archetype), state.power.constellation_eligibility_tag)
	_emit_undo_changed()
	return true


## The newest tower that undo_last_placement() would take back, or -1.
func last_undoable_tower() -> int:
	if _current_phase == Phase.WAVE_ACTIVE or _undo_ids.is_empty():
		return -1
	return _undo_ids.back()


## Build-phase undo: sells the newest tower placed since the last wave
## started for its full price. Returns true when a tower was taken back.
## Listens to tower_undo_requested (HUD Undo button, Ctrl+Z).
## Example: tower_system.undo_last_placement()
func undo_last_placement() -> bool:
	var tower_id: int = last_undoable_tower()
	return tower_id != -1 and sell_tower(tower_id)


## Tells the HUD which tower Undo would take back and for how much
## (tower_undo_changed; -1 and 0 when nothing can be undone).
func _emit_undo_changed() -> void:
	var tower_id: int = last_undoable_tower()
	GEventBus.tower_undo_changed.emit(tower_id, sell_refund(tower_id) if tower_id != -1 else 0)


## Mission-End Building Material Surplus Grant (2026-08-17, Tower Components,
## resource-economy.md Formula 6): pure read of the towers still standing
## right now, for ResourceEconomy to tally at MISSION_COMPLETE. Deliberately
## excludes anything already sold/destroyed (erased from placed_towers by
## sell_tower()/the tower_destroyed path) — a tower that didn't survive to
## the end of the mission has already cost its placement gold and its 4
## source components; granting surplus for it too would double-reward, per
## this same convention as every other Resource Economy grant (rewards
## outcomes survived, not actions taken).
func get_placed_tower_slot_tally() -> Array[TowerMissionState]:
	var snapshot: Array[TowerMissionState] = []
	for id: int in placed_towers:
		snapshot.append(placed_towers[id] as TowerMissionState)
	return snapshot

# ---------------------------------------------------------------------------
# Combat formulas (AC-9 to AC-17)
# ---------------------------------------------------------------------------

## DPS formula: (weapon_damage + Top's "damage"-type bonus, if any) ×
## attack_speed × tier_dps_multiplier.
## Amendment 2026-07-19: tier_dps_multiplier lives on FoundationComponent per
## tower.md's schema (not WeaponComponent), split accordingly.
## Amendment 2026-09-01: `top` defaults to null (treated as +0.0 bonus) so
## every pre-existing call site (tower_combat_test.gd) is unaffected.
func compute_dps(weapon: WeaponComponent, foundation: FoundationComponent, top: TopComponent = null) -> float:
	var top_damage_bonus: float = top.bonus_value if (top != null and top.bonus_type == "damage") else 0.0
	return (weapon.weapon_damage + top_damage_bonus) * weapon.attack_speed * foundation.tier_dps_multiplier


## True when enemy_cell's centre is within the tower's effective range circle
## measured from tower_cell's centre. Cell-coordinate convenience over
## is_in_range_at(), which combat uses with true positions.
##
## Effective range = attack_range_cells + shaft's range_bonus_cells (new
## 2026-09-01), + 2 more if cone_half_angle ≤ 30°.
## `shaft` defaults to null (treated as +0 bonus).
func is_in_range(tower_cell: Vector2i, enemy_cell: Vector2i, focus: FocusComponent, shaft: ShaftComponent = null) -> bool:
	return is_in_range_at(_grid.cell_to_world(tower_cell), _grid.cell_to_world(enemy_cell), focus, shaft)


## Gridless range check (option C, 2026-11-04): true when `enemy_pos` lies
## within the WorldRange circle of the effective range around `tower_pos`.
## Usage: is_in_range_at(state_center, monster_pos, state.focus, state.shaft)
## terrain_level: the tower's hill level (+terrain_range_bonus cells).
func is_in_range_at(tower_pos: Vector2, enemy_pos: Vector2, focus: FocusComponent, shaft: ShaftComponent = null,
		terrain_level: int = 0) -> bool:
	return WorldRange.within(tower_pos, enemy_pos, _get_effective_range(focus, shaft, terrain_level))


## World centre a tower measures its ranges from: its true square centre, or
## its cell's centre for a state built without place_tower_at() (unit fixtures).
## Example: _tower_system.center_of(state) -> Vector2(96, 96)
func center_of(state: TowerMissionState) -> Vector2:
	return _tower_center(state)


## As center_of(), for this file's own hot paths.
func _tower_center(state: TowerMissionState) -> Vector2:
	if state.world_position != Vector2.ZERO:
		return state.world_position
	return _grid.cell_to_world(state.grid_position)


## Live world position of a cached monster: the injected source when it knows
## the id, else the centre of the monster's cached cell.
func _monster_position(entity_id: int) -> Vector2:
	if monster_position_source.is_valid():
		var live: Vector2 = monster_position_source.call(entity_id)
		if live != Vector2.INF:
			return live
	return _grid.cell_to_world((_monster_cache[entity_id] as Dictionary)["cell"] as Vector2i)


## Where a cached monster will be `seconds` from now (the injected lead
## source), falling back to its live position. A lobbed shell aims here so it
## lands on a moving monster instead of behind it.
## Example: _monster_lead_position(id, 0.5) for a 0.5 s shell flight.
func _monster_lead_position(entity_id: int, seconds: float) -> Vector2:
	if monster_lead_source.is_valid():
		var lead: Vector2 = monster_lead_source.call(entity_id, seconds)
		if lead != Vector2.INF:
			return lead
	return _monster_position(entity_id)


## The Hero's world position for the stealth reveal rule; Vector2.INF when
## there is no living Hero.
func _hero_position() -> Vector2:
	if _hero_cell.x < 0 or _hero_cell.y < 0:
		return Vector2.INF
	if hero_position_source.is_valid():
		var live: Vector2 = hero_position_source.call()
		if live != Vector2.INF:
			return live
	return _grid.cell_to_world(_hero_cell)


## A placed tower's live attack range in cells: _get_effective_range() plus
## any Seer's Lantern range aura currently on it and a manning elder's range.
## Example: _tower_system.effective_range_of(state) -> 5
func effective_range_of(state: TowerMissionState) -> int:
	return _get_effective_range(state.focus, state.shaft, state.terrain_level) + state.range_buff_cells + state.crew_range_cells


## Reach in cells drawn by the placement range overlay: a Support (AURA)
## tower's aura radius (hill bonus included), otherwise effective_range_of().
## Example: _tower_system.reach_cells_of(state) -> 4
func reach_cells_of(state: TowerMissionState) -> int:
	if state.weapon != null and state.weapon.projectile_type == "AURA":
		return state.weapon.aura_radius_cells + terrain_range_bonus(state.terrain_level)
	return effective_range_of(state)


## Radius (world units) of what one hit of this tower does around the spot it lands on:
## splash, chain jumps, a Duskbinder's bond or a toadstool's burst. 0 = one target only.
## Example: _tower_system.effect_radius_px(state) -> 180.5
func effect_radius_px(state: TowerMissionState) -> float:
	var weapon: WeaponComponent = state.weapon
	if weapon == null:
		return 0.0
	var radius: float = 0.0
	if weapon.projectile_type == "BALLISTIC" and weapon.aoe_radius_cells > 0:
		radius = WorldRange.radius_px(weapon.aoe_radius_cells)
	if weapon.chain_count > 0:
		radius = maxf(radius, WorldRange.radius_px(CHAIN_RANGE_CELLS))
	if weapon.bind_count > 0:
		radius = maxf(radius, BIND_REACH_PX)
	if weapon.spore_burst > 0.0:
		radius = maxf(radius, TOADSTOOL_BURST_PX)
	return radius


## Every circle a placed tower works in, widest meaning first, for TowerReachOverlay:
## {"kind": attack | aura | detection | blind | effect, "center", "radius"}. `center`: where
## the tower is drawn; `lands_at`: where its effect circle goes. A whole-map tower has no
## attack circle.
func reach_rings(tower_id: int, center: Vector2, lands_at: Vector2) -> Array[Dictionary]:
	var rings: Array[Dictionary] = []
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	if state == null:
		return rings
	var aura: bool = state.weapon != null and state.weapon.projectile_type == "AURA"
	if state.focus != null and (aura or not state.focus.whole_map):
		rings.append({"kind": &"aura" if aura else &"attack", "center": center,
				"radius": WorldRange.radius_px(reach_cells_of(state))})
	if state.focus != null and state.focus.detection_radius_cells > 0:
		rings.append({"kind": &"detection", "center": center,
				"radius": WorldRange.radius_px(state.focus.detection_radius_cells)})
	if state.focus != null and state.focus.min_range_cells > 0:
		rings.append({"kind": &"blind", "center": center,
				"radius": WorldRange.radius_px(state.focus.min_range_cells)})
	if effect_radius_px(state) > 0.0:
		rings.append({"kind": &"effect", "center": lands_at, "radius": effect_radius_px(state)})
	return rings


## Reach in cells `blueprint_id` would have if placed centred on `center`
## (hill bonus and boons included, no Lantern buff yet), or -1 if unknown.
## Example: _tower_system.preview_reach_cells(&"archer", Vector2(96, 96)) -> 3
func preview_reach_cells(blueprint_id: StringName, center: Vector2) -> int:
	var data: TowerBlueprintData = _tower_table.get(blueprint_id) as TowerBlueprintData
	if data == null or data.focus == null:
		return -1
	var level: int = maxi(0, GGrid.square_height_level(center, data.foundation.footprint))
	if data.weapon != null and data.weapon.projectile_type == "AURA":
		return data.weapon.aura_radius_cells + terrain_range_bonus(level)
	return _get_effective_range(data.focus, data.shaft, level)


## Blind-zone radius in cells of a placed tower or a blueprint (its Focus
## min_range_cells; hills and boons never change it). 0 = none.
## Example: _tower_system.min_reach_cells(&"trebuchet") -> 3
func min_reach_cells(blueprint_id: StringName) -> int:
	var data: TowerBlueprintData = _tower_table.get(blueprint_id) as TowerBlueprintData
	if data == null or data.focus == null:
		return 0
	return data.focus.min_range_cells


## Effective range after Shaft's range_bonus_cells, the cone bonus and the
## hill bonus (added last, on top of the 8-cell cap: spec 2026-11-07-3d-terrain §4.2).
func _get_effective_range(focus: FocusComponent, shaft: ShaftComponent = null, terrain_level: int = 0) -> int:
	if focus.whole_map:
		return WHOLE_MAP_CELLS
	var range_bonus: int = (shaft.range_bonus_cells if shaft != null else 0) + terrain_range_bonus(terrain_level) \
		+ (boons.range_bonus_cells() if boons != null else 0)
	if focus.cone_half_angle <= 30.0:
		return focus.attack_range_cells + range_bonus + 2
	return focus.attack_range_cells + range_bonus


## Placement price on a hill: base × (1 + hill_cost_per_level × level), rounded.
## On an old foundation (rubble-piles spec) × old_foundation_cost_mult as well.
## Example: TowerSystem.terrain_cost(100, 1) == 125
static func terrain_cost(base_cost: int, level: int, on_old_foundation: bool = false) -> int:
	var tuning: TerrainTuning = TerrainTuning.load_default()
	return roundi(base_cost * (1.0 + tuning.hill_cost_per_level * level)
			* (tuning.old_foundation_cost_mult if on_old_foundation else 1.0))


## Cells a hill of `level` adds to every range of a tower standing on it.
## Example: TowerSystem.terrain_range_bonus(2) == 2
static func terrain_range_bonus(level: int) -> int:
	return TerrainTuning.load_default().hill_range_per_level * maxi(0, level)

# ---------------------------------------------------------------------------
# Attack resolution
# ---------------------------------------------------------------------------

## Tower Stats System Phase 1 (player-requested 2026-08-16): damage
## composition expanded from the old `weapon_damage × tier_dps_multiplier`
## to `base_damage × crit_mult × vs_tag_mult × boss_mult`, then reduced by
## the target's elemental resistance for weapon.element (see design/gdd/
## tower.md's new Damage Resolution Formula section). Crit and the status-
## effect proc chance are each an independent per-attack roll — a failed
## proc roll forwards effect_type as "" (Power effect not applied this hit),
## same convention as "no Power equipped at all."
func _try_attack(state: TowerMissionState, ready_target: int = -1) -> bool:
	# tower.md Rule 5a / Support archetype state exceptions table: on
	# attack-timer expiry a Support/AURA tower transitions straight to
	# ATTACKING and emits tower_aura_pulse unconditionally -- no monster
	# target is found or required, and no tower_attacked/projectile path
	# runs at all. Previously this branch didn't exist, so AURA weapons fell
	# through to the standard targeting path below and (since Support towers
	# ship with no meaningful weapon_damage) silently dealt 0 DPS forever
	# (TD-tower-007).
	if state.weapon.projectile_type == "AURA":
		var pulse := TowerAuraPulseEvent.new()
		pulse.tower_id = state.tower_id
		pulse.aura_effect_type = state.weapon.aura_effect_type
		pulse.aura_effect_value = state.weapon.aura_effect_value
		pulse.aura_radius_cells = state.weapon.aura_radius_cells + terrain_range_bonus(state.terrain_level)
		GEventBus.tower_aura_pulse.emit(pulse)
		_apply_aura_pulse(state)
		state.aura_applications_this_wave += 1  # tower.md Rule 23
		return true
	var target_id: int = ready_target if ready_target >= 0 else _find_target(state)
	if target_id == -1:
		state.idle_ticks += 1  # tower.md Rule 23 -- timer expired, no valid target
		return false
	if not _monster_cache.has(target_id):
		state.idle_ticks += 1  # rare race: target vanished between selection and lookup
		return false
	var entry: Dictionary = _monster_cache[target_id] as Dictionary
	var is_armored: bool = entry["is_armored"] as bool
	var is_siege: bool = state.foundation.tier == 4
	var is_crit: bool = _rolls_crit(state)
	if state.weapon.projectile_type == "QUAKE":
		_strike_around(state, target_id, is_siege, is_crit)
		return true
	if state.weapon.projectile_type == "ROLL":
		_roll_boulder(state, target_id, is_crit)
		return true
	if state.weapon.projectile_type == "SWALLOW":
		_lash_tongue(state, target_id, is_crit)
		return true
	if state.weapon.projectile_type == "RIFT":
		_open_rifts(state, target_id, is_crit)
		return true
	var damage: float = _hit_damage(state, entry, is_crit) * _burn_on(state, target_id)

	var effect_type: String = state.power.effect_type
	var effect_value: float = state.power.effect_value
	var effect_duration: float = state.power.effect_duration
	if effect_type != "" and randf() >= state.weapon.status_proc_chance:
		effect_type = ""  # proc roll failed — no status effect on this hit

	# ADR-0019 fix (2026-08-24): tower_projectile_fired always fires now, at
	# this instant (fire time) -- drives the tower's own recoil/punch
	# animation and spawns the cosmetic ProjectileVisual, decoupled from
	# when tower_attacked fires (see event_bus.gd's doc comments on both
	# signals for why this split exists).
	GEventBus.tower_projectile_fired.emit.call_deferred(state.tower_id, target_id, is_armored)

	if state.weapon.projectile_type == "HOMING" or state.weapon.projectile_type == "BALLISTIC":
		# Pooled, flight-time-delayed path: tower_attacked fires later, on
		# arrival (on_projectile_arrived()), not here. Splash also moves to
		# arrival -- see on_projectile_arrived()'s own doc comment.
		var payload: Dictionary = {
			"damage": damage,
			"is_siege": is_siege,
			"effect_type": effect_type,
			"effect_value": effect_value,
			"effect_duration": effect_duration,
			"armor_penetration": _armor_pierce(state),
			"is_crit": is_crit,
			"aoe_radius_cells": state.weapon.aoe_radius_cells,
		}
		# Free placement: fire from the tower's true centre. A state built without
		# place_tower_at() (unit fixtures) has no world_position; use its cell.
		var origin_world: Vector2 = _tower_center(state)
		var target_world: Vector2 = _monster_position(target_id)
		if state.weapon.projectile_type == "BALLISTIC":
			target_world = _monster_lead_position(target_id, ProjectileManager.BASE_FLIGHT_TIME_SEC)
		var fired: bool = _projectile_manager.fire(state.tower_id, StringName(state.weapon.projectile_type),
				origin_world, target_id, target_world, payload)
		if not fired:
			return true  # pool exhausted -- shot silently dropped, per ADR-0019's graceful-degradation contract
		_record_shot(state, target_id, damage)
		_loose_spirits(state, target_id)
		return true

	# BEAM (the only remaining projectile_type here) — unchanged: immediate,
	# no pool involvement, no flight delay.
	GEventBus.tower_attacked.emit.call_deferred(state.tower_id, target_id, damage, is_siege, is_armored,
			effect_type, effect_value, effect_duration, _armor_pierce(state), is_crit)
	_record_shot(state, target_id, damage)
	_apply_chain(state, target_id, damage, is_siege, is_crit)
	_bind_shadows(state, target_id)
	return true


func _rolls_crit(state: TowerMissionState) -> bool:
	var boon_crit: float = boons.crit_bonus() if boons != null else 0.0
	var top_crit_chance_bonus: float = state.top.bonus_value if state.top.bonus_type == "crit_chance" else 0.0
	return randf() < (state.weapon.crit_chance + top_crit_chance_bonus + boon_crit
			+ _constellation_bonus(state, Constellation.CRIT))


## What one hit of this tower deals to the monster in `entry` (a _monster_cache
## entry): base damage with every bonus, tag, boss and resistance factor. Armour
## is DamageStatus's part.
func _hit_damage(state: TowerMissionState, entry: Dictionary, is_crit: bool) -> float:
	# Top's bonus_type (new 2026-09-01) additively amplifies exactly one of
	# Weapon's own base stats -- never more than one, per bonus_type's own
	# validate() (only one type is ever active on a given Top instance).
	# state.top is never null (place_tower() substitutes an inert
	# TopComponent.new() for legacy content -- see that call site's comment),
	# and bonus_type "" contributes 0.0 to every branch below by construction.
	var top_damage_bonus: float = state.top.bonus_value if state.top.bonus_type == "damage" else 0.0
	var top_crit_damage_bonus: float = state.top.bonus_value if state.top.bonus_type == "crit_damage" else 0.0

	var base_damage: float = (state.weapon.weapon_damage + top_damage_bonus) * state.foundation.tier_dps_multiplier
	var crit_mult: float = (state.weapon.crit_multiplier + top_crit_damage_bonus) if is_crit else 1.0
	var vs_tag_mult: float = _resolve_vs_tag_multiplier(state.foundation, entry)
	var boss_mult: float = state.foundation.tier_boss_dps_multiplier if entry.get("is_boss", false) else 1.0
	var aura_mult: float = 1.0 + state.damage_buff_fraction + _rally_damage(state)  # TD-tower-008 fix
	var rank_mult: float = veterancy_multiplier(state.rank)
	var boon_mult: float = boons.tower_damage_mult(state.weapon.element) if boons != null else 1.0
	var constellation_mult: float = 1.0 + _constellation_bonus(state, Constellation.DAMAGE)
	var damage: float = base_damage * crit_mult * vs_tag_mult * boss_mult * aura_mult * rank_mult * boon_mult * constellation_mult \
			* (1.0 + state.crew_damage)
	var resistance: float = _resolve_element_resistance(state.weapon.element, entry)
	if resistance > 0.0:  # a weakness stays whole
		resistance *= 1.0 - _constellation_bonus(state, Constellation.PIERCE)
	return damage * (1.0 - resistance)


## The share of a monster's armor this tower's hits ignore: its weapon's own and that of
## a constellation of mixed signs.
func _armor_pierce(state: TowerMissionState) -> float:
	return minf(1.0, state.weapon.armor_penetration + _constellation_bonus(state, Constellation.PIERCE))


## A QUAKE blow (boss-blueprints spec 2026-12-27): every monster on the ground
## within the tower's range takes a full hit at once, the farthest as hard as the
## nearest. `target_id` is the one the shot is counted against. Emits tower_quaked.
func _strike_around(state: TowerMissionState, target_id: int, is_siege: bool, is_crit: bool) -> void:
	for entity_id: int in _candidates_in_range(state):
		var entry: Dictionary = _monster_cache[entity_id] as Dictionary
		var damage: float = _hit_damage(state, entry, is_crit)
		GEventBus.tower_attacked.emit.call_deferred(state.tower_id, entity_id, damage, is_siege,
				entry["is_armored"] as bool, "", 0.0, 0.0, _armor_pierce(state), is_crit)
		if entity_id == target_id:
			_record_shot(state, target_id, damage)
		else:
			state.damage_dealt += damage
	GEventBus.tower_quaked.emit(state.tower_id, WorldRange.radius_px(effective_range_of(state)))


## A ROLL shot (boss-blueprints spec 2026-12-27): a boulder lands ahead of the
## target and rolls back along the road it came by. Emits tower_boulder_thrown.
func _roll_boulder(state: TowerMissionState, target_id: int, is_crit: bool) -> void:
	var landing: Vector2 = _monster_lead_position(target_id, TowerBoulder.AIR_SECONDS)
	var route := PackedVector2Array([landing])
	if monster_trail_source.is_valid():
		route.append_array(monster_trail_source.call(target_id, state.weapon.roll_cells * WorldRange.CELL_PX))
	if route.size() < 2:
		route.append(landing)  # nothing behind it: the stone only lands
	var boulder := TowerBoulder.new(state.tower_id, route, is_crit)
	_boulders.append(boulder)
	_record_shot(state, target_id, 0.0)  # the damage is counted as it hits
	GEventBus.tower_boulder_thrown.emit(state.tower_id, boulder)


## Moves the boulders. Each monster one touches takes a full hit, once. A boulder
## goes with its tower, and one still rolling after the wave rolls out.
func _tick_boulders(delta: float) -> void:
	for i: int in range(_boulders.size() - 1, -1, -1):
		var boulder: TowerBoulder = _boulders[i]
		var state: TowerMissionState = placed_towers.get(boulder.tower_id) as TowerMissionState
		if state == null:
			boulder.stop()
		boulder.advance(delta)
		if state != null and boulder.age >= TowerBoulder.AIR_SECONDS:
			_crush_under(boulder, state)
		if boulder.is_done():
			_boulders.remove_at(i)


func _crush_under(boulder: TowerBoulder, state: TowerMissionState) -> void:
	for entity_id: int in _monster_cache:
		var entry: Dictionary = _monster_cache[entity_id] as Dictionary
		if boulder.struck.has(entity_id) or boulder.position().distance_to(_monster_position(entity_id)) > BOULDER_REACH_PX \
				or not can_target(state, entry, entity_id):
			continue
		boulder.struck[entity_id] = true
		var damage: float = _hit_damage(state, entry, boulder.is_crit)
		GEventBus.tower_attacked.emit.call_deferred(state.tower_id, entity_id, damage, state.foundation.tier == 4,
				entry["is_armored"] as bool, "", 0.0, 0.0, _armor_pierce(state), boulder.is_crit)
		state.damage_dealt += damage


## Hatches the moths the roosts lack, sends them after monsters during a wave
## and home otherwise. A moth goes with its tower; a jammed roost calls its home.
func _tick_moths(delta: float) -> void:
	for id: int in placed_towers:
		var roost: TowerMissionState = placed_towers[id] as TowerMissionState
		while roost.moths_hatched < roost.weapon.moth_count:
			roost.moths_hatched += 1
			var hatched := TowerMoth.new(id, _tower_center(roost)
					+ Vector2(MOTH_PERCH_GAP_PX * (roost.moths_hatched - 1), 0.0))
			_moths.append(hatched)
			GEventBus.tower_moth_hatched.emit(id, hatched)
	for i: int in range(_moths.size() - 1, -1, -1):
		var moth: TowerMoth = _moths[i]
		var state: TowerMissionState = placed_towers.get(moth.tower_id) as TowerMissionState
		if state == null:
			moth.gone = true
			_moths.remove_at(i)
		elif _current_phase != Phase.WAVE_ACTIVE or state.sabotaged_remaining > 0.0:
			moth.go_home(delta)
		else:
			_hunt(moth, state, delta)


## One moth's step: after its prey, and on to the nearest other monster once it
## has bitten. With only one around it circles until its attack speed lets it
## bite that one again, so the denser the crowd, the more it bites.
func _hunt(moth: TowerMoth, state: TowerMissionState, delta: float) -> void:
	moth.since_bite += delta
	if moth.target_id == -1 or moth.target_id == moth.last_bitten or not _is_prey(state, moth.target_id):
		moth.target_id = _next_prey(moth, state)
	if moth.target_id == -1:
		moth.go_home(delta)
		return
	var haste: float = _haste_of(state)
	var entry: Dictionary = _monster_cache[moth.target_id] as Dictionary
	var prey_at: Vector2 = _monster_position(moth.target_id)
	moth.hunts_flyer = entry.get("is_flying", false)
	if moth.target_id == moth.last_bitten and moth.since_bite < 1.0 / (state.weapon.attack_speed * haste):
		moth.circle(prey_at, delta, haste)
	elif moth.fly_to(prey_at, delta, haste) and moth.since_bite >= TowerMoth.BITE_GAP / haste:
		_moth_bites(moth, state, entry)


func _is_prey(state: TowerMissionState, entity_id: int) -> bool:
	return _monster_cache.has(entity_id) \
			and WorldRange.within(_tower_center(state), _monster_position(entity_id), effective_range_of(state)) \
			and can_target(state, _monster_cache[entity_id] as Dictionary, entity_id)


## The first prey of a hunt is the one the tower's aim setting picks. After that
## it is the nearest to the moth: one no other moth of the roost is after if it
## can, and the one it has just bitten only if there is no other.
func _next_prey(moth: TowerMoth, state: TowerMissionState) -> int:
	if moth.last_bitten == -1 and state.weapon.moth_count == 1:
		return _find_target(state)
	var taken: Array[int] = []
	for other: TowerMoth in _moths:
		if other != moth and other.tower_id == moth.tower_id:
			taken.append(other.target_id)
	var best_id: int = -1
	var best_score: float = INF
	for entity_id: int in _candidates_in_range(state):
		var score: float = moth.at.distance_to(_monster_position(entity_id))
		if entity_id in taken:
			score += 1.0e5
		if entity_id == moth.last_bitten:
			score += 1.0e6
		if score < best_score:
			best_score = score
			best_id = entity_id
	return best_id


func _moth_bites(moth: TowerMoth, state: TowerMissionState, entry: Dictionary) -> void:
	var is_crit: bool = _rolls_crit(state)
	var damage: float = _hit_damage(state, entry, is_crit)
	var burns: bool = randf() < state.weapon.status_proc_chance
	GEventBus.tower_attacked.emit.call_deferred(state.tower_id, moth.target_id, damage, state.foundation.tier == 4,
			entry["is_armored"] as bool, state.power.effect_type if burns else "", state.power.effect_value,
			state.power.effect_duration, _armor_pierce(state), is_crit)
	_record_shot(state, moth.target_id, damage)
	GEventBus.tower_moth_bit.emit(state.tower_id, moth.target_id)
	moth.last_bitten = moth.target_id
	moth.since_bite = 0.0


## Every nest lays eggs until it is full, wave or not, and sends its hatchlings
## out one after another once there is something to bite. A jammed nest rests.
func _tick_nests(delta: float) -> void:
	for id: int in placed_towers:
		var state: TowerMissionState = placed_towers[id] as TowerMissionState
		if state.weapon.clutch_size <= 0 or state.sabotaged_remaining > 0.0:
			continue
		if state.eggs < 0:
			_set_eggs(state, 0)
		if state.eggs < state.weapon.clutch_size:
			state.egg_progress += state.weapon.attack_speed * _haste_of(state) * delta
			if state.egg_progress >= 1.0:
				state.egg_progress -= 1.0
				_set_eggs(state, state.eggs + 1)
		state.hatch_wait -= delta
		if state.eggs == 0 or state.hatch_wait > 0.0 or _current_phase != Phase.WAVE_ACTIVE:
			continue
		var hatchling := TowerHatchling.new(id, _tower_center(state))
		hatchling.target_id = _next_bite(hatchling, state)
		if hatchling.target_id == -1:
			continue
		state.hatch_wait = HATCH_GAP
		_hatchlings.append(hatchling)
		_set_eggs(state, state.eggs - 1)
		GEventBus.tower_hatchling_sent.emit(id, hatchling)


func _set_eggs(state: TowerMissionState, count: int) -> void:
	state.eggs = count
	GEventBus.tower_eggs_changed.emit(state.tower_id, count)


## Moves the hatchlings. One whose prey is gone turns to another; with none left,
## or after the wave, it runs home and is an egg again if the nest has room.
func _tick_hatchlings(delta: float) -> void:
	for i: int in range(_hatchlings.size() - 1, -1, -1):
		var hatchling: TowerHatchling = _hatchlings[i]
		var state: TowerMissionState = placed_towers.get(hatchling.tower_id) as TowerMissionState
		if state == null:
			hatchling.gone = true
		elif _current_phase != Phase.WAVE_ACTIVE:
			hatchling.target_id = -1
		elif hatchling.target_id == -1 or not _is_prey(state, hatchling.target_id):
			hatchling.target_id = _next_bite(hatchling, state)
		if hatchling.gone:
			pass
		elif hatchling.target_id == -1:
			if hatchling.run_to(hatchling.nest, delta):
				hatchling.gone = true
				if state.eggs < state.weapon.clutch_size:
					_set_eggs(state, state.eggs + 1)
		elif hatchling.run_to(_monster_position(hatchling.target_id), delta):
			hatchling.gone = true
			_hatchling_bites(hatchling, state)
		if hatchling.gone:
			_hatchlings.remove_at(i)


## The monster the tower's aim setting picks, unless the hatchlings already after
## it are enough to kill it: then the nearest one that isn't spoken for. -1 with
## nothing in reach.
func _next_bite(hatchling: TowerHatchling, state: TowerMissionState) -> int:
	var wanted: int = _find_target(state)
	if wanted == -1:
		return -1
	var after: Dictionary[int, int] = {}
	for other: TowerHatchling in _hatchlings:
		if other != hatchling and other.tower_id == hatchling.tower_id:
			after[other.target_id] = after.get(other.target_id, 0) + 1
	if not _is_spoken_for(state, wanted, after):
		return wanted
	var best_id: int = wanted
	var best_distance: float = INF
	for entity_id: int in _candidates_in_range(state):
		var distance: float = hatchling.at.distance_to(_monster_position(entity_id))
		if distance < best_distance and not _is_spoken_for(state, entity_id, after):
			best_distance = distance
			best_id = entity_id
	return best_id


func _is_spoken_for(state: TowerMissionState, entity_id: int, after: Dictionary[int, int]) -> bool:
	if not after.has(entity_id):
		return false
	var entry: Dictionary = _monster_cache[entity_id] as Dictionary
	var share: float = monster_health_source.call(entity_id) if monster_health_source.is_valid() else 1.0
	return after[entity_id] * _hit_damage(state, entry, false) >= (entry["hp"] as float) * share


func _hatchling_bites(hatchling: TowerHatchling, state: TowerMissionState) -> void:
	var entry: Dictionary = _monster_cache[hatchling.target_id] as Dictionary
	var is_crit: bool = _rolls_crit(state)
	var damage: float = _hit_damage(state, entry, is_crit)
	GEventBus.tower_attacked.emit.call_deferred(state.tower_id, hatchling.target_id, damage, state.foundation.tier == 4,
			entry["is_armored"] as bool, "", 0.0, 0.0, _armor_pierce(state), is_crit)
	_record_shot(state, hatchling.target_id, damage)
	GEventBus.tower_hatchling_bit.emit(state.tower_id, hatchling.target_id)


## A Duskbinder's hit ties its target to the monsters nearest to it
## (MonsterManager.bind_shadows). The hit lands after that, so it is shared too.
func _bind_shadows(state: TowerMissionState, target_id: int) -> void:
	if state.weapon.bind_count < 2 or not shadow_bind_sink.is_valid():
		return
	var middle: Vector2 = _monster_position(target_id)
	var near: Array[int] = []
	for entity_id: int in _monster_cache:
		if entity_id != target_id and middle.distance_to(_monster_position(entity_id)) <= BIND_REACH_PX \
				and can_target(state, _monster_cache[entity_id] as Dictionary, entity_id):
			near.append(entity_id)
	near.sort_custom(func(a: int, b: int) -> bool:
		return middle.distance_squared_to(_monster_position(a)) < middle.distance_squared_to(_monster_position(b)))
	var tied: Array[int] = [target_id]
	tied.append_array(near.slice(0, state.weapon.bind_count - 1))
	shadow_bind_sink.call(tied, state.tower_id, state.weapon.bind_share, BIND_SECONDS)


## A WALL tower (boss-blueprints spec 2026-12-27) raises a wall in front of a
## monster in range, strikes everything pressed against it at its attack speed, and
## rests once it is down. Haste shortens the rest too.
func _tick_wall(state: TowerMissionState, delta: float) -> void:
	if state.wall == null:
		state.wall_rest -= delta * _haste_of(state)
		if state.wall_rest <= 0.0:
			state.wall = _raise_wall(state)
			state.wall_rest = 0.0 if state.wall != null else WALL_LOOK_GAP
			state.attack_timer_remaining = WALL_FIRST_BLOW
		return
	if state.wall.down:
		if _monster_cache.has(state.wall.smashed_by):
			_strike_plain(state, state.wall.smashed_by, WALL_SMASH_SHARE, _rolls_crit(state))
		state.wall = null
		state.wall_rest = WALL_REST
		return
	state.attack_timer_remaining -= delta
	if state.attack_timer_remaining > 0.0 or state.wall.pressed.is_empty():
		return
	state.attack_timer_remaining = 1.0 / (state.weapon.attack_speed * _haste_of(state))
	state.wall.blows += 1
	state.shots_fired += 1
	var is_crit: bool = _rolls_crit(state)
	for entity_id: int in state.wall.pressed:
		if _monster_cache.has(entity_id):
			_strike_plain(state, entity_id, 1.0, is_crit)


## The wall goes up before the monster the tower's aim setting picks, or the
## furthest along of the others if that one can't be held. Null with none.
func _raise_wall(state: TowerMissionState) -> RoadWall:
	var wanted: int = _find_target(state)
	if wanted == -1 or not road_wall_sink.is_valid():
		return null
	var in_reach: Array[int] = _candidates_in_range(state)
	in_reach.sort_custom(func(a: int, b: int) -> bool:
		if a == wanted or b == wanted:
			return a == wanted
		return _monster_cache[a]["path_step_index"] > _monster_cache[b]["path_step_index"])
	for entity_id: int in in_reach:
		var wall: RoadWall = road_wall_sink.call(entity_id, state.tower_id, state.weapon.wall_seconds)
		if wall != null:
			return wall
	return null


## One hit of the tower without a shot or an effect, times `share`.
func _strike_plain(state: TowerMissionState, entity_id: int, share: float, is_crit: bool) -> void:
	var entry: Dictionary = _monster_cache[entity_id] as Dictionary
	var damage: float = _hit_damage(state, entry, is_crit) * share
	GEventBus.tower_attacked.emit.call_deferred(state.tower_id, entity_id, damage, state.foundation.tier == 4,
			entry["is_armored"] as bool, "", 0.0, 0.0, _armor_pierce(state), is_crit)
	state.damage_dealt += damage


## A monster with spores on it fell: a toadstool grows there. Emits
## toadstool_sprouted.
func _sprout(entity_id: int, at: Vector2) -> void:
	var tower_id: int = _spored.get(entity_id, -1)
	_spored.erase(entity_id)
	if not placed_towers.has(tower_id):
		return
	var own: Array[Toadstool] = _toadstools.filter(func(other: Toadstool) -> bool: return other.tower_id == tower_id)
	if own.size() >= TOADSTOOL_CAP:
		own[0].gone = true
		_toadstools.erase(own[0])
	var toadstool := Toadstool.new(tower_id, at)
	_toadstools.append(toadstool)
	GEventBus.toadstool_sprouted.emit(toadstool)


## Toadstools grow, wither with their tower, and burst under monsters.
func _tick_toadstools(delta: float) -> void:
	for i: int in range(_toadstools.size() - 1, -1, -1):
		var toadstool: Toadstool = _toadstools[i]
		var state: TowerMissionState = placed_towers.get(toadstool.tower_id) as TowerMissionState
		toadstool.age += delta
		if state == null:
			toadstool.gone = true
		elif toadstool.is_ripe() and _is_stepped_on(toadstool):
			_burst_toadstool(toadstool, state)
		if toadstool.gone:
			_toadstools.remove_at(i)


func _is_stepped_on(toadstool: Toadstool) -> bool:
	for entity_id: int in _monster_cache:
		if not (_monster_cache[entity_id] as Dictionary).get("is_flying", false) \
				and _monster_position(entity_id).distance_to(toadstool.at) <= Toadstool.TRIGGER_PX \
				and (not monster_targetable_source.is_valid() or monster_targetable_source.call(entity_id)):
			return true
	return false


## The burst hits every monster near it that isn't underground and leaves spores
## on them, so one toadstool can lead to the next. Emits toadstool_burst.
func _burst_toadstool(toadstool: Toadstool, state: TowerMissionState) -> void:
	toadstool.gone = true
	toadstool.burst = true
	for entity_id: int in _monster_cache:
		if _monster_position(entity_id).distance_to(toadstool.at) > TOADSTOOL_BURST_PX \
				or monster_targetable_source.is_valid() and not monster_targetable_source.call(entity_id):
			continue
		_strike_plain(state, entity_id, state.weapon.spore_burst, false)
		_spored[entity_id] = state.tower_id
	GEventBus.toadstool_burst.emit(state.tower_id, toadstool.at, TOADSTOOL_BURST_PX)


## The strength of a heating weapon's next hit on `target_id` (1.0 = plain, and for
## every other weapon), which also makes the one after it stronger. Emits
## prism_ray_lit the first time a tower fires.
func _burn_on(state: TowerMissionState, target_id: int) -> float:
	if state.weapon.heat_step <= 0.0:
		return 1.0
	var ray: PrismRay = _rays.get(state.tower_id)
	if ray == null:
		ray = PrismRay.new(state.tower_id)
		_rays[state.tower_id] = ray
		GEventBus.prism_ray_lit.emit(ray)
	if ray.target_id != target_id:
		_drop_ray(ray, state)
		ray.target_id = target_id
	ray.cap = state.weapon.heat_cap
	var strength: float = 1.0 + ray.heat
	ray.heat = minf(ray.heat + state.weapon.heat_step, ray.cap)
	return strength


## The ray goes dark and cools down to what the weapon keeps.
func _drop_ray(ray: PrismRay, state: TowerMissionState) -> void:
	if ray.target_id != -1:
		ray.heat *= state.weapon.heat_kept
	ray.target_id = -1


## What a tower holds now, as one line for its card: eggs, spirits, the ray's heat, or what
## its spot is worth to a rift weapon (its damage at the farthest entrance), else who mans
## it. "" = nothing.
## Example: holds_line(nest_id) -> "Eggs: 2 of 4"
func holds_line(tower_id: int) -> String:
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	if state == null or state.weapon == null:
		return ""
	if state.weapon.clutch_size > 0:
		return TranslationServer.translate(&"HUD_HOLDS_EGGS") % [maxi(state.eggs, 0), state.weapon.clutch_size]
	if state.weapon.spirit_cap > 0:
		return TranslationServer.translate(&"HUD_HOLDS_SPIRITS") % [state.spirits, state.weapon.spirit_cap]
	if state.weapon.heat_step > 0.0:
		var ray: PrismRay = _rays.get(tower_id)
		return TranslationServer.translate(&"HUD_HOLDS_HEAT") % roundi((ray.heat if ray != null else 0.0) * 100.0)
	if state.weapon.distance_step > 0.0:
		var cells: float = 0.0
		for spawn: Vector2i in _grid.get_spawn_cells():
			cells = maxf(cells, _grid.cell_to_world(spawn).distance_to(_tower_center(state)) / _grid.get_cell_size())
		return TranslationServer.translate(&"HUD_HOLDS_SPOT") % roundi(state.weapon.distance_step * minf(cells, RIFT_FAR_CELLS) * 100.0)
	var crew: String = crew_line(tower_id)
	return "" if crew.is_empty() else TranslationServer.translate(&"HUD_HOLDS_CREW") % crew


## Rays let go of what fell, got away or hid, and go dark with a jammed tower.
func _tick_rays() -> void:
	for tower_id: int in _rays.keys():
		var ray: PrismRay = _rays[tower_id]
		var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
		if state == null:
			ray.target_id = -1
			ray.gone = true
			_rays.erase(tower_id)
		elif _current_phase != Phase.WAVE_ACTIVE:
			ray.target_id = -1
			ray.heat = 0.0
		elif state.sabotaged_remaining > 0.0 or not _still_reaches(state, ray.target_id):
			_drop_ray(ray, state)


func _still_reaches(state: TowerMissionState, entity_id: int) -> bool:
	return _monster_cache.has(entity_id) \
			and WorldRange.within(_tower_center(state), _monster_position(entity_id), effective_range_of(state)) \
			and can_target(state, _monster_cache[entity_id] as Dictionary, entity_id)


## A RIFT attack (boss-blueprints spec 2026-12-27): a rift opens over the target and
## over the next monsters along the road, rift_count in all. Emits rift_opened.
func _open_rifts(state: TowerMissionState, target_id: int, is_crit: bool) -> void:
	var targets: Array[int] = [target_id]
	if state.weapon.rift_count > 1:
		var others: Array[int] = _candidates_in_range(state)
		others.erase(target_id)
		others.sort_custom(func(a: int, b: int) -> bool:
			return _monster_cache[a]["path_step_index"] > _monster_cache[b]["path_step_index"])
		targets.append_array(others.slice(0, state.weapon.rift_count - 1))
	_record_shot(state, target_id, 0.0)
	for entity_id: int in targets:
		var strike := RiftStrike.new(state.tower_id, entity_id, _monster_position(entity_id), is_crit)
		_rift_strikes.append(strike)
		GEventBus.rift_opened.emit(strike)


## Blades follow their monster and land; farther from the tower they hit harder.
func _tick_rifts(delta: float) -> void:
	for i: int in range(_rift_strikes.size() - 1, -1, -1):
		var strike: RiftStrike = _rift_strikes[i]
		var state: TowerMissionState = placed_towers.get(strike.tower_id) as TowerMissionState
		strike.age += delta
		if _monster_cache.has(strike.target_id):
			strike.at = _monster_position(strike.target_id)
		if state == null:
			strike.done = true
		elif strike.age >= RiftStrike.FALL_SECONDS:
			strike.done = true
			strike.landed = true
			var under: int = _under_blade(strike, state)
			if under != -1:
				_strike_plain(state, under, rift_strength(state, strike.at), strike.is_crit)
		if strike.done:
			_rift_strikes.remove_at(i)


## The monster the blade was meant for, or the nearest one to where that fell.
func _under_blade(strike: RiftStrike, state: TowerMissionState) -> int:
	var best_id: int = -1
	var best: float = RIFT_CATCH_PX
	for entity_id: int in _monster_cache:
		if not can_target(state, _monster_cache[entity_id] as Dictionary, entity_id):
			continue
		if entity_id == strike.target_id:
			return entity_id
		var away: float = strike.at.distance_to(_monster_position(entity_id))
		if away <= best:
			best = away
			best_id = entity_id
	return best_id


## What distance makes of a Rift Obelisk's hit at `at` (1.0 = plain).
## Example: rift_strength(state, ten cells away) -> 2.0
func rift_strength(state: TowerMissionState, at: Vector2) -> float:
	var cells: float = _tower_center(state).distance_to(at) / WorldRange.CELL_PX
	return 1.0 + state.weapon.distance_step * minf(cells, RIFT_FAR_CELLS)


## What tied shadows pass on counts as the Duskbinder's damage.
func _on_shadow_echoed(tower_id: int, _entity_id: int, amount: float) -> void:
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	if state != null:
		state.damage_dealt += amount


## A SWALLOW attack (boss-blueprints spec 2026-12-27): the tongue pulls in up to
## belly_size monsters the maw has room for. They come back out further up the
## road and take the hit then (_on_monster_spat). Bosses are too big and nothing
## goes down twice: with only those in reach the tongue strikes the target.
func _lash_tongue(state: TowerMissionState, target_id: int, is_crit: bool) -> void:
	var food: Array[int] = []
	for entity_id: int in _candidates_in_range(state):
		var entry: Dictionary = _monster_cache[entity_id] as Dictionary
		if not entry.get("is_boss", false) and not entry.get("swallowed", false):
			food.append(entity_id)
	food.sort_custom(func(a: int, b: int) -> bool:
		if a == target_id or b == target_id:
			return a == target_id
		return _monster_cache[a]["path_step_index"] > _monster_cache[b]["path_step_index"])
	var seconds: float = maxf(SWALLOW_SHARE / (state.weapon.attack_speed * _haste_of(state)), MIN_SWALLOW_SECONDS)
	var taken: int = 0
	for entity_id: int in food:
		if taken >= state.weapon.belly_size or not monster_swallow_sink.is_valid():
			break
		if monster_swallow_sink.call(entity_id, state.tower_id, seconds, SPIT_CELLS):
			taken += 1
			_monster_cache[entity_id]["swallowed"] = true
			_record_shot(state, entity_id, 0.0)  # the damage is counted when it comes out
			GEventBus.tower_tongue_lashed.emit(state.tower_id, entity_id, true)
	if taken > 0:
		return
	_strike_with_tongue(state, target_id, is_crit)
	state.shots_fired += 1
	GEventBus.tower_tongue_lashed.emit(state.tower_id, target_id, false)


func _strike_with_tongue(state: TowerMissionState, entity_id: int, is_crit: bool) -> void:
	var entry: Dictionary = _monster_cache[entity_id] as Dictionary
	var damage: float = _hit_damage(state, entry, is_crit)
	GEventBus.tower_attacked.emit.call_deferred(state.tower_id, entity_id, damage, state.foundation.tier == 4,
			entry["is_armored"] as bool, state.power.effect_type, state.power.effect_value, state.power.effect_duration,
			_armor_pierce(state), is_crit)
	state.damage_dealt += damage


## A monster a maw held is back on the road: now the hit lands. None if the tower
## was sold or destroyed meanwhile.
func _on_monster_spat(entity_id: int, tower_id: int, landed: bool) -> void:
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	if landed and state != null and _monster_cache.has(entity_id):
		_strike_with_tongue(state, entity_id, _rolls_crit(state))


## Every spirit of the tower throws a wisp along with its shot: each at another
## monster in range, the shot's own target last, then round again. Emits
## tower_spirits_loosed with the target of each.
func _loose_spirits(state: TowerMissionState, target_id: int) -> void:
	if state.spirits <= 0:
		return
	var targets: Array[int] = _candidates_in_range(state)
	targets.erase(target_id)
	targets.append(target_id)
	var loosed := PackedInt32Array()
	for i: int in state.spirits:
		var id: int = targets[i % targets.size()]
		var damage: float = _hit_damage(state, _monster_cache[id] as Dictionary, false) * SPIRIT_DAMAGE_SHARE
		var payload: Dictionary = {"damage": damage, "is_siege": false, "effect_type": "", "effect_value": 0.0,
				"effect_duration": 0.0, "armor_penetration": _armor_pierce(state), "is_crit": false,
				"aoe_radius_cells": 0}
		if _projectile_manager.fire(state.tower_id, &"HOMING", _tower_center(state), id, _monster_position(id), payload):
			state.damage_dealt += damage
			loosed.append(id)
	GEventBus.tower_spirits_loosed.emit(state.tower_id, loosed)


## A monster fell at `at`: every tower with room for its spirit and in range of
## the spot takes it in. Emits tower_spirits_changed.
func _gather_spirit(at: Vector2) -> void:
	for id: int in placed_towers:
		var state: TowerMissionState = placed_towers[id] as TowerMissionState
		if state.spirits < state.weapon.spirit_cap and WorldRange.within(_tower_center(state), at, effective_range_of(state)):
			state.spirits += 1
			GEventBus.tower_spirits_changed.emit(id, state.spirits, at)


## tower.md Rule 23 (TowerWaveSummary): records one confirmed successful
## attack against target_id -- called only once fire is certain to have
## actually happened (after _projectile_manager.fire() returns true for
## BALLISTIC/HOMING, or immediately for BEAM's synchronous path). damage_dealt
## uses this primary hit's already-resolved damage value, matching Rule 23's
## AC ("damage_dealt equals the sum of all damage_dealt fields across those
## N tower_attacked events") -- splash damage to secondary targets is tracked
## separately in _apply_splash_damage(), added to damage_dealt only (splash
## is not itself a distinct "shot").
func _record_shot(state: TowerMissionState, target_id: int, damage: float) -> void:
	state.shots_fired += 1
	state.damage_dealt += damage
	if state.focus.targeting_mode == "SCATTER":
		state.scatter_target_cycle[target_id] = int(state.scatter_target_cycle.get(target_id, 0)) + 1


## Formula 1c (design/gdd/tower.md) — every other monster within the
## weapon.aoe_radius_cells WorldRange circle around the blast centre (the
## primary target's position) takes a falloff-scaled fraction of the primary's already-resolved damage. Crit/
## vs-tag/boss/resistance are NOT re-rolled per splash target — every hit
## monster shares the same resolved `damage` number, just scaled down by
## distance. Status effects deliberately do not splash (effect_type always
## forwarded as "" here) — see Formula 1c's own doc comment for why.
func _apply_splash_damage(state: TowerMissionState, primary_id: int, blast_center: Vector2,
		damage: float, is_siege: bool, is_crit: bool) -> void:
	var radius_px: float = WorldRange.radius_px(state.weapon.aoe_radius_cells)
	for entity_id: int in _monster_cache:
		if entity_id == primary_id:
			continue
		var entry: Dictionary = _monster_cache[entity_id] as Dictionary
		if entry.get("is_flying", false):
			continue  # a ground burst never reaches a flyer (archetype counter, 2026-11-02)
		var distance: float = blast_center.distance_to(_monster_position(entity_id))
		if distance > radius_px:
			continue
		var falloff_fraction: float = distance / radius_px
		var splash_multiplier: float = lerpf(1.0, MIN_SPLASH_FALLOFF, falloff_fraction)
		var splash_damage: float = damage * splash_multiplier
		var is_armored: bool = entry["is_armored"] as bool
		GEventBus.tower_attacked.emit.call_deferred(state.tower_id, entity_id, splash_damage, is_siege,
				is_armored, "", 0.0, 0.0, _armor_pierce(state), is_crit)
		# tower.md Rule 23: splash is real weapon damage delivered, so it
		# counts toward damage_dealt -- but it is not itself a distinct
		# "shot" (shots_fired/scatter_target_cycle are only touched by the
		# primary hit in _record_shot(), not here).
		state.damage_dealt += splash_damage


## Chain lightning (backlog 2026-12-13): after `primary_id` takes `damage`,
## the hit jumps weapon.chain_count more times, each to the nearest monster
## not yet struck within CHAIN_RANGE_CELLS of the last one that this tower
## could target (flyers included unless the weapon is lobbed; burrowed and
## unrevealed stealthed monsters are skipped). Each jump deals
## CHAIN_DAMAGE_FALLOFF of the previous jump's damage, carries no status
## effect (same rule as splash) and counts toward damage_dealt but not
## shots_fired. Emits tower_chain_arced with the struck ids when at least one
## jump happened. Returns the ids struck, primary first.
## A primary standing in a flood adds TerrainTuning.flood_chain_jumps jumps.
## Example: _apply_chain(state, 7, 15.0, false, false) -> [7, 9, 4]
func _apply_chain(state: TowerMissionState, primary_id: int, damage: float, is_siege: bool,
		is_crit: bool) -> PackedInt32Array:
	var struck := PackedInt32Array([primary_id])
	if state.weapon.chain_count <= 0 or not _monster_cache.has(primary_id):
		return struck
	var from: Vector2 = _monster_position(primary_id)
	var jump_damage: float = damage
	var jumps: int = state.weapon.chain_count
	if GGrid.is_flooded(GGrid.world_to_cell(from)):  # water carries the current
		jumps += TerrainTuning.load_default().flood_chain_jumps
	for _jump: int in jumps:
		var best_id: int = -1
		var best_distance: float = INF
		for entity_id: int in _monster_cache:
			if struck.has(entity_id):
				continue
			var entry: Dictionary = _monster_cache[entity_id] as Dictionary
			var pos: Vector2 = _monster_position(entity_id)
			if not WorldRange.within(from, pos, CHAIN_RANGE_CELLS) or not can_target(state, entry, entity_id):
				continue
			var distance: float = from.distance_squared_to(pos)
			if distance < best_distance:
				best_distance = distance
				best_id = entity_id
		if best_id == -1:
			break
		jump_damage *= CHAIN_DAMAGE_FALLOFF
		var is_armored: bool = (_monster_cache[best_id] as Dictionary)["is_armored"] as bool
		GEventBus.tower_attacked.emit.call_deferred(state.tower_id, best_id, jump_damage, is_siege,
				is_armored, "", 0.0, 0.0, _armor_pierce(state), is_crit)
		state.damage_dealt += jump_damage
		struck.append(best_id)
		from = _monster_position(best_id)
	if struck.size() > 1:
		GEventBus.tower_chain_arced.emit(state.tower_id, struck)
	return struck


## TD-tower-008 fix — the buff-application half of TD-tower-007's original
## gap: a Support tower's pulse refreshes damage_buff_fraction/
## damage_buff_remaining on every allied tower (including itself; no
## self-exclusion is specified anywhere and a Support tower buffing its own
## HP-only combat presence is harmless -- it never reaches _try_attack's
## damage path itself) whose centre is within the aura_radius_cells WorldRange
## circle (same rule as every other range check in this file). Effects:
## "damage_buff" (damage fraction), "haste" (attack speed fraction, War Drum)
## and "range_buff" (whole cells of attack range, Seer's Lantern), each capped
## by its MAX_* constant. Any other aura_effect_type is a no-op (the project's
## "unrecognized value = inert, not an error" convention for content enums).
func _apply_aura_pulse(source_state: TowerMissionState) -> void:
	var effect: String = source_state.weapon.aura_effect_type
	if effect != "damage_buff" and effect != "haste" and effect != "range_buff":
		return
	var value: float = source_state.weapon.aura_effect_value
	var radius: int = source_state.weapon.aura_radius_cells + terrain_range_bonus(source_state.terrain_level)
	var origin: Vector2 = _tower_center(source_state)
	for id: int in placed_towers:
		var ally: TowerMissionState = placed_towers[id] as TowerMissionState
		if not WorldRange.within(origin, _tower_center(ally), radius):
			continue
		match effect:
			"damage_buff":
				ally.damage_buff_fraction = maxf(ally.damage_buff_fraction, clampf(value, 0.0, MAX_DAMAGE_BUFF_FRACTION))
				ally.damage_buff_remaining = AURA_BUFF_DURATION
			"haste":
				ally.haste_buff_fraction = maxf(ally.haste_buff_fraction, clampf(value, 0.0, MAX_HASTE_FRACTION))
				ally.haste_buff_remaining = AURA_BUFF_DURATION
			"range_buff":
				ally.range_buff_cells = maxi(ally.range_buff_cells, clampi(roundi(value), 0, MAX_RANGE_BUFF_CELLS))
				ally.range_buff_remaining = AURA_BUFF_DURATION


## Looks up foundation.bonus_damage_vs_tags against the target's cached
## archetype_tag. Returns 1.0 (no bonus) if the tag is absent or the
## dictionary has no entry for it — missing-key-means-no-bonus is the same
## backward-compatible convention MonsterResource.elemental_resistances uses.
## Anti-air (backlog 2026-12-15): a flying monster also matches the
## FLYING_TAG key, stacking multiplicatively with its archetype tag's bonus.
## Example: {&"flying": 3.0} on a Skyhook Ballista -> x3 vs an Ashwing Moth.
func _resolve_vs_tag_multiplier(foundation: FoundationComponent, monster_cache_entry: Dictionary) -> float:
	var mult: float = 1.0
	var tag: StringName = monster_cache_entry.get("archetype_tag", &"") as StringName
	if tag != &"":
		mult *= foundation.bonus_damage_vs_tags.get(tag, 1.0) as float
	if monster_cache_entry.get("is_flying", false):
		mult *= foundation.bonus_damage_vs_tags.get(FLYING_TAG, 1.0) as float
	return mult


## Looks up the target's cached elemental_resistances against the weapon's
## element. "" (physical) never resolves to anything but 0.0 resistance —
## no monster content authors a "" key in elemental_resistances (see that
## field's own doc comment).
func _resolve_element_resistance(element: String, monster_cache_entry: Dictionary) -> float:
	if element == "":
		return 0.0
	var resistances: Dictionary = monster_cache_entry.get("elemental_resistances", {}) as Dictionary
	return resistances.get(canonical_element(element), 0.0) as float


## Maps a tower element onto the key monsters author resistances under:
## towers say "frost", hero skills and monster data say "ice".
## Example: canonical_element("frost") -> "ice"; canonical_element("fire") -> "fire".
static func canonical_element(element: String) -> String:
	return "ice" if element == "frost" else element


## Returns the entity_id of the lowest-HP monster in range, or -1 if none.
## Tiebreak (tower.md Rule 15): HP-primary modes skip straight to lowest
## entity_id on a tie (tiebreaker 2, "lowest current_hp," is redundant when
## HP is already the primary sort).
func _find_lowest_hp_target(state: TowerMissionState) -> int:
	var best_id: int = -1
	var best_hp: float = INF
	for entity_id: int in _candidates_in_range(state):
		var hp: float = _target_hp(entity_id)
		if hp < best_hp or (hp == best_hp and entity_id < best_id):
			best_hp = hp
			best_id = entity_id
	return best_id


## tower.md Rule 15 — HIGHEST_HP: same shape as _find_lowest_hp_target, HP
## comparison inverted. Same tiebreak rule (HP-primary modes skip straight
## to lowest entity_id).
func _find_highest_hp_target(state: TowerMissionState) -> int:
	var best_id: int = -1
	var best_hp: float = -INF
	for entity_id: int in _candidates_in_range(state):
		var hp: float = _target_hp(entity_id)
		if hp > best_hp or (hp == best_hp and entity_id < best_id):
			best_hp = hp
			best_id = entity_id
	return best_id


func _target_hp(entity_id: int) -> float:
	if combat_registry != null:
		return combat_registry.current_hp(entity_id)
	return float((_monster_cache[entity_id] as Dictionary)["hp"])


func _find_closest_to_goal_target(state: TowerMissionState) -> int:
	return _route_target(state, true)


func _find_furthest_from_goal_target(state: TowerMissionState) -> int:
	return _route_target(state, false)


## First and Last compare distance across routes. Negating the score reverses
## only the primary sort, preserving lower HP and lower ID as tiebreakers.
func _route_target(state: TowerMissionState, first: bool) -> int:
	var best_id: int = -1
	var best_score: float = INF
	var best_hp: float = INF
	for entity_id: int in _candidates_in_range(state):
		var distance: float = combat_registry.distance_to_goal(entity_id) if combat_registry != null \
				else -float((_monster_cache[entity_id] as Dictionary).get("path_step_index", 0))
		var score: float = distance if first else -distance
		var hp: float = _target_hp(entity_id)
		if score < best_score or (score == best_score and (hp < best_hp \
				or (hp == best_hp and entity_id < best_id))):
			best_score = score
			best_hp = hp
			best_id = entity_id
	return best_id


## "Closest" (player-set): the monster nearest the tower's centre wins.
## Tiebreak: lowest entity_id.
func _find_closest_to_tower_target(state: TowerMissionState) -> int:
	var center: Vector2 = _tower_center(state)
	var best_id: int = -1
	var best_dist: float = INF
	for entity_id: int in _candidates_in_range(state):
		var dist: float = center.distance_squared_to(_monster_position(entity_id))
		if dist < best_dist or (dist == best_dist and entity_id < best_id):
			best_dist = dist
			best_id = entity_id
	return best_id


## tower.md Rule 15 — SPAWN_ORDER: lowest entity_id among valid candidates.
## Fully deterministic on its own; entity_id is a total order, so no
## separate tiebreaker chain is needed (Rule 15's own wording).
func _find_spawn_order_target(state: TowerMissionState) -> int:
	var best_id: int = -1
	for entity_id: int in _candidates_in_range(state):
		if best_id == -1 or entity_id < best_id:
			best_id = entity_id
	return best_id


## tower.md Rule 15 — SCATTER: deterministic round-robin cycle through the
## candidate pool (sorted ascending by entity_id, same ordering as
## SPAWN_ORDER), advancing state.scatter_index by exactly 1 per firing
## cycle. Repeat-guard: if the naive pick would re-select
## last_scatter_target_id and 2+ candidates remain, picks the next
## candidate in the sorted list instead. A single remaining candidate is
## always re-targeted (no guard — no different target exists to skip to).
## Skips all tiebreakers (index-driven, not ranking-driven) per Rule 15.
func _find_scatter_target(state: TowerMissionState) -> int:
	var candidates: Array[int] = _candidates_in_range(state)
	if candidates.is_empty():
		return -1
	candidates.sort()
	var index: int = state.scatter_index % candidates.size()
	var picked: int = candidates[index]
	if picked == state.last_scatter_target_id and candidates.size() >= 2:
		index = (index + 1) % candidates.size()
		picked = candidates[index]
	state.scatter_index += 1
	state.last_scatter_target_id = picked
	return picked


## Candidate monsters within this tower's effective range/cone (Formula 2),
## shared by every targeting mode below.
func _candidates_in_range(state: TowerMissionState) -> Array[int]:
	var result: Array[int] = []
	var center: Vector2 = _tower_center(state)
	var reach: int = effective_range_of(state)
	var blind: int = state.focus.min_range_cells
	var indexed: bool = combat_registry != null and combat_registry.use_index()
	var nearby: Array = combat_registry.nearby(center, WorldRange.radius_px(reach)) if indexed else _monster_cache.keys()
	for entity_id: int in nearby:
		if not _monster_cache.has(entity_id):
			continue
		var entry: Dictionary = _monster_cache[entity_id] as Dictionary
		var pos: Vector2 = _monster_position(entity_id)
		if not WorldRange.within(center, pos, reach):
			continue
		if blind > 0 and WorldRange.within(center, pos, blind):
			continue  # inside a siege tower's blind zone
		if can_target(state, entry, entity_id):
			result.append(entity_id)
	if prefers_flyers(state.foundation):
		var flyers: Array[int] = []
		for entity_id: int in result:
			if (_monster_cache[entity_id] as Dictionary).get("is_flying", false):
				flyers.append(entity_id)
		if not flyers.is_empty():
			return flyers  # anti-air: flyers first, ground only when none are in range
	return result


## True for an anti-air tower: its foundation pays a bonus (> x1) against the
## FLYING_TAG, so every targeting mode picks among flyers while any is in range.
## Example: TowerSystem.prefers_flyers(skyhook.foundation) -> true
static func prefers_flyers(foundation: FoundationComponent) -> bool:
	return foundation != null and (foundation.bonus_damage_vs_tags.get(FLYING_TAG, 1.0) as float) > 1.0


## Archetype counters (2026-11-02, enemy-variety pass), applied to every
## targeting mode through _candidates_in_range():
##   * BALLISTIC (lobbed), QUAKE, ROLL, SWALLOW, BROOD and WALL weapons cannot hit flying monsters; HOMING/BEAM/HUNT can.
##   * A stealthed monster is only targetable while the Hero is within its
##     reveal radius (MonsterManager.is_revealed, the same rule the sprite fade uses)
##     or inside a detection tower's circle (is_detected).
##   * In a night mission a monster in the dark can't be targeted (NightLights).
## `entity_id` (optional) lets the reveal rule use the monster's live position;
## without it the cached cell's centre is used.
func can_target(state: TowerMissionState, entry: Dictionary, entity_id: int = -1) -> bool:
	if entity_id >= 0 and combat_registry != null and not combat_registry.is_targetable(entity_id):
		return false
	if entry.get("is_flying", false) and state.weapon.projectile_type in GROUND_ONLY_TYPES:
		return false
	if entity_id >= 0 and monster_targetable_source.is_valid() 			and not monster_targetable_source.call(entity_id):
		return false  # burrowed underground
	if entity_id >= 0 and monster_in_dark_source.is_valid() and monster_in_dark_source.call(entity_id):
		return false  # night mission: no light on it
	if entry.get("stealthed", false):
		var pos: Vector2 = _monster_position(entity_id) if _monster_cache.has(entity_id) \
				else _grid.cell_to_world(entry["cell"] as Vector2i)
		return MonsterManager.is_revealed(pos, _hero_position(), entry.get("reveal_radius", 0) as int) \
				or is_detected(pos)
	return true


## Detection towers (backlog 2026-12-18): true when `world_pos` lies inside the
## detection circle (FocusComponent.detection_radius_cells, WorldRange) of any
## placed tower that isn't jammed. A stealthed monster there is visible to
## every tower. MonsterManager reads the same rule (stealth_detection_source)
## for the fade, so targeting and visuals always agree.
## Example: _tower_system.is_detected(monster.global_position) -> true
func is_detected(world_pos: Vector2) -> bool:
	for id: int in placed_towers:
		var state: TowerMissionState = placed_towers[id] as TowerMissionState
		if state.focus == null or state.focus.detection_radius_cells <= 0:
			continue
		if state.sabotaged_remaining > 0.0:
			continue
		if WorldRange.within(world_pos, _tower_center(state), state.focus.detection_radius_cells):
			return true
	return false


func _on_hero_position_changed(grid_position: Vector2i) -> void:
	_hero_cell = grid_position


func _on_hero_died() -> void:
	_hero_cell = Vector2i(-1, -1)


func _find_target(state: TowerMissionState) -> int:
	var doomed: int = _find_finishable_target(state)
	if doomed != -1:
		return doomed
	if _rays.has(state.tower_id) and _still_reaches(state, _rays[state.tower_id].target_id):
		return _rays[state.tower_id].target_id  # a ray stays where it is
	return _target_for_mode(state, state.focus.targeting_mode)


## Query a mode without changing the tower's selected focus.
func _target_for_mode(state: TowerMissionState, mode: String) -> int:
	match mode:
		"LOWEST_HP":
			return _find_lowest_hp_target(state)
		"HIGHEST_HP":
			return _find_highest_hp_target(state)
		"SPAWN_ORDER":
			return _find_spawn_order_target(state)
		"SCATTER":
			return _find_scatter_target(state)
		"FURTHEST_FROM_GOAL":
			return _find_furthest_from_goal_target(state)
		"CLOSEST_TO_TOWER":
			return _find_closest_to_tower_target(state)
		_:  # CLOSEST_TO_GOAL, and the documented default for any other/empty value
			return _find_closest_to_goal_target(state)


## The weakest monster in range an executioner's next hit would finish, or -1
## (also for every tower without WeaponComponent.finish_below).
func _find_finishable_target(state: TowerMissionState) -> int:
	if state.weapon.finish_below <= 0.0 or not monster_health_source.is_valid():
		return -1
	var best_id: int = -1
	var best_share: float = state.weapon.finish_below
	for entity_id: int in _candidates_in_range(state):
		var share: float = monster_health_source.call(entity_id)
		if share <= best_share and not (_monster_cache[entity_id] as Dictionary).get("is_boss", false):
			best_share = share
			best_id = entity_id
	return best_id


## The health share at or below which a hit of this tower kills (0 = never).
## MonsterManager reads it as finish_below_source.
## Example: tower_system.finish_below(axe_id) -> 0.2
func finish_below(tower_id: int) -> float:
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	return state.weapon.finish_below if state != null else 0.0


## Homing projectiles may request a mode different from the current focus.
func _get_best_target(tower_id: int, targeting_mode: String) -> int:
	if not placed_towers.has(tower_id):
		return -1
	return _target_for_mode(placed_towers[tower_id] as TowerMissionState, targeting_mode)

# ---------------------------------------------------------------------------
# ProjectileManager-facing accessors (ADR-0019 fix, 2026-08-24)
# ---------------------------------------------------------------------------
#
# ProjectileManager is TowerSystem's own owned child (not a cross-system
# reference, per ADR-0019's Ownership section) -- these are the read-only
# accessors it needs into TowerSystem's private state (_monster_cache,
# _grid, placed_towers) rather than reaching into those fields directly,
# keeping the actual private state genuinely private to this file.

## Returns the monster's live world position if still cached, or null if it
## has died/breached since the projectile tracking it last checked. HOMING
## in-flight tracking reads this every frame for its currently-tracked target.
func get_cached_monster_world_position(entity_id: int) -> Variant:
	if not _monster_cache.has(entity_id):
		return null
	return _monster_position(entity_id)


## HOMING re-acquisition (tower.md Rule 19): delegates to _get_best_target(),
## bounded by the firing tower's own range/cone via its own placed position
## and Focus component -- never a global search, matching Rule 19's own
## "the projectile does not extend its search area" edge case. Uses the
## tower's own configured targeting_mode (Rule 19 doesn't specify a
## different mode for re-acquisition than normal targeting).
func reacquire_target(tower_id: int) -> int:
	if not placed_towers.has(tower_id):
		return -1
	var state: TowerMissionState = placed_towers[tower_id] as TowerMissionState
	return _get_best_target(tower_id, state.focus.targeting_mode)


## Thin delegation to _grid.world_to_cell() -- ProjectileManager needs this
## once, at arrival, to resolve the cell splash damage should originate from.
func world_to_cell(world_position: Vector2) -> Vector2i:
	return _grid.world_to_cell(world_position)


## ADR-0019 fix — called by ProjectileManager exactly once per pooled
## projectile, at real flight arrival (never at fire time). Re-resolves
## is_armored fresh from _monster_cache rather than trusting fire-time data,
## which could be up to base_flight_time_sec stale by now. damage/effect_
## type/effect_value/effect_duration/armor_penetration/is_crit were already
## resolved at fire time (tower.md: the logical arrival event only changes
## WHEN tower_attacked fires, never how the damage number itself was
## computed) and travel through unchanged in damage_payload.
##
## If target_entity_id is no longer cached (died/breached during flight and,
## for HOMING, ProjectileManager's own re-acquisition already exhausted its
## options before reaching here), this is the "target position empty on
## arrival" case tower.md's Requirements describe: no primary tower_attacked
## fires, but an AoE-tagged BALLISTIC weapon still detonates against the
## empty arrival cell (passing primary_id=-1, an id no real entity can ever
## match, to _apply_splash_damage() so nothing gets excluded from the blast).
##
## `arrival_world` (optional): the projectile's true landing point, the blast
## centre for an empty-target detonation; defaults to arrival_cell's centre.
func on_projectile_arrived(tower_id: int, target_entity_id: int, arrival_cell: Vector2i,
		damage_payload: Dictionary, arrival_world: Vector2 = Vector2.INF) -> void:
	if not placed_towers.has(tower_id):
		return  # tower sold/destroyed mid-flight
	var state: TowerMissionState = placed_towers[tower_id] as TowerMissionState
	var damage: float = damage_payload["damage"] as float
	var is_siege: bool = damage_payload["is_siege"] as bool
	var effect_type: String = damage_payload["effect_type"] as String
	var effect_value: float = damage_payload["effect_value"] as float
	var effect_duration: float = damage_payload["effect_duration"] as float
	var armor_penetration: float = damage_payload["armor_penetration"] as float
	var is_crit: bool = damage_payload["is_crit"] as bool
	var aoe_radius_cells: int = damage_payload["aoe_radius_cells"] as int
	# design/gdd/tower.md line 80 / Formula 1c: "aoe_radius_cells: BALLISTIC
	# only." Live-caught 2026-08-26 (gdUnit4 full regression sweep,
	# test_splash_disabled_for_non_ballistic_weapon): this method previously
	# gated splash on aoe_radius_cells > 0 alone, with no projectile_type
	# check at all — a real regression introduced when ADR-0019 moved splash
	# resolution from fire-time (where a type gate presumably existed) to
	# this arrival-time method (where it did not). WeaponComponent.validate()
	# also does not enforce this pairing (only range-checks aoe_radius_cells
	# itself), so nothing anywhere defended against a HOMING weapon with
	# aoe_radius_cells > 0 actually splashing.
	var splash_eligible: bool = aoe_radius_cells > 0 and state.weapon.projectile_type == "BALLISTIC"

	if _monster_cache.has(target_entity_id):
		var entry: Dictionary = _monster_cache[target_entity_id] as Dictionary
		var is_armored: bool = entry["is_armored"] as bool
		if state.weapon.spore_burst > 0.0:
			_spored[target_entity_id] = tower_id
		GEventBus.tower_attacked.emit.call_deferred(tower_id, target_entity_id, damage, is_siege, is_armored,
				effect_type, effect_value, effect_duration, armor_penetration, is_crit)
		if splash_eligible:
			_apply_splash_damage(state, target_entity_id, _monster_position(target_entity_id), damage, is_siege, is_crit)
		_apply_chain(state, target_entity_id, damage, is_siege, is_crit)
	elif splash_eligible:
		var blast: Vector2 = arrival_world if arrival_world != Vector2.INF else _grid.cell_to_world(arrival_cell)
		_apply_splash_damage(state, -1, blast, damage, is_siege, is_crit)

# ---------------------------------------------------------------------------
# Boss damage receiver
# ---------------------------------------------------------------------------

func _on_boss_tower_attack_attempted(_boss_entity_id: int, target_tower_id: int,
		base_damage: float, _wave_id: int) -> void:
	damage_tower(target_tower_id, base_damage)


## Takes `amount` HP off a placed tower. At 0 HP the tower is removed and
## tower_destroyed fires; otherwise tower_damaged. HP refills at wave end.
## Returns true when this hit destroyed it (false for unknown ids too).
## Example: `damage_tower(tower_id, 25.0)`
func damage_tower(tower_id: int, amount: float) -> bool:
	if not placed_towers.has(tower_id) or amount <= 0.0:
		return false
	var state: TowerMissionState = placed_towers[tower_id] as TowerMissionState
	state.current_hp -= amount
	state.damaged = true
	if state.current_hp <= 0.0:
		state.current_hp = 0.0
		_grid.remove_tower(tower_id)
		placed_towers.erase(tower_id)
		var cells: Array[Vector2i] = _get_footprint_cells(state.grid_position, state.foundation.footprint)
		GEventBus.tower_destroyed.emit(tower_id, state.grid_position,
				String(state.foundation.archetype), cells, state.power.constellation_eligibility_tag)
		return true
	GEventBus.tower_damaged.emit(tower_id, amount, state.current_hp, state.max_hp)
	return false


## Gives a damaged tower back `share` of its max HP, up to full, and emits
## tower_repaired. Returns the HP restored (0 for unknown or whole towers).
## Example: `repair_tower(tower_id, 0.06)`
func repair_tower(tower_id: int, share: float, jam_cut: float = 0.0) -> float:
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	if state != null and state.sabotaged_remaining > 0.0 and jam_cut > 0.0:
		state.sabotaged_remaining = maxf(0.0, state.sabotaged_remaining - jam_cut)
		GEventBus.tower_jam_shortened.emit(tower_id, state.sabotaged_remaining)
	if state == null or share <= 0.0 or state.current_hp >= state.max_hp:
		return 0.0
	var before: float = state.current_hp
	state.current_hp = minf(before + state.max_hp * share, state.max_hp)
	GEventBus.tower_repaired.emit(tower_id, state.current_hp - before, state.current_hp, state.max_hp)
	return state.current_hp - before


## True when `tower_id` is standing, damaged or jammed, and within `range_cells` of `source`.
func is_repairable_from(tower_id: int, source: Vector2, range_cells: float) -> bool:
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	return state != null and (state.current_hp < state.max_hp or state.sabotaged_remaining > 0.0) \
			and WorldRange.within(source, _tower_center(state), range_cells)


## The damaged or jammed tower nearest to `source` within `range_cells`, or -1.
## Example: `nearest_damaged_tower(hero.global_position, 1.0)`
func nearest_damaged_tower(source: Vector2, range_cells: float) -> int:
	var best_id: int = -1
	var best_dist: float = INF
	for id: int in placed_towers:
		if not is_repairable_from(id, source, range_cells):
			continue
		var dist: float = source.distance_squared_to(get_tower_position(id))
		if dist < best_dist:
			best_dist = dist
			best_id = id
	return best_id


## World centre of a placed tower, Vector2.INF for an unknown id.
func get_tower_position(tower_id: int) -> Vector2:
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	return Vector2.INF if state == null else _tower_center(state)

# ---------------------------------------------------------------------------
# Monster cache (TR-tower-003: no direct MonsterEntity refs)
# ---------------------------------------------------------------------------

## Synchronous subscription (Tower GDD Rule 14a: must receive before tower_attacked).
##
## Real pre-existing bugs found and fixed here (Tower Stats System Phase 1,
## player-requested 2026-08-16): this used to hardcode "is_armored": false
## unconditionally — MonsterSpawnedEvent's payload never carried archetype/
## tag info (ADR-0001 Rule 3 caps event payloads at 5 fields; this one only
## has entity_id/monster_id/wave_index/grid_position/hp_max), so the
## armored-monster 50% damage mitigation in damage_status.gd has never
## actually fired in real gameplay — every monster was silently treated as
## unarmored regardless of its real archetype_tag. Separately,
## FoundationComponent.tier_boss_dps_multiplier (validated to 2.0 at tower
## tier 4, documented in tower.md's own DPS-ceiling formula as "the boss
## variant") was never actually multiplied into any damage computation
## anywhere in this file — dead data, same bug class as is_armored. Both
## fixed by looking up the real MonsterResource via the payload's
## monster_id (the same GameDataRegistry-lookup-by-id pattern used
## everywhere else in this codebase for resolving static content), which
## also gives elemental_resistances a real source now.
func _on_monster_spawned(payload: MonsterSpawnedEvent) -> void:
	var resource: MonsterResource = GGameDataRegistry.get_monster_resource(payload.monster_id)
	var is_armored: bool = resource != null and resource.archetype_tag == &"armored"
	var elemental_resistances: Dictionary = resource.elemental_resistances if resource != null else {}
	_monster_cache[payload.entity_id] = {
		"cell": payload.grid_position,
		"hp": payload.hp_max,
		"is_armored": is_armored,
		"archetype_tag": resource.archetype_tag if resource != null else &"",
		"elemental_resistances": elemental_resistances,
		"is_boss": resource != null and resource.tier == 2,
		"path_step_index": 0,
		"is_flying": resource != null and resource.is_flying(),
		"stealthed": resource != null and resource.stealthed,
		"reveal_radius": resource.stealth_reveal_radius_cells if resource != null else 0,
	}


## Keep the cell for area effects and progress for event-only consumers.
## Missions use the registry for continuous route distance and current HP.
func _on_monster_cell_entered(entity_id: int, grid_cell: Vector2i, path_step_index: int) -> void:
	if _monster_cache.has(entity_id):
		var entry: Dictionary = _monster_cache[entity_id] as Dictionary
		entry["cell"] = grid_cell
		entry["path_step_index"] = path_step_index


func _on_monster_died(payload: MonsterDiedEvent) -> void:
	_monster_cache.erase(payload.entity_id)
	_credit_kill(payload.killer_tower_id)
	if payload.kill_source != "wave_end" and _spored.has(payload.entity_id):
		_sprout(payload.entity_id, payload.world_position)
	# The wave's last kill can end the wave before this runs: no spirit from it.
	if payload.kill_source != "wave_end" and _current_phase == Phase.WAVE_ACTIVE:
		_gather_spirit(payload.world_position)


## ADR-0033: MonsterManager emits one batch instead of N monster_died on
## heavy frames. Same handling per entry (cache erase was previously missed
## here, leaving batched corpses targetable until wave_completed).
func _on_monsters_died_batch(payloads: Array[MonsterDiedEvent]) -> void:
	for payload: MonsterDiedEvent in payloads:
		_on_monster_died(payload)


## Monster System dropped every monster without per-entity deaths (launch /
## Retry): forget them all so no tower keeps firing at a ghost id.
func _on_monsters_cleared() -> void:
	_monster_cache.clear()
	_spored.clear()


## Tower veterancy damage multiplier for `rank` (1.0 at rank 0).
static func veterancy_multiplier(rank: int) -> float:
	return 1.0 + VETERANCY_DAMAGE_PER_RANK * float(rank)


## Tower veterancy attack speed multiplier for `rank` (1.0 at rank 0).
static func veterancy_attack_speed_multiplier(rank: int) -> float:
	return 1.0 + VETERANCY_ATTACK_SPEED_PER_RANK * float(rank)


## Kills needed for the next veterancy rank after `kills`, or -1 at rank 3.
## Example: veterancy_next_threshold(7) == 15
static func veterancy_next_threshold(kills: int) -> int:
	for threshold: int in VETERANCY_KILL_THRESHOLDS:
		if kills < threshold:
			return threshold
	return -1


## Kills credited to `tower_id` this mission (0 for an unknown tower).
func get_kills(tower_id: int) -> int:
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	return state.kills if state != null else 0


## Veterancy rank (0-3) of `tower_id` (0 for an unknown tower).
func get_rank(tower_id: int) -> int:
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	return state.rank if state != null else 0


## Rank reached with `kills` credited kills (0-3).
static func veterancy_rank_for_kills(kills: int) -> int:
	var rank: int = 0
	for threshold: int in VETERANCY_KILL_THRESHOLDS:
		if kills >= threshold:
			rank += 1
	return rank


## Credits one kill to `tower_id` (ignored for -1 or a tower no longer
## placed) and emits tower_ranked_up when the kill crosses a threshold.
func _credit_kill(tower_id: int) -> void:
	var state: TowerMissionState = placed_towers.get(tower_id) as TowerMissionState
	if state == null:
		return
	state.kills += 1
	var new_rank: int = veterancy_rank_for_kills(state.kills)
	if new_rank > state.rank:
		state.rank = new_rank
		GEventBus.tower_ranked_up.emit(tower_id, new_rank)


## tower.md Edge Cases (Targeting): monster_died is not fired for monsters
## that breach the GOAL (exited the grid) — without this subscription,
## SPAWN_ORDER and other targeting modes could reference an entity no
## longer on the grid until wave_completed eventually clears the cache.
func _on_monster_breached(entity_id: int, _monster_id: StringName, _tier: int) -> void:
	_monster_cache.erase(entity_id)
	_spored.erase(entity_id)


## tower.md Rule 15 (SCATTER): scatter_index/last_scatter_target_id reset to
## defaults at the start of every wave, for every currently-placed tower.
## tower.md Rule 23: the 5 TowerWaveSummary counters reset the same way, same
## trigger -- "Counters... are accumulated during WAVE_ACTIVE and reset at the
## start of each new wave on wave_started."
func _on_wave_started(_wave_number: int, _total_waves: int, _wave_difficulty: float) -> void:
	_undo_ids.clear()
	_emit_undo_changed()
	for id: int in placed_towers:
		var state: TowerMissionState = placed_towers[id] as TowerMissionState
		state.scatter_index = 0
		state.wall = null
		state.wall_rest = 0.0
		state.last_scatter_target_id = -1
		state.shots_fired = 0
		state.damage_dealt = 0.0
		state.idle_ticks = 0
		state.aura_applications_this_wave = 0
		state.scatter_target_cycle = {}


## tower.md Rule 23 (TD-tower-010, docs/tech-debt-register.md -- found and
## fixed 2026-09-05): Tower HP previously never reset between waves at all --
## no wave_completed subscription existed anywhere in this file, so
## current_hp was only ever set once, at placement. A tower that survived a
## wave damaged carried that damage permanently into every subsequent wave,
## directly contradicting this rule's own text ("a tower that survives a
## wave at 1 HP begins the next wave at full HP"). Also the direct cause of
## `tower_wave_summary` never being emitted -- the GDD bundles both in the
## same rule ("after HP resets, the Tower System emits tower_wave_summary
## once per active tower"). Fixed together: reset HP to max, then emit the
## summary reading the counters _on_wave_started() resets at the top of the
## NEXT wave (so this wave's own totals are still intact when read here).
func _on_wave_completed(_wave_number: int, _enemies_remaining: int, _was_boss_breached: bool) -> void:
	for id: int in placed_towers:
		var state: TowerMissionState = placed_towers[id] as TowerMissionState
		state.current_hp = state.max_hp
		if state.spirits > 0:
			state.spirits = 0
			GEventBus.tower_spirits_changed.emit(id, 0, Vector2.INF)
		state.sabotaged_remaining = 0.0
		state.overcharge_remaining = 0.0
		state.rally_haste_remaining = 0.0
		state.rally_damage_remaining = 0.0
		state.chill_remaining = 0.0
		state.overcharge_cooldown = 0.0
		var summary := TowerWaveSummary.new()
		summary.tower_id = id
		summary.max_hp = state.max_hp
		summary.shots_fired = state.shots_fired
		summary.damage_dealt = state.damage_dealt
		summary.idle_ticks = state.idle_ticks
		summary.aura_applications_this_wave = state.aura_applications_this_wave
		summary.scatter_target_cycle = state.scatter_target_cycle.duplicate()
		GEventBus.tower_wave_summary.emit(summary)

# ---------------------------------------------------------------------------
# Phase and resource tracking
# ---------------------------------------------------------------------------

func _on_mission_phase_changed(_previous_phase: String, new_phase: String,
		_timestamp: float) -> void:
	match new_phase:
		"SCOUT":            _current_phase = Phase.SCOUT
		"INTERMISSION":     _current_phase = Phase.INTERMISSION
		"WAVE_ACTIVE":      _current_phase = Phase.WAVE_ACTIVE
		"MISSION_COMPLETE": _current_phase = Phase.MISSION_COMPLETE
		"DEFEAT":           _current_phase = Phase.DEFEAT
		_:                  _current_phase = Phase.UNKNOWN


## A fresh grid (a launch, or Retry after a DEFEAT inside the same
## MissionScene) has no towers on it, so the previous attempt's towers go too.
## Each one is announced with tower_removed (no refund), so every system that
## tracks towers (Hero affinity, Constellation, Mastery, the scene's visuals)
## drops it the same way it drops a sold tower. Before 2026-12-04 the old
## towers stayed here and kept firing on the retried map.
func _on_grid_initialized(_cols: int, _rows: int, _cell_size: float) -> void:
	clear_all_towers()


## Removes every placed tower without a refund and emits tower_removed for
## each. Does not touch the Grid: call it when the Grid is already reset.
func clear_all_towers() -> void:
	_undo_ids.clear()
	var ids: Array = placed_towers.keys()
	for id: int in ids:
		var state: TowerMissionState = placed_towers[id] as TowerMissionState
		placed_towers.erase(id)
		GEventBus.tower_removed.emit(id, state.grid_position,
				String(state.foundation.archetype), state.power.constellation_eligibility_tag)
	_emit_undo_changed()


func _on_tower_sell_requested(tower_id: int) -> void:
	sell_tower(tower_id)

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _get_footprint_cells(top_left: Vector2i, size: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for col: int in range(size.x):
		for row: int in range(size.y):
			cells.append(top_left + Vector2i(col, row))
	return cells
