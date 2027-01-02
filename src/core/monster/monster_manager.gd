class_name MonsterManager
extends Node

## Scene-instanced manager for all active monster entities.
##
## GDD source: design/gdd/monster.md
## ADR-0006: centralized _physics_process (amended 2026-08-13 — 5th pass added;
## amended 2026-08-20 — Epic 15 Story 004 visual-companion sync pass added):
##   Pass 1  — damage drain       (sets DEAD before Pass 3 checks breach)
##   Pass 1b — status effects     (burn/poison DoT ticks + slow duration decay —
##                                 ADR-0006 amendment; see damage-status.md
##                                 Rule I.3's exception note)
##   Pass 2  — BOSS logic         (scan throttle, telegraph countdown, cooldown)
##   Pass 3  — movement           (advance ACTIVE entities via effective speed —
##                                 scaled_speed x active slow multipliers;
##                                 detect breach; filter list)
##   Pass 3c — visual presentation sync  (2D sprite animation, status pips and
##                                     wind-up telegraphs, inside THIS
##                                     centralized pass, never a new per-node
##                                     _physics_process() override on
##                                     MonsterInstance/MonsterEntity; see
##                                     _pass3c_visual_sync())
##   Pass 4  — death & absorbed flush  (ADR-0033: monster_died or one monsters_died_batch
##                                      depending on frame death count; then monster_hp_absorbed)
##
## MonsterManager is NOT an Autoload. It lives in the mission scene.
## Dependencies are injected by _ready() from Autoloads and overrideable in tests.

# ---------------------------------------------------------------------------
# Tuning constants (match GDD Tuning Knobs section)
# ---------------------------------------------------------------------------

## World units. Float-error tolerance only: was 4.0, which snapped the monster up
## to 4 px forward at every cell centre (a visible hitch once movement went
## free-flow, ADR-0006 amendment 2026-11-04).
const PATH_ARRIVAL_THRESHOLD := 0.05
const MAX_ACTIVE_MONSTERS := 150
const BOSS_SCAN_INTERVAL_FRAMES := 6
## Shortest wind-up of a boss's blow at a tower. Shipped bosses use their
## hero_attack_windup_seconds (0.8-1.1 s), the time the red marking shows.
const BOSS_ATTACK_PREPARE_MIN_SECONDS: float = 4.0 / 60.0
## Hero-damage spec §4.2: boss_locked_target_id sentinel meaning "the Hero" (tower ids are >= 0).
const HERO_TARGET_ID := -2
const HP_WAVE_GROWTH_RATE := 0.15
const HP_DIFFICULTY_GROWTH_RATE := 0.35
const SPEED_WAVE_GROWTH_RATE := 0.06
const CELL_SIZE := 64.0                    ## world units per grid cell
const DEATH_BATCH_THRESHOLD := 20          ## ADR-0033 / event-bus.md Formula 2's F_per_frame > 20

## Free-flow movement (ADR-0006 amendment 2026-11-04): turns are rounded inside
## the corner cell, starting this many cells before the corner. Capped at 0.5
## (half a step) so the rounding zones of two consecutive corners never overlap.
@export_range(0.0, 0.5) var corner_radius_cells: float = 0.5
## Free-flow movement: widest sideways spread from the route centre line, in
## cells. Applied capped at corner_radius_cells * LANE_SPREAD_CORNER_RATIO: the
## rounded corner's tightest radius is corner_radius / sqrt(2), and an inner-side
## offset at or past it would make the monster loop. 0.25 keeps bodies inside
## the path cells on straights and in corners.
@export_range(0.0, 0.35) var lane_spread_cells: float = 0.25
const LANE_SPREAD_CORNER_RATIO := 0.7
## Golden-ratio step: consecutive entity ids land far apart across the lane.
const LANE_OFFSET_STEP := 0.6180339887

## damage-status.md Formula D5: tick interval for burn/poison DoT ticks.
const STATUS_TICK_INTERVAL := 1.0          ## seconds
## Equipment-set-effects spec §3.6: MonsterManager is a mission-scene child (not
## an autoload), so SetEffectController finds it via this group.
const GROUP_NAME: StringName = &"monster_manager"
## damage-status.md Rule I.3: the effect_type values Monster System
## recognizes as a DoT. Anything else is silently ignored by the DoT path
## (may still be a recognized slow — see RECOGNIZED_SLOW_EFFECTS). "bleed"
## added by Tower Stats System Phase 1 (player-requested 2026-08-16) —
## reuses this DoT machinery verbatim, no other code change; it is
## authored as a physical effect (no elemental identity of its own), but
## note this DoT tick path does not currently read elemental resistance at
## all (burn/poison don't either) — "bleed is unresisted while poison
## isn't" is not yet a real distinction, see design/gdd/damage-status.md's
## Phase 1 addendum.
const RECOGNIZED_DOT_EFFECTS: Array[String] = ["burn", "poison", "bleed"]

## Bleed/haemorrhage spec (2026-10-06, damage-status.md amendment): bleed is
## the one DoT that stacks in intensity -- one instance per monster, up to
## this many stacks, each stack adding the same per-stack tick damage.
const BLEED_MAX_STACKS: int = 5
## Haemorrhage rupture: when a haemorrhage hit leaves a monster at
## BLEED_MAX_STACKS, the bleed's remaining damage x this lands instantly and
## the bleed ends.
const HAEMORRHAGE_RUPTURE_MULTIPLIER: float = 1.5
## Skill secondary effects spec (2026-10-07): bosses take this fraction of a
## stun's duration and ignore knockback entirely.
const BOSS_STUN_DURATION_SCALE: float = 0.5
## Charger (2026-12-16): speed multiplier while it plants its feet and winds
## up before a burst (MonsterResource.dash_windup_seconds).
const CHARGE_WINDUP_SPEED_MULT: float = 0.15
## Hero skill secondary_effect values that apply bleed (HeroSkillEffectResource).
const SKILL_BLEED_EFFECT: String = "dot_bleed"
const SKILL_HAEMORRHAGE_EFFECT: String = "dot_haemorrhage"
## damage-status.md Formula D6: the only effect_type value Monster System
## recognizes as a slow. Kept as an array (not a single constant) for the
## same extensibility reason RECOGNIZED_DOT_EFFECTS is one.
const RECOGNIZED_SLOW_EFFECTS: Array[String] = ["slow"]
## damage-status.md Formula D6: minimum speed_multiplier a single
## ActiveSlowEffect instance may have, regardless of how large effect_value
## is. Prevents one extreme content value from freezing a monster in place
## entirely (0 speed is a stuck-forever state, not a strong slow).
const SPEED_MULTIPLIER_FLOOR := 0.05
## World units a split child is offset from its parent's death point.
const SPLIT_SPREAD_PX := 18.0
## Name tags are checked for overlap this often; they may touch by this much.
const TAG_CHECK_SECONDS := 0.1
const TAG_ROOM_PX := 2.0
## Phase 2 adds start this far out instead, clear of the boss's big body.
const SUMMON_SPREAD_PX := 32.0

const MONSTER_INSTANCE_SCENE: PackedScene = preload("res://src/core/monster/MonsterInstance.tscn")

# ---------------------------------------------------------------------------
# Public state (readable by other systems; do not write externally)
# ---------------------------------------------------------------------------

var active_monsters: Array[MonsterEntity] = []
var spawning_entities: Array[MonsterEntity] = []

# ---------------------------------------------------------------------------
# Internal state
# ---------------------------------------------------------------------------

## Pre-allocated swap buffer for Pass 3 filter — avoids 60 heap allocations/sec.
var _active_monsters_next: Array[MonsterEntity] = []

var _pending_damage: Array[MonsterDamageTaken] = []
var _pending_absorbed: Dictionary[int, float] = {}
var _pending_deaths: Array[MonsterDiedEvent] = []   ## ADR-0033 — frame-scoped, flushed each frame in Pass 4
## Splitter deaths queued this frame (2026-11-02). Children spawn at the start of
## Pass 4, BEFORE the parent's monster_died flush, so WaveManager's alive count
## never reaches 0 between a splitter dying and its brood appearing.
var _pending_splits: Array[Dictionary] = []
## Necromancer (2026-12-16): bodies of recently killed monsters a necromancer
## can raise. Each is a _queue_split-style snapshot plus "max_hp" and
## "died_at" (on _corpse_clock). Cleared at every wave start and launch.
var _corpses: Array[Dictionary] = []
var _corpse_clock: float = 0.0
## Difficulty tier of the current mission, for split children's HP scaling.
var _current_difficulty_tier: int = 1
const RULES = preload("res://src/core/combat_rules.tres")
const CombatRegistry = preload("res://src/core/monster/combat_registry.gd")
var _entity_lookup: Dictionary[int, MonsterEntity] = {}
## Share the existing index across all readers, including after a wave reset.
const MonsterTactics = preload("res://src/core/monster/monster_tactics.gd")
var combat_registry: CombatRegistry = CombatRegistry.new(_entity_lookup, remaining_path_distance)
var _entity_id_counter: int = 0
var _current_wave_index: int = -1
## Endless mode's extra HP factor (MonsterSpawnRequest.hp_mult) of the running
## wave; kept so summons and ambushers grow with it too.
var _wave_hp_mult: float = 1.0
## Run rules (RunTwists) of this launch: the daily's twists or the map's Hard
## and Nightmare rules, plus a dare's rule for its wave. All neutral on Normal.
var _launch_modifiers: PackedStringArray = []
var _twist_hp_mult: float = 1.0
var _twist_speed_mult: float = 1.0
var _twist_regen: float = 0.0
var _twist_affix_chance: float = 0.0
## The accepted dare while its rule is on; its colour marks portals and monsters.
var _dare: StringName = &""
var _rule_rush: float = 0.0
var _rule_rush_below: float = 0.0
var _rule_rise_chance: float = 0.0
var _rule_rise_hp: float = 0.0
var _rule_ward_chance: float = 0.0
var _rule_bond_heal: float = 0.0
var _rule_bond_cells: float = 0.0
var _is_wave_active: bool = false
var _tag_check_in: float = 0.0
## Hero-damage spec §4.2: the Hero's last known grid cell (from hero_position_changed) and
## whether it can be targeted. The cell is deliberately NOT cleared on wave/mission reset:
## Hero emits only when its cell changes, so clearing it would leave it unrefreshed.
var _hero_cell: Vector2i = Vector2i(-1, -1)
var _hero_alive: bool = false
## Gridless ranges (option C, 2026-11-04): returns the Hero's live world
## position (Vector2.INF when unknown). Injected by MissionScene; when unset,
## the Hero is measured from the centre of its cached cell.
var hero_position_source: Callable = Callable()
## Dodge roll (2026-12-23): () -> bool, true while blows pass through the Hero
## (Hero.is_invulnerable). Unset = never.
var hero_invulnerable_source: Callable = Callable()
## Detection towers (backlog 2026-12-18): `func(world_pos: Vector2) -> bool`,
## true when a detection tower reveals that spot (TowerSystem.is_detected).
## Unset = only the Hero reveals stealthed monsters.
var stealth_detection_source: Callable = Callable()
## Boss towers (2026-12-27): finish_below_source(tower_id) -> float, the health
## share at or below which that tower's hit kills (TowerSystem.finish_below).
var finish_below_source: Callable = Callable()
## Shadows a Duskbinder has tied together (bind_shadows).
var _bonds: Array[ShadowBond] = []
## Walls standing across the road (raise_wall).
var _walls: Array[RoadWall] = []
## Two-gate missions (TwoGates.choose_gate): func(leader: bool) -> Vector2i, the
## gate a fresh wave spawn goes for, or TwoGates.NO_GATE for the nearest. Optional.
var gate_source: Callable = Callable()
## Saboteurs (2026-12-07): func(source: Vector2, range_cells: float,
## duration: float) -> int jams the nearest free tower in reach and returns
## its id, or -1 when none is. Injected by MissionScene
## (TowerSystem.sabotage_nearest_tower); unset = saboteurs never throw.
var tower_sabotage_sink: Callable = Callable()
var tower_threat_source: Callable = Callable()
var tower_element_source: Callable = Callable()
## Seconds a saboteur waits before looking again when no tower was in reach.
const SABOTAGE_RETRY_SECONDS: float = 0.5
## Siege (2026-12-18): Callable(tower_id: int, damage: float, source: Vector2)
## -> bool slams the marked tower; false when it is already gone
## (TowerSystem.siege_tower). Unset = siege breakers never slam.
## Example: `manager.tower_siege_sink = tower_system.siege_tower`
var tower_siege_sink: Callable = Callable()
## Boss Wrath (2026-12-23, GDD monster.md rule 18b): Callable(source: Vector2,
## range_cells: float, damage_fraction: float, jam_seconds: float) -> int
## smashes the nearest tower in reach and knocks out the others, returning how
## many it caught (TowerSystem.smash_towers). Unset = bosses have no Wrath.
## Example: `manager.tower_smash_sink = tower_system.smash_towers`
var tower_smash_sink: Callable = Callable()
## A boss's one Wrath starts at this share of its max HP, once a tower is in reach.
const WRATH_HP_FRACTION: float = 0.25
## Seconds it stands still winding up: the player's window to break it.
const WRATH_SECONDS: float = 3.0
const WRATH_RANGE_CELLS: float = 2.5
## Share of the boss's max HP the player must take off to break the Wrath.
const WRATH_BREAK_FRACTION: float = 0.1
## The nearest tower loses this share of its max HP; the others in reach stop firing.
const WRATH_TOWER_DAMAGE_FRACTION: float = 0.6
const WRATH_JAM_SECONDS: float = 4.0
## A Hero inside the circle takes this many times the boss's normal blow.
const WRATH_HERO_DAMAGE_MULT: float = 1.5
## A broken Wrath staggers the boss: held still this long, taking extra damage.
const WRATH_STAGGER_SECONDS: float = 2.5
const WRATH_STAGGER_VULNERABILITY: float = 0.25
## Seconds a siege breaker stands still winding up a slam, while the marking
## under its target fills (before 2026-12-23 it stood still after the slam).
const SIEGE_HOLD_SECONDS: float = 0.8
## Seconds a siege breaker waits before looking again when no tower was in reach.
const SIEGE_RETRY_SECONDS: float = 0.25
## Curler (2026-12-20): seconds for the recent-damage bucket to drain a full
## trigger's worth, so the trigger means "this share of max HP in ~1.5 s".
const CURL_WINDOW_SECONDS: float = 1.5
## Blinker: a pinned (slowed, stunned or blocked) blink tries again this soon.
const BLINK_RETRY_SECONDS: float = 0.5
## Flying carrier (2026-12-18): it only drops while a lane cell is within this
## many cells (WorldRange, about one cell) of it; otherwise it looks again after
## CARRY_RETRY_SECONDS. Dropped monsters fall in from CARRY_DROP_HEIGHT_PX.
const CARRY_DROP_REACH_CELLS: float = 0.5
const CARRY_RETRY_SECONDS: float = 0.25
const CARRY_DROP_HEIGHT_PX: float = 46.0
## Thieves (2026-12-16): resources_changed sources for the gold a thief grabs
## at the gate and the gold handed back when it is killed carrying it.
const THIEF_STOLE_SOURCE: StringName = &"thief_stole"
const THIEF_RECOVERED_SOURCE: StringName = &"thief_recovered"

## Mission scenery (ADR-0045 creatures): monsters with a 3D model render in it.
## null (no scenery, or the flat 2D grid view) keeps every monster 2D. Set by
## MissionScene; applies to monsters spawned afterwards.
var scenery: Hd2dScenery = null
## Wave start (2026-12-07): one SpawnPortal per spawn cell, created on the first
## wave_started. Opens with each wave, flares as each monster steps out, closes
## on wave_completed.
var _portals: Dictionary[Vector2i, SpawnPortal] = {}
## ADR-0036: F2's unclamped running multiplicative product across all
## equipped tarot_speed_scalar_mult cards -- reset to 1.0 on every mission's
## (and retry's) wave 1, since MonsterManager is a static MissionScene child,
## never destroyed/recreated between attempts.
var _tarot_speed_scalar_raw: float = 1.0
## F4's clamped output ([0.50, 2.00]) -- what monster_speed_scaling actually reads.
var _tarot_speed_scalar: float = 1.0

## Dependency injection — set from Autoloads in _ready(), overrideable in tests.
## Untyped so RefCounted stubs can be injected in unit tests (autoloads are Nodes in production).
var _grid = null
var _pathfinding = null

## Resource lookup. Populated from GGameDataRegistry in production (_ready(),
## S5-01) if empty at that point. Tests that add_child() this node before
## injecting data will see it briefly self-populate from the real registry;
## reset _resource_table to {} after add_child() if the test needs a clean,
## disk-independent table (see tests/unit/monster/monster_spawn_test.gd's
## before_test() for the established convention).
var _resource_table: Dictionary = {}     # StringName -> MonsterResource

# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

func _ready() -> void:
	add_to_group(GROUP_NAME)
	affix_rng.randomize()
	golden_rng.randomize()
	_grid = GGrid
	_pathfinding = GPathfindingSystem
	if _resource_table.is_empty():
		_resource_table = GGameDataRegistry.get_all_monster_resources()
	GEventBus.monster_spawn_requested.connect(_on_monster_spawn_requested)
	GEventBus.wave_started.connect(_on_wave_started)
	GEventBus.wave_completed.connect(_on_wave_completed)
	GEventBus.wave_dare_changed.connect(_on_wave_dare_changed)
	GEventBus.mission_modifier_applied.connect(_on_mission_modifier_applied)
	GEventBus.path_invalidated.connect(_on_path_invalidated)
	GEventBus.lane_switched.connect(_on_lane_switched)
	GEventBus.monster_damage_taken.connect(_on_monster_damage_taken)
	GEventBus.tower_attacked.connect(_on_tower_attacked_status)
	GEventBus.hero_skill_attacked.connect(_on_hero_skill_attacked_status)
	GEventBus.hero_position_changed.connect(_on_hero_position_changed)
	GEventBus.hero_died.connect(_on_hero_died)
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)


func _exit_tree() -> void:
	GEventBus.monster_spawn_requested.disconnect(_on_monster_spawn_requested)
	GEventBus.wave_started.disconnect(_on_wave_started)
	GEventBus.wave_completed.disconnect(_on_wave_completed)
	GEventBus.wave_dare_changed.disconnect(_on_wave_dare_changed)
	GEventBus.mission_modifier_applied.disconnect(_on_mission_modifier_applied)
	GEventBus.path_invalidated.disconnect(_on_path_invalidated)
	GEventBus.lane_switched.disconnect(_on_lane_switched)
	GEventBus.monster_damage_taken.disconnect(_on_monster_damage_taken)
	GEventBus.tower_attacked.disconnect(_on_tower_attacked_status)
	GEventBus.hero_skill_attacked.disconnect(_on_hero_skill_attacked_status)
	GEventBus.hero_position_changed.disconnect(_on_hero_position_changed)
	GEventBus.hero_died.disconnect(_on_hero_died)
	if GEventBus.mission_launched.is_connected(_on_mission_launched):
		GEventBus.mission_launched.disconnect(_on_mission_launched)
	if GEventBus.mission_phase_changed.is_connected(_on_mission_phase_changed):
		GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)

# ---------------------------------------------------------------------------
# Main loop
# ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not _is_wave_active:
		return
	_pass1_damage()
	_pass1b_status_effects(delta)
	_pass2_boss_logic(delta)
	_pass2b_hero_attacks(delta)
	_pass2c_archetype_behaviours(delta)
	_pass2d_shield_guard()
	_pass3_movement(delta)
	_pass3c_visual_sync(delta)
	_pass4_death_and_absorbed_flush()

# ---------------------------------------------------------------------------
# Pass 1 — Damage
# ---------------------------------------------------------------------------

func _pass1_damage() -> void:
	for dmg in _pending_damage:
		var entity: MonsterEntity = _entity_lookup.get(dmg.entity_id) as MonsterEntity
		# is_instance_valid() added 2026-08-26 alongside the other passes'
		# identical guard (see _pass1b_status_effects()'s doc comment) --
		# _entity_lookup can carry the same class of stale reference as
		# active_monsters, for the same reason.
		if not is_instance_valid(entity) or entity.lifecycle_state != MonsterEntity.State.ACTIVE:
			continue
		if entity.burrowed or dmg.amount <= 0:
			continue
		var source: StringName
		match dmg.source_type:
			MonsterDamageTaken.Source.TOWER:
				source = &"tower"
			MonsterDamageTaken.Source.HERO:
				source = &"hero"
			MonsterDamageTaken.Source.TRAP:
				source = &"trap"
			_:
				continue
		var pre_hit_hp: float = entity.current_hp
		var dealt: int = dmg.amount
		if source == &"tower" and entity.guard_reduction > 0.0:
			dealt = roundi(float(dmg.amount) * (1.0 - entity.guard_reduction))
		if entity.curl_remaining > 0.0:
			# Curler rolled up: tower and hero hits glance off the stone ball.
			dealt = roundi(float(dealt) * (1.0 - entity.resource.curl_damage_reduction))
		if entity.resource.is_shardback():
			# Shardback: its crystals cut the hit, then grow (or shatter).
			dealt = _apply_shard_hide(entity, dealt)
		var ward_swallowed: bool = false
		if entity.ward_remaining > 0 or entity.resource.is_warded():
			# Runeling or the Rune Wards rule: an intact rune ward swallows the whole hit.
			var before_ward: int = dealt
			dealt = _apply_ward(entity, dealt)
			ward_swallowed = before_ward > 0 and dealt == 0
		_remove_hp(entity, float(dealt), source, dmg.source_tower_id, true)
		if source == &"tower" and dealt > 0:
			_try_finish(entity, dmg.source_tower_id)
		var lost: float = pre_hit_hp - entity.current_hp
		if entity.current_hp > 0.0 and entity.resource.is_curler():
			_note_curl_damage(entity, float(dealt))
		# Player-reported 2026-08-16: floating damage numbers rendered near the
		# boss bar instead of on the hit monster (Mission HUD's own KNOWN GAP
		# comment) -- this is the one place monster_damage_taken's entity_id
		# still resolves to a live entity with a real global_position, so the
		# HUD-facing position is sourced from here instead.
		if not ward_swallowed:  # the ward pop and "Warded!" stand in for the number
			_show_damage_number(entity, dealt, dmg.is_crit,
					dmg.element if dmg.number_type == &"" else dmg.number_type, dmg.hero_bonus_tier)
		# Art & Animation Pipeline Upgrade, vertical slice (design/art/
		# animation-pipeline.md §2 "Monsters: procedural first") -- monster_
		# instance.gd previously had zero Tween usage at all despite being
		# the highest on-screen-frequency entity in the game; this is the
		# closest existing call site to "a monster just took a hit."
		if entity.monster_instance != null and not ward_swallowed:
			entity.monster_instance.play_hit_flash()
			if dmg.hero_bonus_tier > 0:
				entity.monster_instance.play_bonus_flash(dmg.hero_bonus_tier)
			# Impact pass slice 3: heavy hits (ImpactFeedback's definition) shove
			# the visible body back along the lane; the path position is untouched.
			entity.monster_instance.play_knockback(
					ImpactFeedback.trauma_for_hit(float(dealt), entity.scaled_hp, dmg.is_crit))
		if lost > 0.0:
			if not _finish_damage(entity, lost):
				_resolve_water_hit(entity, dmg.element)
			# The aggregate signal mixes sources and omits lethal hits. Only this
			# exact auto-attack can claim the HP removed by its own impact.
			if source == &"hero" and dmg.hp_resolved.has_connections():
				dmg.hp_resolved.emit(lost)
			if entity.bond != null:
				_echo_along(entity.bond, entity.entity_id, lost)
	_pending_damage.clear()


## Asks the HUD for a number over `entity`, coloured by `damage_type`. `amount` is
## before armour shred, as _remove_hp() takes it.
func _show_damage_number(entity: MonsterEntity, amount: float, is_crit: bool, damage_type: StringName,
		hero_bonus_tier: int = 0, over_time: bool = false) -> void:
	var event := DamageNumberEvent.create(entity.entity_id, entity.global_position,
			roundi(amount * _vulnerability_multiplier(entity)), is_crit, damage_type)
	event.hero_bonus_tier = hero_bonus_tier
	event.over_time = over_time
	GEventBus.monster_damage_number_requested.emit(event)


# ---------------------------------------------------------------------------
# Tied shadows (Duskbinder, boss-blueprints spec 2026-12-27)
# ---------------------------------------------------------------------------

## Ties the shadows of these monsters together for `seconds`: `share` of the
## health one loses to a tower's or the Hero's hit, the others lose too. A monster
## is in one bond at a time, the newest; the same tower tying the same monsters
## again only renews theirs. Emits shadows_bound. False with fewer than two that
## can be reached.
## Example: manager.bind_shadows([4, 7, 9], tower_id, 0.2, 4.0)
func bind_shadows(entity_ids: Array[int], tower_id: int, share: float, seconds: float) -> bool:
	var tied: Array[int] = []
	for entity_id: int in entity_ids:
		var entity: MonsterEntity = _live_entity(entity_id)
		if entity != null and entity.lifecycle_state == MonsterEntity.State.ACTIVE and not entity.burrowed:
			tied.append(entity_id)
	if tied.size() < 2:
		return false
	var old: ShadowBond = (_entity_lookup[tied[0]] as MonsterEntity).bond
	if old != null and old.tower_id == tower_id and old.ids.size() == tied.size() \
			and tied.all(func(id: int) -> bool: return (_entity_lookup[id] as MonsterEntity).bond == old):
		old.share = share
		old.remaining = seconds
		return true
	var bond := ShadowBond.new(tied, tower_id, share, seconds)
	for entity_id: int in tied:
		(_entity_lookup[entity_id] as MonsterEntity).bond = bond
	_bonds.append(bond)
	GEventBus.shadows_bound.emit(bond)
	return true


## Passes a hit on to the monsters tied to the one it landed on. It goes past
## armour, wards and shields, and an echo is not passed on again.
func _echo_along(bond: ShadowBond, hit_id: int, lost: float) -> void:
	bond.echoes += 1
	bond.last_hit_id = hit_id
	var amount: float = lost * bond.share
	for entity_id: int in bond.ids.duplicate():
		var other: MonsterEntity = _live_entity(entity_id)
		if entity_id == hit_id or other == null or other.bond != bond or other.burrowed:
			continue
		GEventBus.shadow_echoed.emit(bond.tower_id, entity_id, minf(amount, other.current_hp))
		if roundi(amount) > 0:
			_show_damage_number(other, amount, false, &"arcane")
		_apply_status_damage(other, amount, &"tower", bond.tower_id)


## Bonds run out, and break when fewer than two of their monsters are left.
func _tick_bonds(delta: float) -> void:
	for i: int in range(_bonds.size() - 1, -1, -1):
		var bond: ShadowBond = _bonds[i]
		bond.remaining -= delta
		var left: Array[int] = []
		for entity_id: int in bond.ids:
			var entity: MonsterEntity = _live_entity(entity_id)
			if entity != null and entity.bond == bond:
				left.append(entity_id)
		bond.ids = left
		if left.size() >= 2 and bond.remaining > 0.0:
			continue
		bond.broken = true
		for entity_id: int in left:
			(_entity_lookup[entity_id] as MonsterEntity).bond = null
		_bonds.remove_at(i)


# ---------------------------------------------------------------------------
# Walls across the road (Warden's Wall, boss-blueprints spec 2026-12-27)
# ---------------------------------------------------------------------------

## Raises a wall WALL_AHEAD_PX further along the road of this monster for `seconds`. Ground
## monsters stop at it, from either side, but none is held longer than `seconds`
## all in all, however many walls it meets. Flyers and burrowers get past, and a boss
## smashes it (RoadWall.smashed_by: the tower makes it pay). Emits road_wall_raised. Null, with nothing changed, if the monster
## can't be held or is too close to the gate.
## Example: var wall: RoadWall = manager.raise_wall(entity_id, tower_id, 3.0)
func raise_wall(target_monster_id: int, tower_id: int, seconds: float) -> RoadWall:
	var entity: MonsterEntity = _live_entity(target_monster_id)
	if entity == null or entity.lifecycle_state != MonsterEntity.State.ACTIVE or not _stops_at_walls(entity) \
			or entity.walled_seconds >= seconds:
		return null
	var ahead: PackedVector2Array = _route_ahead(entity, WALL_AHEAD_PX)
	if ahead.size() < 2:
		return null
	var length: float = 0.0
	for i: int in range(1, ahead.size()):
		length += ahead[i - 1].distance_to(ahead[i])
	if length < WALL_AHEAD_PX - 1.0:
		return null
	var wall := RoadWall.new(tower_id, entity.path_anchor + ahead[-1], ahead[-2].direction_to(ahead[-1]), seconds)
	_walls.append(wall)
	GEventBus.road_wall_raised.emit(wall)
	return wall


func _stops_at_walls(entity: MonsterEntity) -> bool:
	return not entity.resource.is_flying() and not entity.burrowed


## How far (px) the monster may walk this frame before a wall stops it: `budget`,
## or less. Marks it as pressed against the wall that holds it. A boss smashes the
## wall instead of stopping.
func _room_before_walls(entity: MonsterEntity, budget: float, delta: float) -> float:
	if _walls.is_empty() or budget <= 0.0 or not _stops_at_walls(entity):
		return budget
	var way: Vector2 = entity.path_anchor.direction_to(_grid.cell_to_world(entity.current_path[entity.path_step_index]))
	for wall: RoadWall in _walls:
		if wall.down or entity.walled_seconds >= wall.seconds:
			continue
		var gap: float = wall.gap_before(entity.path_anchor, way)
		if gap < 0.0:
			continue  # past it, or on another stretch of road
		if entity.resource.tier == 2:
			if gap <= RoadWall.STANDOFF_PX:
				wall.lower(entity.entity_id)
			continue
		# They stand a few deep, not all on one spot.
		var room: float = maxf(0.0, gap - RoadWall.STANDOFF_PX - (entity.entity_id % WALL_ROWS) * WALL_ROW_PX)
		if room < budget:
			entity.walled_seconds += delta
			wall.pressed.append(entity.entity_id)
			return room
	return budget


## Walls come down once their time is up.
func _tick_walls(delta: float) -> void:
	for i: int in range(_walls.size() - 1, -1, -1):
		_walls[i].pressed.clear()
		_walls[i].advance(delta)
		if _walls[i].down:
			_walls.remove_at(i)


## A wall rises this far ahead of the monster it is meant for, and the held
## monsters stand in this many rows, this far apart (px): less than a cell in all, so
## a wall never holds anyone on the next road over.
const WALL_AHEAD_PX: float = 96.0
const WALL_ROWS: int = 4
const WALL_ROW_PX: float = 12.0


## An executioner tower's hit (boss-blueprints spec 2026-12-27) kills a monster
## it leaves at or below the tower's health share. Bosses are too tough for it.
func _try_finish(entity: MonsterEntity, tower_id: int) -> void:
	if entity.current_hp <= 0.0 or entity.resource.tier == 2 or not finish_below_source.is_valid():
		return
	if entity.current_hp <= entity.scaled_hp * (finish_below_source.call(tower_id) as float):
		entity.current_hp = 0.0
		entity.last_hit_source = &"tower"
		entity.last_hit_tower_id = tower_id
		GEventBus.monster_finished.emit(entity.entity_id, entity.global_position)


## ADR-0033: no longer emits monster_died directly — buffers into
## _pending_deaths instead, so Pass 4 can decide once per frame whether to
## emit individually or as a single monsters_died_batch. boss_died and
## queue_free() stay immediate (boss kills are rare, not part of the
## batching problem; queue_free() defers actual deletion to end-of-frame
## regardless, per godot-gdscript-specialist's ADR-0033 review).
func _emit_death(entity: MonsterEntity, kill_source: StringName) -> void:
	# Live-caught 2026-08-26 (gdUnit4 full regression sweep): this method
	# called entity.queue_free() below without ever setting lifecycle_state
	# to DEAD first — unlike _advance_entity()'s BREACHED path (above), which
	# does set lifecycle_state before its own queue_free() call. Without this,
	# _pass3_movement()'s `if entity.lifecycle_state != State.ACTIVE: continue`
	# filter never caught a killed entity, so it stayed in active_monsters for
	# an extra frame — by which point queue_free()'s deferred deletion had
	# already completed, and every subsequent pass in that later frame
	# (_pass1b_status_effects/_pass2_boss_logic/_pass3_movement/
	# _pass3c_visual_sync) crashed accessing a freed object. MonsterEntity's
	# own State enum doc comment (monster_entity.gd) already documented
	# "ACTIVE -> DEAD (current_hp <= 0)" as a real transition; this method
	# just never performed it.
	entity.lifecycle_state = MonsterEntity.State.DEAD
	# A status hit can land after the movement pass rebuilt the index.
	# Retire this ID before callbacks or queued hits can see a freed node.
	_entity_lookup.erase(entity.entity_id)
	combat_registry.invalidate_positions()
	if entity.carried_gold > 0:
		# A thief killed on the run drops everything it grabbed back.
		GEventBus.resources_changed.emit(entity.carried_gold, THIEF_RECOVERED_SOURCE)
		GEventBus.stolen_gold_recovered.emit(entity.entity_id, entity.carried_gold, entity.global_position)
		entity.carried_gold = 0
	if entity.has_affix(&"vengeful"):
		_vengeful_burst(entity)
	if entity.resource.is_splitter():
		# The brood springs out of the burst body (same pop as the Splitting affix).
		_queue_split(entity, entity.resource.split_into_monster_id, entity.resource.split_count,
				{"body_scale": 1.0})
		GEventBus.monster_feat.emit(&"split", entity.global_position)
	if entity.affix == &"splitting":
		_queue_split(entity, entity.resource.monster_id, AFFIX_SPLIT_COUNT, {
			"hp": entity.scaled_hp * AFFIX_SPLIT_HP_FRACTION,
			"affix": AFFIX_SPLITLING,
			"body_scale": AFFIX_SPLIT_BODY_SCALE,
		})
	if kill_source != &"wave_end" and entity.mire_remaining > 0.0 and _leaves_slimelets(entity):
		_queue_split(entity, MIRE_SLIMELET, entity.mire_slimelets, {
			"hp": entity.scaled_hp * entity.mire_hp_share,
			"affix": AFFIX_SPLITLING,
			"body_scale": 1.0,
		})
		GEventBus.monster_feat.emit(&"split", entity.global_position)
	if kill_source != &"wave_end" and _rule_bond_heal > 0.0:
		_bond_heal(entity)
	if kill_source == &"wave_end" or not _try_rise(entity):
		_record_corpse(entity)
	if entity.is_captain() and kill_source != &"wave_end":
		GEventBus.captain_slain.emit(entity.entity_id, entity.captain_name_key)
	var ended_wave: bool = false
	if entity.resource.tier == 2:
		var was_wave_active: bool = _is_wave_active
		GEventBus.boss_died.emit(entity.entity_id, entity.resource.monster_id,
				entity.wave_index, &"killed")
		ended_wave = was_wave_active and not _is_wave_active
	var ev := MonsterDiedEvent.new()
	ev.entity_id = entity.entity_id
	ev.monster_id = entity.resource.monster_id
	ev.tier = entity.resource.tier
	ev.drop_table_id = entity.resource.drop_table_id
	ev.menagerie_attraction_drop_chance = lure_chance_for(entity)
	ev.world_position = entity.global_position
	ev.kill_source = kill_source
	ev.wave_reward_scalar = entity.spawn_wave_reward_scalar
	ev.killer_tower_id = entity.last_hit_tower_id if kill_source == &"tower" else -1
	ev.affix = AFFIX_CAPTAIN if entity.is_captain() else entity.affix
	if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
		ev.body_3d = entity.monster_instance.play_death()
	_pending_deaths.append(ev)
	entity.queue_free()
	if ended_wave:
		# A reaction burst or a rupture lands between ticks, and no tick follows a
		# wave that is over: without this the boss's kill, drops and blueprint are lost.
		_pass4_death_and_absorbed_flush()


## Applies a burn/poison hit as a new, independent ActiveStatusEffect instance
## (stacks, does not refresh existing instances of the same effect_type — see
## ActiveStatusEffect's own doc comment). Reads tower_attacked directly rather
## than going through D&S/_pending_damage — damage-status.md Rule I.3's
## exception note explains why status ticks are a named exception to D&S's
## "single pipeline" ownership.
## armor_penetration/is_crit (Tower Stats System Phase 1, 2026-08-16):
## irrelevant to DoT/slow application — accepted here only because GDScript
## requires exact signal arity match, not silently dropped extra args.
func _on_tower_attacked_status(tower_id: int, target_monster_id: int, damage_amount: float,
		_is_siege: bool, _is_armored: bool, effect_type: String, effect_value: float,
		effect_duration: float, _armor_penetration: float, is_crit: bool) -> void:
	# Elemental reactions: chill is read before this hit can add a fresh slow,
	# so a frost tower's own light hit never shatters its own chill.
	var entity: MonsterEntity = _live_entity(target_monster_id)
	var was_chilled: bool = entity != null and _is_chilled(entity)
	if RECOGNIZED_DOT_EFFECTS.has(effect_type):
		_apply_dot_effect(target_monster_id, effect_type, effect_value, effect_duration, &"tower", tower_id)
	elif RECOGNIZED_SLOW_EFFECTS.has(effect_type):
		_apply_slow_effect(target_monster_id, effect_value, effect_duration)
	# Anything else (including "" — no Power effect equipped, OR a failed
	# status_proc_chance roll as of Phase 1) is silently ignored.
	if entity == null or entity.lifecycle_state == MonsterEntity.State.DEAD or entity.burrowed:
		return
	_resolve_reactions(entity, was_chilled, damage_amount, is_crit, effect_type, &"tower", tower_id)


# ---------------------------------------------------------------------------
# Elemental reactions (backlog 2026-12-13)
# ---------------------------------------------------------------------------

## Combust: a monster carrying burn AND poison explodes. The poison's
## remaining damage x COMBUST_FUEL_MULT is dealt at once to the monster, and
## COMBUST_SPLASH_SHARE of that to every other monster within
## COMBUST_RADIUS_CELLS. The poison is used up; the burn keeps going.
const REACTION_COMBUST: StringName = &"combust"
const COMBUST_FUEL_MULT: float = 1.5
const COMBUST_SPLASH_SHARE: float = 0.5
const COMBUST_RADIUS_CELLS: float = 1.5
## Shatter: a heavy hit (a crit, or at least SHATTER_HEAVY_HP_FRACTION of the
## monster's max HP) on a chilled monster (a frost slow from a tower or skill;
## tar pits don't count) deals SHATTER_BONUS_SHARE of the hit again as bonus
## damage and breaks the chill.
const REACTION_SHATTER: StringName = &"shatter"
const SHATTER_HEAVY_HP_FRACTION: float = 0.1
const SHATTER_BONUS_SHARE: float = 0.5
## Scald (slice 3): a burn landing on a chilled monster (that isn't heavy
## enough to Shatter) flash-boils the frost into steam. The new burn's whole
## damage x SCALD_FUEL_MULT is dealt at once, SCALD_SPLASH_SHARE of that to
## every other monster within SCALD_RADIUS_CELLS, and the chill breaks. The
## burn itself keeps ticking (unlike Combust's poison, it is not used up).
const REACTION_SCALD: StringName = &"scald"
const SCALD_FUEL_MULT: float = 1.0
const SCALD_SPLASH_SHARE: float = 0.5
const SCALD_RADIUS_CELLS: float = 1.0


## True when `damage` counts as a heavy hit for Shatter.
## Example: `is_heavy_hit(30.0, 200.0, false) == true`
static func is_heavy_hit(damage: float, max_hp: float, is_crit: bool) -> bool:
	return is_crit or damage >= max_hp * SHATTER_HEAVY_HP_FRACTION


## Terrain reactions require actual HP loss. Shielded hits, misses, airborne
## enemies and dry land cannot trigger either bonus. Existing boss resistance
## and source-keyed slow refresh rules still apply.
func _resolve_water_hit(entity: MonsterEntity, element: StringName) -> void:
	if element != &"lightning" and element != &"ice" and element != &"frost":
		return
	if entity.resource.is_flying() or not GGrid.is_water(GGrid.world_to_cell(entity.path_anchor)):
		return
	if element == &"lightning":
		if entity.conduction_cooldown <= 0.0:
			apply_stun(entity.entity_id, RULES.shock_seconds)
			entity.conduction_cooldown = RULES.shock_cooldown_seconds
	else:
		apply_zone_slow(entity.entity_id, &"water_frost", RULES.frost_slow, RULES.frost_seconds)


## Only a direct chill primes Shatter. Trap and water slows keep their source.
func _is_chilled(entity: MonsterEntity) -> bool:
	for slow: ActiveSlowEffect in entity.active_slow_effects:
		if slow.source == &"":
			return true
	return false


## Runs after a hit's own status is applied: Shatter if the monster was chilled before the hit
## and the hit is heavy, else Scald if it was chilled and the hit added burn, otherwise Combust
## when the hit added burn or poison. One reaction per hit. `source` credits the
## reaction damage (&"tower" or &"hero"). Shared by tower hits and hero skill hits.
func _resolve_reactions(entity: MonsterEntity, was_chilled: bool, damage: float, is_crit: bool,
		effect_type: String, source: StringName, tower_id: int = -1) -> void:
	if entity == null or entity.lifecycle_state == MonsterEntity.State.DEAD or entity.burrowed:
		return
	if was_chilled and is_heavy_hit(damage, entity.scaled_hp, is_crit):
		_shatter(entity, damage, source, tower_id)
	elif was_chilled and effect_type == "burn":
		_scald(entity, source, tower_id)
	elif effect_type == "burn" or effect_type == "poison":
		_try_combust(entity, source, tower_id)


func _shatter(entity: MonsterEntity, damage: float, source: StringName = &"tower", tower_id: int = -1) -> void:
	var bonus: float = damage * SHATTER_BONUS_SHARE
	if bonus <= 0.0:
		return
	_break_chill(entity)
	var pos: Vector2 = entity.global_position
	_show_damage_number(entity, bonus, true, &"ice")
	_apply_status_damage(entity, bonus, source, tower_id)
	GEventBus.elemental_reaction.emit(REACTION_SHATTER, pos, entity.entity_id)


## Removes every frost chill (slows without a zone source) from `entity`.
func _break_chill(entity: MonsterEntity) -> void:
	for i: int in range(entity.active_slow_effects.size() - 1, -1, -1):
		if entity.active_slow_effects[i].source == &"":
			entity.active_slow_effects.remove_at(i)


## Deals `amount` to every live, unburrowed monster other than `center_entity`
## within `reach` world px of `pos`, with a damage number each.
func _reaction_splash(center_entity: MonsterEntity, pos: Vector2, reach: float, amount: float,
		source: StringName, tower_id: int) -> void:
	for other: MonsterEntity in active_monsters:
		if other == center_entity or not is_instance_valid(other) or other.burrowed \
				or other.lifecycle_state == MonsterEntity.State.DEAD:
			continue
		if other.global_position.distance_to(pos) > reach:
			continue
		_show_damage_number(other, amount, false, &"fire")
		_apply_status_damage(other, amount, source, tower_id)


func _scald(entity: MonsterEntity, source: StringName = &"tower", tower_id: int = -1) -> void:
	var fuel: float = 0.0
	for i: int in range(entity.active_status_effects.size() - 1, -1, -1):
		var effect: ActiveStatusEffect = entity.active_status_effects[i]
		if effect.effect_type == "burn":
			fuel = effect.tick_damage * float(effect.ticks_remaining)
			break
	if fuel <= 0.0:
		return
	_break_chill(entity)
	var burst: float = fuel * SCALD_FUEL_MULT
	var pos: Vector2 = entity.global_position
	_show_damage_number(entity, burst, true, &"fire")
	_apply_status_damage(entity, burst, source, tower_id)
	_reaction_splash(entity, pos, SCALD_RADIUS_CELLS * CELL_SIZE, burst * SCALD_SPLASH_SHARE, source, tower_id)
	GEventBus.elemental_reaction.emit(REACTION_SCALD, pos, entity.entity_id)


func _try_combust(entity: MonsterEntity, source: StringName = &"tower", tower_id: int = -1) -> void:
	var has_burn: bool = false
	var fuel: float = 0.0
	for effect: ActiveStatusEffect in entity.active_status_effects:
		if effect.effect_type == "burn":
			has_burn = true
		elif effect.effect_type == "poison":
			fuel += effect.tick_damage * float(effect.ticks_remaining)
	if not has_burn or fuel <= 0.0:
		return
	for i: int in range(entity.active_status_effects.size() - 1, -1, -1):
		if entity.active_status_effects[i].effect_type == "poison":
			entity.active_status_effects.remove_at(i)
	var burst: float = fuel * COMBUST_FUEL_MULT
	var pos: Vector2 = entity.global_position
	var reach: float = COMBUST_RADIUS_CELLS * CELL_SIZE
	_show_damage_number(entity, burst, true, &"fire")
	_apply_status_damage(entity, burst, source, tower_id)
	_reaction_splash(entity, pos, reach, burst * COMBUST_SPLASH_SHARE, source, tower_id)
	GEventBus.elemental_reaction.emit(REACTION_COMBUST, pos, entity.entity_id)


func _apply_dot_effect(target_monster_id: int, effect_type: String, effect_value: float,
		effect_duration: float, source: StringName = &"tower", tower_id: int = -1) -> void:
	if effect_type == "bleed":
		apply_bleed(target_monster_id, effect_value, effect_duration, 1, false, source, tower_id)
		return
	var entity: MonsterEntity = _entity_lookup.get(target_monster_id) as MonsterEntity
	if entity == null or entity.lifecycle_state == MonsterEntity.State.DEAD:
		return
	var num_ticks: int = maxi(roundi(effect_duration / STATUS_TICK_INTERVAL), 1)
	var effect := ActiveStatusEffect.new()
	effect.effect_type = effect_type
	effect.ticks_remaining = num_ticks
	effect.tick_interval_remaining = STATUS_TICK_INTERVAL
	effect.tick_damage = (effect_value * entity.scaled_hp) / float(num_ticks)
	effect.source = source
	effect.source_tower_id = tower_id
	entity.active_status_effects.append(effect)


## Hero skill secondary effects (bleed/haemorrhage spec 2026-10-06, skill
## secondary effects spec 2026-10-07): applies the cast skill's on-hit
## secondary effect to the struck monster. Mirrors the tower status path:
## keyed off the emitted hit, before Damage & Status rolls evasion. chain and
## lifesteal_bonus are Hero-side and ignored here.
func _on_hero_skill_attacked_status(payload: HeroSkillAttackEvent) -> void:
	var skill: SkillDefinitionResource = GGameDataRegistry.get_skill_definition(payload.skill_id)
	if skill == null or skill.effect_data == null:
		_apply_ultimate_riders(payload)
		return
	var data: HeroSkillEffectResource = payload.effect if payload.effect != null else skill.effect_data
	var target: int = payload.target_id
	# Elemental reactions (slice 2): chill is read before the skill's own slow lands.
	var entity: MonsterEntity = _live_entity(target)
	var was_chilled: bool = entity != null and _is_chilled(entity)
	match data.secondary_effect:
		SKILL_BLEED_EFFECT, SKILL_HAEMORRHAGE_EFFECT:
			apply_bleed(target, data.bleed_value, data.bleed_duration, data.bleed_stacks,
					data.secondary_effect == SKILL_HAEMORRHAGE_EFFECT, &"hero")
		"dot_burn":
			_apply_dot_effect(target, "burn", data.secondary_value, data.secondary_duration, &"hero")
		"dot_poison":
			_apply_dot_effect(target, "poison", data.secondary_value, data.secondary_duration, &"hero")
		"slow":
			_apply_slow_effect(target, data.secondary_value, data.secondary_duration)
		"stun":
			apply_stun(target, data.secondary_duration)
		"armor_shred":
			apply_vulnerability(target, data.secondary_value, data.secondary_duration)
		"knockback":
			apply_knockback(target, data.secondary_value)
	var reaction_status: String = "burn" if data.secondary_effect == "dot_burn" \
			else ("poison" if data.secondary_effect == "dot_poison" else "")
	_resolve_reactions(entity, was_chilled, hero_skill_hit_estimate(payload), payload.is_crit,
			reaction_status, &"hero")


## Ultimate (2026-12-23, GDD hero.md Rule 10a): what each skill category adds to
## a hit of the blast: physical stuns, ranged marks (more damage taken),
## elemental burns. Support heals the hero (Hero's side). No-op for a skill_id
## that is not an Ultimate.
func _apply_ultimate_riders(payload: HeroSkillAttackEvent) -> void:
	var table: UltimateComboTable = GGameDataRegistry.get_ultimate_combo_table()
	if table == null or table.get_effect(payload.skill_id).is_empty():
		return
	var id: StringName = payload.skill_id
	var target: int = payload.target_id
	var entity: MonsterEntity = _live_entity(target)
	var was_chilled: bool = entity != null and _is_chilled(entity)
	apply_stun(target, table.get_rider(id, "physical", "stun_s"))
	apply_vulnerability(target, table.get_rider(id, "ranged", "mark_bonus"), table.get_rider_seconds("ranged", "mark_s"))
	var burn: float = table.get_rider(id, "elemental", "burn_share")
	if burn > 0.0:
		_apply_dot_effect(target, "burn", burn, table.get_rider_seconds("elemental", "burn_s"), &"hero")
	_resolve_reactions(entity, was_chilled, hero_skill_hit_estimate(payload), payload.is_crit,
			"burn" if burn > 0.0 else "", &"hero")


## Pre-mitigation size of a hero skill hit (skill power x coefficient, x the crit multiplier on a
## crit), the same base Damage & Status starts from. Used to judge and size Shatter on skill hits,
## matching the tower path, which also reacts to the pre-mitigation damage_amount.
## Example: power 40, coefficient 1.5, no crit -> 60.0
static func hero_skill_hit_estimate(payload: HeroSkillAttackEvent) -> float:
	var base: float = payload.skill_power * payload.skill_power_coefficient
	return base * (payload.crit_multiplier_effective if payload.is_crit else 1.0)


## Stops the monster (movement, attack scans, wind-ups) for `duration` seconds,
## scaled by BOSS_STUN_DURATION_SCALE on bosses. Never shortens an existing stun.
## Example: `apply_stun(entity_id, 1.0)`
func apply_stun(target_monster_id: int, duration: float) -> void:
	var entity: MonsterEntity = _live_entity(target_monster_id)
	if entity == null or duration <= 0.0:
		return
	if entity.resource.tier == 2:
		duration *= BOSS_STUN_DURATION_SCALE
	entity.stun_remaining = maxf(entity.stun_remaining, duration)
	_break_tower_windup(entity)
	if entity.wrath_remaining > 0.0:
		_break_wrath(entity)


## Barricade (2026-12-14): holds the monster in place for `duration` seconds
## (movement only; it can still attack). Never shortens an existing hold.
## Example: `apply_block(entity_id, 0.2)`
func apply_block(target_monster_id: int, duration: float) -> void:
	var entity: MonsterEntity = _live_entity(target_monster_id)
	if entity == null or duration <= 0.0:
		return
	entity.blocked_remaining = maxf(entity.blocked_remaining, duration)


## Hero's Taunt (2026-12-24, GDD hero.md Rule 26e): every targetable monster
## within `radius` world units of `center` goes for the Hero for `duration`
## seconds. It leaves towers alone (a blow it is winding up at one is dropped,
## and a boss may turn on the Hero at once), and unless it is a boss it stops
## walking where its lane would lead it away from the Hero (is_held_by_taunt).
## A Wrath goes on. Returns how many monsters were caught.
## Example: `manager.taunt_around(hero.global_position, 224.0, 4.0)`
func taunt_around(center: Vector2, radius: float, duration: float) -> int:
	if duration <= 0.0 or not _hero_targetable():
		return 0
	var caught: int = 0
	for entity in active_monsters:
		if not is_instance_valid(entity) or entity.lifecycle_state != MonsterEntity.State.ACTIVE \
				or not is_monster_targetable(entity.entity_id) \
				or entity.global_position.distance_to(center) > radius:
			continue
		caught += 1
		entity.taunt_remaining = maxf(entity.taunt_remaining, duration)
		var redirects: bool = entity.boss_attack_prepare_remaining > 0.0
		_break_tower_windup(entity)
		if redirects:
			entity.boss_attack_cooldown_remaining = 0.0
	return caught


## True while a taunted walker stands its ground: its next step would lead away
## from the Hero. Bosses are too heavy to hold; they only change their target.
## Example: `if manager.is_held_by_taunt(entity): entity_attacks_hero()`
func is_held_by_taunt(entity: MonsterEntity) -> bool:
	if entity.taunt_remaining <= 0.0 or entity.resource.tier == 2 \
			or entity.path_step_index >= entity.current_path.size():
		return false
	var hero: Vector2 = _hero_world_position()
	if hero == Vector2.INF:
		return false
	var step: Vector2 = _grid.cell_to_world(entity.current_path[entity.path_step_index]) - entity.path_anchor
	return step.dot(hero - entity.path_anchor) < 0.0


## Armor shred: the monster takes (1 + bonus) x damage from every source for
## `duration` seconds. A new shred refreshes the timer and keeps the larger bonus.
func apply_vulnerability(target_monster_id: int, bonus: float, duration: float) -> void:
	var entity: MonsterEntity = _live_entity(target_monster_id)
	if entity == null or bonus <= 0.0 or duration <= 0.0:
		return
	entity.vulnerability_bonus = maxf(entity.vulnerability_bonus if entity.vulnerability_remaining > 0.0 else 0.0, bonus)
	entity.vulnerability_remaining = maxf(entity.vulnerability_remaining, duration)


## Pushes the monster `cells` cells back along its own path (never past its
## start). Bosses are immune.
func apply_knockback(target_monster_id: int, cells: float) -> void:
	var entity: MonsterEntity = _live_entity(target_monster_id)
	if entity == null or cells <= 0.0 or entity.resource.tier == 2:
		return
	var budget: float = cells * CELL_SIZE
	while budget > 0.0 and entity.path_step_index > 0:
		var back_world: Vector2 = _grid.cell_to_world(entity.current_path[entity.path_step_index - 1])
		var dist: float = entity.path_anchor.distance_to(back_world)
		if budget < dist:
			entity.path_anchor = entity.path_anchor.move_toward(back_world, budget)
			break
		entity.path_anchor = back_world
		budget -= dist
		entity.path_step_index -= 1
	_sync_flow_position(entity)


## Mire Maw (boss-blueprints spec 2026-12-27): takes the monster off the road for
## `seconds` (nothing reaches it, it does nothing), then puts it back `cells`
## cells further from the gate. The last SPIT_FLIGHT_SECONDS it is in the air.
## Emits monster_spat as it comes out and as it lands. False, with nothing
## changed, for bosses, flyers and monsters underground or not walking yet.
## Example: manager.swallow(entity_id, tower_id, 1.9, 3)
func swallow(target_monster_id: int, tower_id: int, seconds: float, cells: float) -> bool:
	var entity: MonsterEntity = _live_entity(target_monster_id)
	if entity == null or entity.lifecycle_state != MonsterEntity.State.ACTIVE or entity.resource.tier == 2 \
			or entity.resource.is_flying() or entity.burrowed:
		return false
	entity.swallowed_remaining = maxf(seconds, SPIT_FLIGHT_SECONDS)
	entity.swallowed_by = tower_id
	entity.spit_cells = cells
	entity.burrowed = true
	# Whatever it was winding up for is off.
	entity.hero_windup_remaining = 0.0
	entity.siege_windup_remaining = 0.0
	entity.siege_target_id = -1
	entity.windup_remaining = 0.0
	entity.dash_remaining = 0.0
	return true


const SPIT_FLIGHT_SECONDS: float = 0.4


func _tick_swallowed(entity: MonsterEntity, delta: float) -> void:
	var was_inside: bool = entity.swallowed_remaining > SPIT_FLIGHT_SECONDS
	entity.swallowed_remaining = maxf(entity.swallowed_remaining - delta, 0.0)
	if was_inside and entity.swallowed_remaining <= SPIT_FLIGHT_SECONDS:
		apply_knockback(entity.entity_id, entity.spit_cells)
		if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
			entity.monster_instance.play_spit_out(entity.global_position, SPIT_FLIGHT_SECONDS)
		GEventBus.monster_spat.emit(entity.entity_id, entity.swallowed_by, false)
	if entity.swallowed_remaining <= 0.0:
		entity.burrowed = false
		GEventBus.monster_spat.emit(entity.entity_id, entity.swallowed_by, true)


func _live_entity(target_monster_id: int) -> MonsterEntity:
	var entity: MonsterEntity = _entity_lookup.get(target_monster_id) as MonsterEntity
	if entity == null or not is_instance_valid(entity) or entity.lifecycle_state == MonsterEntity.State.DEAD:
		return null
	return entity


## Adds `stacks_added` bleed stacks to the target (capped at BLEED_MAX_STACKS)
## and refreshes the bleed's duration. `value_per_stack` is a fraction of the
## monster's scaled HP dealt per stack over `duration`. With `can_rupture`
## (haemorrhage), a target left at max stacks takes the bleed's remaining
## damage x HAEMORRHAGE_RUPTURE_MULTIPLIER at once and the bleed ends.
## Example: `apply_bleed(entity_id, 0.04, 8.0, 2, true, &"hero")`
func apply_bleed(target_monster_id: int, value_per_stack: float, duration: float, stacks_added: int,
		can_rupture: bool, source: StringName = &"tower", tower_id: int = -1) -> void:
	var entity: MonsterEntity = _entity_lookup.get(target_monster_id) as MonsterEntity
	if entity == null or not is_instance_valid(entity) or entity.lifecycle_state == MonsterEntity.State.DEAD:
		return
	if value_per_stack <= 0.0 or stacks_added <= 0:
		return
	var num_ticks: int = maxi(roundi(duration / STATUS_TICK_INTERVAL), 1)
	var bleed: ActiveStatusEffect = _find_bleed(entity)
	if bleed == null:
		bleed = ActiveStatusEffect.new()
		bleed.effect_type = "bleed"
		bleed.stacks = 0
		bleed.tick_interval_remaining = STATUS_TICK_INTERVAL
		entity.active_status_effects.append(bleed)
	bleed.stacks = mini(BLEED_MAX_STACKS, bleed.stacks + stacks_added)
	bleed.per_stack_tick = (value_per_stack * entity.scaled_hp) / float(num_ticks)
	bleed.tick_damage = bleed.per_stack_tick * float(bleed.stacks)
	bleed.ticks_remaining = num_ticks
	bleed.source = source
	bleed.source_tower_id = tower_id
	if can_rupture and bleed.stacks >= BLEED_MAX_STACKS:
		var burst: float = bleed.tick_damage * float(bleed.ticks_remaining) * HAEMORRHAGE_RUPTURE_MULTIPLIER
		entity.active_status_effects.erase(bleed)
		_show_damage_number(entity, burst, true, &"bleed")
		_apply_status_damage(entity, burst, source, tower_id)


## Current bleed stacks on a monster (0 when none). For tests and UI.
func get_bleed_stacks(target_monster_id: int) -> int:
	var entity: MonsterEntity = _entity_lookup.get(target_monster_id) as MonsterEntity
	if entity == null or not is_instance_valid(entity):
		return 0
	var bleed: ActiveStatusEffect = _find_bleed(entity)
	return bleed.stacks if bleed != null else 0


## The monster's single bleed instance, or null.
func _find_bleed(entity: MonsterEntity) -> ActiveStatusEffect:
	for effect: ActiveStatusEffect in entity.active_status_effects:
		if effect.effect_type == "bleed":
			return effect
	return null


## Public DoT entry for non-tower sources (e.g. equipment-set capstones).
## Same stacking instance as a tower hit; unrecognized types are ignored.
## `reacts`: the DoT can set off an elemental reaction, as a tower's would
## (lava on a poisoned monster combusts, on a chilled one scalds).
func apply_dot(target_monster_id: int, effect_type: String, effect_value: float,
		effect_duration: float, source: StringName = &"hero", reacts: bool = false) -> void:
	if not RECOGNIZED_DOT_EFFECTS.has(effect_type):
		return
	var entity: MonsterEntity = _live_entity(target_monster_id) if reacts else null
	var was_chilled: bool = entity != null and _is_chilled(entity)
	_apply_dot_effect(target_monster_id, effect_type, effect_value, effect_duration, source)
	_resolve_reactions(entity, was_chilled, 0.0, false, effect_type, source)


## Puts out every burn on the monster (flood water, map-hazards spec
## 2026-12-25). Returns true if it was burning.
## Example: `if manager.douse(entity_id): puff_of_steam()`
func douse(target_monster_id: int) -> bool:
	var entity: MonsterEntity = _live_entity(target_monster_id)
	if entity == null:
		return false
	var was_burning: bool = false
	for i: int in range(entity.active_status_effects.size() - 1, -1, -1):
		if entity.active_status_effects[i].effect_type == "burn":
			entity.active_status_effects.remove_at(i)
			was_burning = true
	return was_burning


## damage-status.md Formula D6. speed_multiplier is 1.0 - effect_value, floored
## at SPEED_MULTIPLIER_FLOOR — never applied by mutating scaled_speed (immutable
## after spawn per ADR-0006).
func _apply_slow_effect(target_monster_id: int, effect_value: float, effect_duration: float) -> void:
	var entity: MonsterEntity = _entity_lookup.get(target_monster_id) as MonsterEntity
	if entity == null or entity.lifecycle_state == MonsterEntity.State.DEAD:
		return
	var slow := ActiveSlowEffect.new()
	slow.remaining_duration = effect_duration
	slow.speed_multiplier = maxf(SPEED_MULTIPLIER_FLOOR, 1.0 - effect_value)
	entity.active_slow_effects.append(slow)


## Zone slow (path traps, 2026-12-13): keeps ONE slow instance per `source`
## on the monster instead of stacking a new one per pulse. A repeat call
## refreshes the timer (never shortens it) and keeps the stronger slow.
## Example: `apply_zone_slow(entity_id, &"tar_pit", 0.45, 0.6)`
func apply_zone_slow(target_monster_id: int, source: StringName, effect_value: float, effect_duration: float) -> void:
	var entity: MonsterEntity = _live_entity(target_monster_id)
	if entity == null or effect_value <= 0.0 or effect_duration <= 0.0:
		return
	var multiplier: float = maxf(SPEED_MULTIPLIER_FLOOR, 1.0 - effect_value)
	for slow: ActiveSlowEffect in entity.active_slow_effects:
		if slow.source == source:
			slow.remaining_duration = maxf(slow.remaining_duration, effect_duration)
			slow.speed_multiplier = minf(slow.speed_multiplier, multiplier)
			return
	var fresh := ActiveSlowEffect.new()
	fresh.source = source
	fresh.remaining_duration = effect_duration
	fresh.speed_multiplier = multiplier
	entity.active_slow_effects.append(fresh)


## Product of every active slow instance's speed_multiplier (1.0 if none are
## active) — the multiplicative-stacking combination rule from Formula D6 —
## times dash/haste and the water multiplier while a ground monster wades.
## Never mutates entity.scaled_speed itself.
func _effective_speed(entity: MonsterEntity) -> float:
	if entity.stun_remaining > 0.0 or entity.blocked_remaining > 0.0 \
			or entity.ambush_surface_remaining > 0.0 or entity.swallowed_remaining > 0.0 or is_held_by_taunt(entity):
		return 0.0
	var multiplier: float = 1.0
	for slow: ActiveSlowEffect in entity.active_slow_effects:
		multiplier *= slow.speed_multiplier
	if entity.dash_remaining > 0.0:
		multiplier *= entity.resource.dash_speed_multiplier
	elif entity.windup_remaining > 0.0:
		multiplier *= CHARGE_WINDUP_SPEED_MULT
	if entity.haste_remaining > 0.0:
		multiplier *= entity.haste_multiplier
	if _is_rushing(entity):
		multiplier *= 1.0 + _rule_rush
	if entity.burrowed:
		multiplier *= entity.resource.burrow_speed_multiplier
	if entity.boss_phase >= 2:
		multiplier *= entity.resource.phase2_speed_mult
	if entity.fleeing:
		multiplier *= entity.resource.flee_speed_multiplier
	# Wading (spec 2026-11-07-3d-terrain §4.3): positional, only while in water;
	# flyers pass over. Terrain is read from the GGrid autoload, like TowerSystem.
	if not entity.resource.is_flying():
		var cell: Vector2i = GGrid.world_to_cell(entity.path_anchor)
		if entity.resource.swims and GGrid.is_flooded(cell):
			multiplier *= TerrainTuning.load_default().flood_swimmer_speed_mult
		elif GGrid.is_wading(cell):
			multiplier *= TerrainTuning.load_default().water_monster_speed_mult
		if GGrid.is_overgrown(cell):
			multiplier *= TerrainTuning.load_default().bramble_speed_mult
	return entity.scaled_speed * multiplier


# ---------------------------------------------------------------------------
# Pass 1b — Status Effects (burn/poison DoT ticks + slow duration decay)
# ---------------------------------------------------------------------------

## damage-status.md Formulas D5 (DoT) and D6 (slow). Each active DoT instance
## ticks down independently; a tick that kills the entity stops processing
## that entity's remaining instances this frame (matches Pass 1's own
## DEAD-short-circuit convention). Slow instances have no ticks — they just
## decay by delta and are dropped once expired; the movement pass (Pass 3)
## reads active_slow_effects fresh every frame via _effective_speed(), so no
## separate "reapply" step is needed here. Iterates both arrays back-to-front
## so remove_at() during the loop is safe without a second filter pass.
func _pass1b_status_effects(delta: float) -> void:
	_tick_bonds(delta)
	for entity in active_monsters:
		# Live-caught 2026-08-26 (gdUnit4 full regression sweep): an entity
		# killed via a manually-invoked pass (e.g. a test calling
		# _pass1_damage() in isolation, without the full Pass1b-4 cascade
		# that a real _physics_process() tick always runs together) can have
		# its queue_free() complete before Pass 3's rebuild ever removes it
		# from active_monsters -- merely reading .lifecycle_state on an
		# actually-freed object throws "Invalid access... on a base object of
		# type 'previously freed'", so the DEAD check itself must be guarded
		# by is_instance_valid() first, mirroring ADR-0007's established
		# "is_instance_valid() is the first statement" convention (there
		# applied to `self` after an await; here to an iterated collection
		# entry that may have outlived its own removal).
		if not is_instance_valid(entity):
			continue
		if entity.lifecycle_state == MonsterEntity.State.DEAD:
			continue
		_tick_dot_instances(entity, delta)
		if entity.lifecycle_state == MonsterEntity.State.DEAD:
			continue  # a DoT tick just killed this entity — skip its slow decay too
		_decay_slow_instances(entity, delta)
		# Skill secondary effects (2026-10-07): stun and armor-shred timers.
		if entity.stun_remaining > 0.0:
			entity.stun_remaining = maxf(0.0, entity.stun_remaining - delta)
		if entity.blocked_remaining > 0.0:
			entity.blocked_remaining = maxf(0.0, entity.blocked_remaining - delta)
		if entity.taunt_remaining > 0.0:
			entity.taunt_remaining = maxf(0.0, entity.taunt_remaining - delta)
		if entity.vulnerability_remaining > 0.0:
			entity.vulnerability_remaining = maxf(0.0, entity.vulnerability_remaining - delta)


func _tick_dot_instances(entity: MonsterEntity, delta: float) -> void:
	if entity.active_status_effects.is_empty():
		return
	var i: int = entity.active_status_effects.size() - 1
	while i >= 0:
		var effect: ActiveStatusEffect = entity.active_status_effects[i]
		effect.tick_interval_remaining -= delta
		if effect.tick_interval_remaining <= 0.0:
			effect.tick_interval_remaining += STATUS_TICK_INTERVAL
			effect.ticks_remaining -= 1
			if effect.tick_damage >= 0.5 and not entity.burrowed and entity.lifecycle_state == MonsterEntity.State.ACTIVE:
				_show_damage_number(entity, effect.tick_damage, false, StringName(effect.effect_type), 0, true)
			if _apply_status_damage(entity, effect.tick_damage, effect.source, effect.source_tower_id):
				return
		if effect.ticks_remaining <= 0:
			entity.active_status_effects.remove_at(i)
		i -= 1


## 1 + the monster's live armor-shred bonus (1.0 when not shredded).
func _vulnerability_multiplier(entity: MonsterEntity) -> float:
	return 1.0 + entity.vulnerability_bonus if entity.vulnerability_remaining > 0.0 else 1.0


## Shielded affix: drains the ward first and returns what is left for HP.
## Updates the bubble and plays the break burst when the ward runs out.
func _absorb_with_shield(entity: MonsterEntity, amount: float) -> float:
	if entity.shield_hp <= 0.0:
		return amount
	var soaked: float = minf(entity.shield_hp, amount)
	entity.shield_hp -= soaked
	if entity.monster_instance != null:
		var full: float = entity.scaled_hp * AFFIX_SHIELD_FRACTION
		entity.monster_instance.set_shield_fraction(entity.shield_hp / full if full > 0.0 else 0.0)
		if entity.shield_hp <= 0.0:
			entity.monster_instance.play_shield_break()
	return amount - soaked


## Keep the ward's existing direct-hit rule. DoT and reaction damage bypass
## it. Only effective health loss changes kill ownership or earns lifesteal.
func _remove_hp(entity: MonsterEntity, amount: float, source: StringName, tower_id: int,
		direct: bool) -> float:
	var incoming: float = maxf(0.0, amount * _vulnerability_multiplier(entity))
	if direct and incoming > 0.0:
		incoming = _absorb_with_shield(entity, incoming)
	var lost: float = minf(incoming, entity.current_hp)
	if lost <= 0.0:
		return 0.0
	entity.current_hp -= lost
	entity.last_hit_source = source
	entity.last_hit_tower_id = tower_id if source == &"tower" else -1
	return lost


## Damage and status paths share the same death, boss and surviving HP rules.
func _finish_damage(entity: MonsterEntity, lost: float) -> bool:
	if entity.current_hp <= 0.0:
		_pending_absorbed.erase(entity.entity_id)
		_emit_death(entity, entity.last_hit_source)
		return true
	_after_hp_drop(entity)
	var previous: float = _pending_absorbed.get(entity.entity_id, 0.0)
	_pending_absorbed[entity.entity_id] = previous + lost
	return false


func _apply_status_damage(entity: MonsterEntity, amount: float, source: StringName,
		tower_id: int = -1) -> bool:
	if not is_instance_valid(entity) or entity.lifecycle_state != MonsterEntity.State.ACTIVE:
		return false
	var lost: float = _remove_hp(entity, amount, source, tower_id, false)
	return lost > 0.0 and _finish_damage(entity, lost)


func _decay_slow_instances(entity: MonsterEntity, delta: float) -> void:
	if entity.active_slow_effects.is_empty():
		return
	var i: int = entity.active_slow_effects.size() - 1
	while i >= 0:
		var slow: ActiveSlowEffect = entity.active_slow_effects[i]
		slow.remaining_duration -= delta
		if slow.remaining_duration <= 0.0:
			entity.active_slow_effects.remove_at(i)
		i -= 1

# ---------------------------------------------------------------------------
# Pass 2 — BOSS Logic
# ---------------------------------------------------------------------------

## Reward share of a phase 2 summon: the adds are the boss's tools, not a second
## wave, so they pay half of a normal spawn's XP and drops.
const PHASE_SUMMON_REWARD_MULT: float = 0.5


## Seconds between attack sequences: the resource's interval, shortened in phase 2.
func _attack_interval(entity: MonsterEntity) -> float:
	if entity.boss_phase >= 2:
		return entity.resource.base_attack_interval * entity.resource.phase2_attack_interval_mult
	return entity.resource.base_attack_interval


## Bookkeeping after a monster lost HP and lived: bosses and captains update
## the top bar and check their half-health turn.
func _after_hp_drop(entity: MonsterEntity) -> void:
	if entity.resource.tier == 2:
		GEventBus.boss_hp_changed.emit(entity.entity_id, entity.current_hp, entity.scaled_hp)
		_check_boss_phase(entity)
	elif entity.is_captain():
		GEventBus.boss_hp_changed.emit(entity.entity_id, entity.current_hp, entity.scaled_hp)
		_check_second_wind(entity)


## Captains: the first time a living captain drops to
## CAPTAIN_SECOND_WIND_FRACTION of its max HP it gains a second, different
## affix that works at once. Runs once per captain.
func _check_second_wind(entity: MonsterEntity) -> void:
	if entity.second_affix != &"" or entity.current_hp > entity.scaled_hp * CAPTAIN_SECOND_WIND_FRACTION:
		return
	entity.second_affix = _roll_captain_affix(entity.affix)
	if entity.second_affix == &"swift":
		entity.scaled_speed *= AFFIX_SWIFT_SPEED_MULT
	elif entity.second_affix == &"shielded":
		entity.shield_hp = entity.scaled_hp * AFFIX_SHIELD_FRACTION
	if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
		entity.monster_instance.set_second_affix(entity.second_affix)
		if entity.second_affix == &"shielded":
			entity.monster_instance.set_shield_fraction(1.0)
	GEventBus.captain_second_wind.emit(entity.entity_id, entity.captain_name_key, entity.second_affix)


## Boss phases: the first time a living BOSS with a phase 2 drops to
## phase2_hp_fraction of its max HP it enters phase 2 (enrage via
## _effective_speed/_attack_interval), summons its adds where it stands and
## announces it on boss_phase_changed. Runs once per boss.
func _check_boss_phase(entity: MonsterEntity) -> void:
	var res: MonsterResource = entity.resource
	if entity.boss_phase >= 2 or res.phase2_hp_fraction <= 0.0:
		return
	if entity.current_hp > entity.scaled_hp * res.phase2_hp_fraction:
		return
	entity.boss_phase = 2
	if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
		entity.monster_instance.set_enraged()
	if res.phase2_summon_id != &"" and res.phase2_summon_count > 0:
		_queue_split(entity, res.phase2_summon_id, res.phase2_summon_count, {
			"reward_scalar": entity.spawn_wave_reward_scalar * PHASE_SUMMON_REWARD_MULT,
			"spread": SUMMON_SPREAD_PX,
		})
	GEventBus.boss_phase_changed.emit(entity.entity_id, res.monster_id, 2, entity.global_position)

func _pass2_boss_logic(delta: float) -> void:
	for entity in active_monsters:
		# See _pass1b_status_effects()'s identical guard for the full
		# rationale (live-caught 2026-08-26).
		if not is_instance_valid(entity):
			continue
		if entity.lifecycle_state == MonsterEntity.State.DEAD:
			continue
		if entity.resource.tier != 2:
			continue
		if entity.stun_remaining > 0.0 or entity.burrowed:
			continue  # stunned or underground: scans, prepares and wind-ups freeze where they are
		if entity.wrath_remaining > 0.0:
			continue  # its Wrath is the only attack in flight
		# Step 1: decrement scan throttle (if > 0), then check scan
		if entity.boss_scan_frames_remaining > 0:
			entity.boss_scan_frames_remaining -= 1
		if entity.boss_scan_frames_remaining <= 0:
			_boss_execute_scan(entity)
			entity.boss_scan_frames_remaining = BOSS_SCAN_INTERVAL_FRAMES
		# Step 2: wind-up countdown, fires when it runs out (the epsilon absorbs
		# float drift from whole-frame wind-ups)
		if entity.boss_attack_prepare_remaining > 0.0:
			entity.boss_attack_prepare_remaining -= delta
			if entity.boss_attack_prepare_remaining <= 0.0001:
				entity.boss_attack_prepare_remaining = 0.0
				if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
					entity.monster_instance.play_attack()
					entity.monster_instance.end_tower_mark(true)
				GEventBus.boss_tower_attack_attempted.emit(
						entity.entity_id,
						entity.boss_locked_target_id,
						entity.resource.base_damage,
						entity.wave_index)
				# The wind-up comes out of the interval, so the longer warning
				# doesn't slow the boss's strike rate.
				entity.boss_attack_cooldown_remaining = maxf(0.0,
						_attack_interval(entity) - _tower_windup_seconds(entity))
				entity.boss_locked_target_id = -1
		# Step 3: tick cooldown
		entity.boss_attack_cooldown_remaining = maxf(0.0, entity.boss_attack_cooldown_remaining - delta)


func _boss_execute_scan(entity: MonsterEntity) -> void:
	# Do not query the grid during recovery or retarget a telegraphed attack (a monster
	# has at most one wind-up, tower or Hero: hero-damage spec §4.2).
	if entity.boss_attack_cooldown_remaining > 0.0 or entity.boss_attack_prepare_remaining > 0.0 \
			or entity.hero_windup_remaining > 0.0 or entity.siege_windup_remaining > 0.0:
		return
	var towers: Array[int] = []
	if entity.taunt_remaining <= 0.0:  # taunted: only the Hero will do
		towers = _towers_in_reach(entity, entity.resource.boss_attack_range_cells)
	var hero_in_range: bool = _hero_in_range(entity)
	if towers.is_empty() and not hero_in_range:
		return
	# Closest target wins, with a tower's distance divided by its threat (ranks, boosts and
	# overcharge draw the boss). Ties go to the tower, and to the closest one.
	var best: int = -1
	var best_cost: float = INF
	for id: int in towers:
		var threat: float = tower_threat_source.call(id) if tower_threat_source.is_valid() else 1.0
		var cost: float = entity.global_position.distance_to(_grid.get_tower_center(id)) / maxf(1.0, threat)
		if cost < best_cost:
			best = id
			best_cost = cost
	if hero_in_range and (best == -1 or _hero_distance(entity) < best_cost):
		_begin_hero_windup(entity)
		return
	_begin_tower_windup(entity, best)


## Seconds a boss winds up a blow at a tower: the same as its Hero wind-up.
func _tower_windup_seconds(entity: MonsterEntity) -> float:
	return maxf(entity.resource.hero_attack_windup_seconds, BOSS_ATTACK_PREPARE_MIN_SECONDS)


## Locks `tower_id` and starts the wind-up; _sync_tower_mark draws the red
## marking under it until the blow lands or a stun breaks it.
func _begin_tower_windup(entity: MonsterEntity, tower_id: int) -> void:
	entity.boss_attack_prepare_remaining = _tower_windup_seconds(entity)
	entity.boss_locked_target_id = tower_id
	GEventBus.monster_tower_attack_winding_up.emit.call_deferred(
			entity.entity_id, tower_id, entity.boss_attack_prepare_remaining)


## Boss attack warnings (2026-12-23): a stun during the wind-up of a blow at a
## tower (boss blow or siege slam) breaks it. Nothing lands and the full
## interval has to run again.
func _break_tower_windup(entity: MonsterEntity) -> void:
	if entity.boss_attack_prepare_remaining <= 0.0 and entity.siege_windup_remaining <= 0.0:
		return
	if entity.boss_attack_prepare_remaining > 0.0:
		entity.boss_attack_prepare_remaining = 0.0
		entity.boss_locked_target_id = -1
		entity.boss_attack_cooldown_remaining = _attack_interval(entity)
	if entity.siege_windup_remaining > 0.0:
		entity.siege_windup_remaining = 0.0
		entity.siege_target_id = -1
		entity.siege_cooldown_remaining = entity.resource.siege_interval_seconds
	if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
		entity.monster_instance.end_tower_mark(false)
	GEventBus.monster_feat.emit(&"blow_broken", entity.global_position)


## Towers whose square centre lies within `reach_cells` of the monster (WorldRange), closest
## first. The cell query is only a cheap superset: one extra cell of slack covers the
## monster's lane offset and an off-grid tower's rounding.
func _towers_in_reach(entity: MonsterEntity, reach_cells: float) -> Array[int]:
	var slack: int = ceili(WorldRange.radius_px(reach_cells) / CELL_SIZE + 1.0)
	var pos: Vector2 = entity.global_position
	var result: Array[int] = []
	for id: int in _grid.get_towers_in_range(_grid.world_to_cell(pos), slack):
		if WorldRange.within(pos, _grid.get_tower_center(id), reach_cells):
			result.append(id)
	result.sort_custom(func(a: int, b: int) -> bool:
		var da: float = pos.distance_squared_to(_grid.get_tower_center(a))
		var db: float = pos.distance_squared_to(_grid.get_tower_center(b))
		return da < db or (da == db and a < b))
	return result

# ---------------------------------------------------------------------------
# Pass 2b — Hero attacks (hero-damage spec §4.2)
# ---------------------------------------------------------------------------

func _on_hero_position_changed(grid_position: Vector2i) -> void:
	_hero_cell = grid_position


func _on_hero_died() -> void:
	_hero_alive = false
	# Untyped loop variable on purpose: a typed one errors on an already-freed entity, so the
	# is_instance_valid() guard must run first (same rationale as _pass1b_status_effects).
	for entity in active_monsters:
		if not is_instance_valid(entity):
			continue
		entity.hero_windup_remaining = 0.0
		entity.taunt_remaining = 0.0
		if entity.boss_locked_target_id == HERO_TARGET_ID:
			entity.boss_locked_target_id = -1
		# The visual sync pass stops with the mission on DEFEAT, so clear the telegraph here or a
		# monster that was mid wind-up would keep a frozen outline behind the outcome panel.
		if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
			entity.monster_instance.clear_windup_telegraph()
			entity.monster_instance.clear_tower_mark()


## True when the Hero can currently be targeted: alive and its cell is known.
func _hero_targetable() -> bool:
	return _hero_alive and _hero_cell.x >= 0 and _hero_cell.y >= 0


## World position of a live monster, or Vector2.INF when the id is unknown or freed. Lets
## presentation (HeroFeedback) resolve a damage source without touching private state.
func get_monster_world_position(entity_id: int) -> Vector2:
	var entity: MonsterEntity = _entity_lookup.get(entity_id) as MonsterEntity
	if entity == null or not is_instance_valid(entity):
		return Vector2.INF
	return entity.global_position


## The share of its health a live monster has left; 1 for an unknown id.
## TowerSystem gets this as monster_health_source.
func get_monster_health_share(entity_id: int) -> float:
	var entity: MonsterEntity = _live_entity(entity_id)
	return entity.current_hp / entity.scaled_hp if entity != null and entity.scaled_hp > 0.0 else 1.0


## The last `distance_px` of road a live monster walked, along the middle of the
## lane from where it stands back towards its spawn; empty for an unknown id.
## TowerSystem gets this as monster_trail_source.
## Example: 2 cells into a straight lane, 320.0 -> [its spot, ..., the spawn]
func get_monster_trail(entity_id: int, distance_px: float) -> PackedVector2Array:
	var entity: MonsterEntity = _live_entity(entity_id)
	var points := PackedVector2Array()
	if entity == null:
		return points
	points.append(entity.path_anchor)
	var left: float = distance_px
	for i: int in range(mini(entity.path_step_index, entity.current_path.size()) - 1, -2, -1):
		var next: Vector2 = _route_point(entity, i)
		var stretch: float = points[-1].distance_to(next)
		if stretch <= 0.0:
			continue
		points.append(points[-1].move_toward(next, left))
		left -= stretch
		if left <= 0.0:
			break
	return points


## Where a live monster will be `seconds` from now if it keeps walking its
## route at its current effective speed (slows, stuns, haste and wading
## included), or Vector2.INF when the id is unknown or freed. Walks the route
## anchor along the remaining cell-centre path and keeps the monster's current
## sideways lane offset; at the end of the route it stops on the goal.
## Lobbed tower shots aim here so they land on fast monsters
## (backlog 2026-12-14, "projectiles lead moving targets").
## Example: a 2 cells/s monster on a straight lane, 0.5 s ahead -> 1 cell further on.
func predict_monster_world_position(entity_id: int, seconds: float) -> Vector2:
	var entity: MonsterEntity = _entity_lookup.get(entity_id) as MonsterEntity
	if entity == null or not is_instance_valid(entity):
		return Vector2.INF
	var path: Array[Vector2i] = entity.current_path
	var step: int = entity.path_step_index
	if path.is_empty() or step >= path.size() or seconds <= 0.0:
		return entity.global_position
	var offset: Vector2 = entity.global_position - entity.path_anchor
	var point: Vector2 = entity.path_anchor
	var budget: float = _effective_speed(entity) * CELL_SIZE * seconds
	while budget > 0.0 and step < path.size():
		var next: Vector2 = _grid.cell_to_world(path[step])
		var dist: float = point.distance_to(next)
		if budget >= dist:
			point = next
			budget -= dist
			step += 1
		else:
			point += point.direction_to(next) * budget
			budget = 0.0
	return point + offset


## Max HP (scaled_hp) of a live monster, or 0.0 when the id is unknown or freed. Lets
## presentation (ImpactFeedback) scale hit feel by the share of HP a hit removed.
func get_monster_max_hp(entity_id: int) -> float:
	var entity: MonsterEntity = _entity_lookup.get(entity_id) as MonsterEntity
	if entity == null or not is_instance_valid(entity):
		return 0.0
	return entity.scaled_hp


## World distance from the monster to the Hero (INF when the Hero is not targetable).
func _hero_distance(entity: MonsterEntity) -> float:
	var hero: Vector2 = _hero_world_position()
	return INF if hero == Vector2.INF else entity.global_position.distance_to(hero)


func _hero_in_range(entity: MonsterEntity) -> bool:
	return _hero_distance(entity) <= WorldRange.radius_px(entity.resource.boss_attack_range_cells)


## The Hero's world position for range checks, or Vector2.INF when it cannot be targeted.
## Prefers the injected live position; falls back to the centre of the cached cell.
func _hero_world_position() -> Vector2:
	if not _hero_targetable():
		return Vector2.INF
	if hero_position_source.is_valid():
		var live: Vector2 = hero_position_source.call()
		if live != Vector2.INF:
			return live
	return _grid.cell_to_world(_hero_cell)


## Locks the Hero and starts the seconds-based wind-up; announces it for presentation/audio.
## `monster_hero_attack_winding_up` is emitted DEFERRED (ADR-0001 Rule 2, physics caller) because its
## only intended subscriber is presentation, which mutates the scene tree; `hero_incoming_damage`
## stays synchronous because Damage & Status already defers its own work by a frame.
func _begin_hero_windup(entity: MonsterEntity) -> void:
	entity.boss_locked_target_id = HERO_TARGET_ID
	entity.hero_windup_remaining = entity.resource.hero_attack_windup_seconds
	GEventBus.monster_hero_attack_winding_up.emit.call_deferred(entity.entity_id, entity.resource.hero_attack_windup_seconds)


## Counts the wind-up down; at 0 the cooldown restarts, the lock clears, and the hit lands only if
## the Hero is STILL in range (otherwise a whiff: no damage, no event, cooldown still spent), and
## announces the outcome through the deferred `monster_hero_attack_resolved`.
func _hero_windup_tick(entity: MonsterEntity, delta: float) -> void:
	entity.hero_windup_remaining -= delta
	if entity.hero_windup_remaining > 0.0:
		return
	entity.hero_windup_remaining = 0.0
	entity.boss_locked_target_id = -1
	entity.boss_attack_cooldown_remaining = _attack_interval(entity)
	var hit: bool = _hero_in_range(entity) and not _hero_dodges(entity)
	if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
		entity.monster_instance.play_windup_resolved(hit)
	GEventBus.monster_hero_attack_resolved.emit.call_deferred(entity.entity_id, hit)
	if not hit:
		return
	var ev := HeroIncomingDamageEvent.new()
	ev.amount = entity.resource.base_damage
	ev.damage_type = "physical"
	ev.source_type = 0
	ev.source_entity_id = entity.entity_id
	GEventBus.hero_incoming_damage.emit(ev)
	if entity.has_affix(&"vampiric"):
		_vampiric_drain(entity)


## True when a blow about to land passes through the Hero's dodge roll;
## announces it (deferred: physics caller).
func _hero_dodges(entity: MonsterEntity) -> bool:
	if not hero_invulnerable_source.is_valid() or not hero_invulnerable_source.call():
		return false
	GEventBus.hero_dodged_blow.emit.call_deferred(entity.entity_id)
	return true


## Vampiric affix: a hit that lands on the Hero heals the elite by
## AFFIX_VAMPIRIC_HEAL_FRACTION of its max HP (capped at max) and plays the
## crimson drain on its body. Whiffs heal nothing.
func _vampiric_drain(entity: MonsterEntity) -> void:
	entity.current_hp = minf(entity.scaled_hp,
			entity.current_hp + entity.scaled_hp * AFFIX_VAMPIRIC_HEAL_FRACTION)
	if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
		entity.monster_instance.play_vampiric_drain()


## ELITE scan: locks the Hero when the cooldown is clear, no wind-up is in flight, and the Hero is
## in range. Elites never target towers.
func _elite_scan(entity: MonsterEntity) -> void:
	if entity.boss_attack_cooldown_remaining > 0.0 or entity.hero_windup_remaining > 0.0:
		return
	if _hero_in_range(entity):
		_begin_hero_windup(entity)


## Runs after the boss pass. Handles Hero wind-ups for every attack-capable monster and the full
## scan/cooldown loop for ELITEs (bosses scan and tick their cooldown in _pass2_boss_logic).
## Order mirrors the boss pass: scan (elites only, when idle), then tick any wind-up in the SAME
## frame it started, then tick the elite cooldown. Untyped loop variable on purpose (see
## _on_hero_died): the is_instance_valid() guard must run before any member access.
func _pass2b_hero_attacks(delta: float) -> void:
	for entity in active_monsters:
		if not is_instance_valid(entity):
			continue
		if entity.lifecycle_state == MonsterEntity.State.DEAD:
			continue
		if entity.resource.tier < 1 or entity.resource.base_damage <= 0.0:
			continue
		if entity.stun_remaining > 0.0 or entity.swallowed_remaining > 0.0:
			continue  # stunned: Hero wind-ups freeze (resume when the stun ends)
		if entity.resource.tier == 1 and entity.hero_windup_remaining <= 0.0:
			if entity.boss_scan_frames_remaining > 0:
				entity.boss_scan_frames_remaining -= 1
			if entity.boss_scan_frames_remaining <= 0:
				_elite_scan(entity)
				entity.boss_scan_frames_remaining = BOSS_SCAN_INTERVAL_FRAMES
		if entity.hero_windup_remaining > 0.0:
			_hero_windup_tick(entity, delta)
		if entity.resource.tier == 1:
			entity.boss_attack_cooldown_remaining = maxf(0.0, entity.boss_attack_cooldown_remaining - delta)

# ---------------------------------------------------------------------------
# Pass 3 — Movement
# ---------------------------------------------------------------------------

func _pass3_movement(delta: float) -> void:
	_tick_walls(delta)
	for entity in active_monsters:
		# See _pass1b_status_effects()'s identical guard for the full
		# rationale (live-caught 2026-08-26).
		if not is_instance_valid(entity):
			continue
		if entity.lifecycle_state != MonsterEntity.State.ACTIVE:
			continue
		_advance_entity(entity, delta)
	# Swap-buffer rebuild: no heap allocation, combined filter + lookup rebuild in one pass.
	_active_monsters_next.clear()
	combat_registry.invalidate_positions()
	_entity_lookup.clear()
	for e: MonsterEntity in active_monsters:
		# An invalid entry is dropped here too -- never carried into the
		# rebuilt array (same guard, see above).
		if not is_instance_valid(e):
			continue
		if e.lifecycle_state == MonsterEntity.State.ACTIVE:
			_active_monsters_next.append(e)
			_entity_lookup[e.entity_id] = e
	# SPAWNING entities (no path yet) remain damage-eligible — re-add to lookup.
	for e: MonsterEntity in spawning_entities:
		_entity_lookup[e.entity_id] = e
	var _swap := active_monsters
	active_monsters = _active_monsters_next
	_active_monsters_next = _swap


func _advance_entity(entity: MonsterEntity, delta: float) -> void:
	# Convert cells/sec to world-units/sec using CELL_SIZE. Reads effective
	# speed (scaled_speed x active slow multipliers, Formula D6) fresh every
	# frame — scaled_speed itself is never mutated (stays immutable per ADR-0006).
	# The anchor walks the exact cell-centre route; global_position follows it
	# through _sync_flow_position() once the step loop is done.
	var budget: float = _effective_speed(entity) * CELL_SIZE * delta
	if entity.path_step_index < entity.current_path.size():
		budget = _room_before_walls(entity, budget, delta)
	while budget > 0.0 and entity.path_step_index < entity.current_path.size():
		var target_world: Vector2 = _grid.cell_to_world(entity.current_path[entity.path_step_index])
		var dist: float = entity.path_anchor.distance_to(target_world)
		if budget >= dist - PATH_ARRIVAL_THRESHOLD:
			# Arrived at this step
			entity.path_anchor = target_world
			GEventBus.monster_cell_entered.emit(entity.entity_id,
					entity.current_path[entity.path_step_index], entity.path_step_index)
			entity.path_step_index += 1
			budget -= maxf(0.0, dist)
			if entity.path_step_index >= entity.current_path.size():
				# Reached GOAL — only BREACHED if still ACTIVE (not killed this frame)
				if entity.lifecycle_state == MonsterEntity.State.ACTIVE:
					if entity.resource.is_thief() and not entity.fleeing and _begin_flee(entity):
						break
					if entity.fleeing and entity.carried_gold > 0:
						GEventBus.thief_escaped.emit(entity.entity_id, entity.carried_gold, entity.global_position)
					entity.lifecycle_state = MonsterEntity.State.BREACHED
					GEventBus.gate_reached.emit(entity.current_path.back(), entity.resource.tier,
							entity.affix == AFFIX_SWARMLING)
					GEventBus.monster_breached.emit(entity.entity_id,
							entity.resource.monster_id, entity.resource.tier)
					if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
						entity.monster_instance.play_breach()
					entity.queue_free()
				return
		else:
			var dir: Vector2 = entity.path_anchor.direction_to(target_world)
			entity.path_anchor += dir * budget
			budget = 0.0
	_sync_flow_position(entity)


## Thief at the gate (2026-12-16): grabs min(steal_gold, mission gold) and
## turns round to run its route back to where it came from. Returns false
## (and changes nothing) when there is no gold to take, so the caller breaches
## it like any other monster.
## Example: a Cutpurse (steal 15) reaching the gate with 40 gold in the
## purse takes 15 (40 -> 25) and runs back; with 6 gold it takes all 6.
func _begin_flee(entity: MonsterEntity) -> bool:
	var stolen: int = mini(entity.resource.steal_gold, GMissionEconomy.get_gold_balance())
	if stolen <= 0:
		return false
	entity.carried_gold = stolen
	entity.fleeing = true
	var path: Array[Vector2i] = entity.current_path
	var back: Array[Vector2i] = []
	for i: int in range(path.size() - 2, -1, -1):
		back.append(path[i])
	var origin_cell: Vector2i = _grid.world_to_cell(entity.route_origin)
	if back.is_empty() or back[back.size() - 1] != origin_cell:
		back.append(origin_cell)
	entity.route_origin = entity.path_anchor
	entity.current_path = back
	entity.path_step_index = 0
	GEventBus.resources_changed.emit(-stolen, THIEF_STOLE_SOURCE)
	GEventBus.gold_stolen.emit(entity.entity_id, stolen, entity.global_position)
	if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
		entity.monster_instance.set_carried_gold(stolen)
	return true


## Free-flow movement (ADR-0006 amendment 2026-11-04): derives the monster's
## world position from its route anchor. Within corner_radius of a turn the
## position follows a quadratic Bezier through the corner cell (entry edge
## midpoint, cell centre, exit edge midpoint), so it never leaves the corner
## cell; then it is pushed sideways by the monster's lane offset. The rounding
## is applied as a delta on top of the anchor, so an anchor that sits slightly
## off the centre line (a split child) still moves continuously.
##
## Example: a monster 0.25 cells before a right-angle turn sits at
## Bezier t = 0.25, a quarter of the way round the curve, not on the sharp corner.
func _sync_flow_position(entity: MonsterEntity) -> void:
	combat_registry.invalidate_positions()
	var path: Array[Vector2i] = entity.current_path
	var n: int = path.size()
	if n == 0 or entity.path_step_index >= n:
		entity.global_position = entity.path_anchor
		return
	var k: int = entity.path_step_index
	var anchor: Vector2 = entity.path_anchor
	var next: Vector2 = _grid.cell_to_world(path[k])
	var d_next: float = anchor.distance_to(next)
	var prev: Vector2 = _route_point(entity, k - 1)
	var seg_dir: Vector2
	if next != prev:
		seg_dir = prev.direction_to(next)
	elif d_next > 0.001:
		seg_dir = anchor.direction_to(next)
	elif k + 1 < n:
		seg_dir = next.direction_to(_grid.cell_to_world(path[k + 1]))
	else:
		seg_dir = Vector2.ZERO
	var tangent: Vector2 = seg_dir
	var rounding := Vector2.ZERO
	var r: float = corner_radius_cells * CELL_SIZE
	if r > 0.0 and seg_dir != Vector2.ZERO:
		if d_next < r and k + 1 < n:
			var out_dir: Vector2 = next.direction_to(_grid.cell_to_world(path[k + 1]))
			if seg_dir.dot(out_dir) < 0.999:
				var t: float = 0.5 * (1.0 - d_next / r)
				rounding = _corner_point(next, seg_dir, out_dir, r, t) - (next - seg_dir * d_next)
				tangent = ((1.0 - t) * seg_dir + t * out_dir).normalized()
		elif k >= 1:
			var d_prev: float = anchor.distance_to(prev)
			if d_prev < r:
				var in_dir: Vector2 = _route_point(entity, k - 2).direction_to(prev)
				if in_dir != Vector2.ZERO and in_dir.dot(seg_dir) < 0.999:
					var t: float = 0.5 + 0.5 * d_prev / r
					rounding = _corner_point(prev, in_dir, seg_dir, r, t) - (prev + seg_dir * d_prev)
					tangent = ((1.0 - t) * in_dir + t * seg_dir).normalized()
	var spread: float = minf(lane_spread_cells, corner_radius_cells * LANE_SPREAD_CORNER_RATIO) * CELL_SIZE
	var side := Vector2(-tangent.y, tangent.x) * entity.lane_offset * spread
	entity.global_position = anchor + rounding + side


## World position of route step `i`; step -1 is the route origin (spawn).
func _route_point(entity: MonsterEntity, i: int) -> Vector2:
	return entity.route_origin if i < 0 else _grid.cell_to_world(entity.current_path[i])


## Quadratic Bezier round a corner at `vertex`: P0 = vertex - in*r,
## P1 = vertex, P2 = vertex + out*r, evaluated at t in [0, 1].
static func _corner_point(vertex: Vector2, in_dir: Vector2, out_dir: Vector2, r: float, t: float) -> Vector2:
	var u: float = 1.0 - t
	return vertex + r * (t * t * out_dir - u * u * in_dir)


## Deterministic lane offset in [-1, 1) for an entity id. Bosses walk the centre line.
static func lane_offset_for(entity_id: int, tier: int) -> float:
	if tier == 2:
		return 0.0
	return fposmod(float(entity_id) * LANE_OFFSET_STEP, 1.0) * 2.0 - 1.0

# ---------------------------------------------------------------------------
# Pass 3c — Visual Sync
# ---------------------------------------------------------------------------

## Drives each still-ACTIVE monster's 2D presentation once per frame from
## MonsterManager's centralized _physics_process() (ADR-0006: no per-monster
## _process): wind-up telegraph, sprite animation clip and status pips.
## Iterates active_monsters after Pass 3 has dropped BREACHED/DEAD entities.
## (The ADR-0038 3D swarm renderer this pass also used to feed was removed
## 2026-11-05 when the presentation was locked to HD-2D.)
## Active statuses as a MonsterInstance.STATUS_ORDER bitmask (burn, poison,
## bleed, slow, stun, shred, haste, guard, chill, taunt). A frost slow (no zone
## source, see _is_chilled) sets chill; a path-trap zone slow sets slow.
## Allocation-free; called per monster per frame.
static func status_bits_for(entity: MonsterEntity) -> int:
	var bits: int = 0
	for effect: ActiveStatusEffect in entity.active_status_effects:
		match effect.effect_type:
			"burn":
				bits |= 1
			"poison":
				bits |= 2
			"bleed":
				bits |= 4
	for slow: ActiveSlowEffect in entity.active_slow_effects:
		bits |= 256 if slow.source == &"" else 8
	if entity.stun_remaining > 0.0:
		bits |= 16
	if entity.vulnerability_remaining > 0.0:
		bits |= 32
	if entity.haste_remaining > 0.0:
		bits |= 64
	if entity.guard_reduction > 0.0:
		bits |= 128
	if entity.taunt_remaining > 0.0:
		bits |= 512
	return bits


## Where name tags overlap only the most important stays: bosses, then captains, then
## whoever came first. A hidden one returns once it has a little room to spare.
func _declutter_tags() -> void:
	var kept: Array[Rect2] = []
	for rank: int in [3, 2, 1]:
		for entity: MonsterEntity in active_monsters:
			if not is_instance_valid(entity) or not is_instance_valid(entity.monster_instance) \
					or entity.monster_instance.tag_rank() != rank:
				continue
			var body: MonsterInstance = entity.monster_instance
			var rect: Rect2 = body.tag_rect()
			var tested: Rect2 = rect.grow(TAG_ROOM_PX if body.is_tag_covered() else -TAG_ROOM_PX)
			var covered: bool = rank < 3 and kept.any(func(other: Rect2) -> bool: return other.intersects(tested))
			body.set_tag_covered(covered)
			if not covered:
				kept.append(rect)


func _pass3c_visual_sync(delta: float) -> void:
	_tag_check_in -= delta
	if _tag_check_in <= 0.0:
		_tag_check_in = TAG_CHECK_SECONDS
		_declutter_tags()
	for entity: MonsterEntity in active_monsters:
		# See _pass1b_status_effects()'s identical guard for the full
		# rationale (live-caught 2026-08-26).
		if not is_instance_valid(entity):
			continue
		_sync_windup_telegraph(entity, delta)
		_sync_tower_mark(entity, delta)
		_sync_wrath(entity, delta)
		# 2026-10-07: the visible 2D sprite plays its sheet's walk/idle/prepare
		# clips (MonsterInstance.advance_animation), driven from this pass so
		# monsters keep no per-instance _process (ADR-0006).
		if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
			entity.monster_instance.look_toward(_hero_world_position() - entity.global_position
					if entity.taunt_remaining > 0.0 and _hero_targetable() else Vector2.ZERO)
			entity.monster_instance.advance_animation(delta,
					entity.boss_attack_prepare_remaining > 0.0 or entity.hero_windup_remaining > 0.0
						or entity.siege_windup_remaining > 0.0 or entity.wrath_remaining > 0.0)
			var bits: int = status_bits_for(entity)
			if bits != entity.status_bits:
				entity.status_bits = bits
				entity.monster_instance.set_statuses(MonsterInstance.statuses_from_bits(bits))
			_sync_guard_visuals(entity)
			if entity.resource.is_healer():
				_sync_heal_visuals(entity)


## Wind-up presentation spec §4.1: feeds the monster's 2D visual from the wind-up state each frame
## (pull model: nothing to clean up if the monster dies or is freed mid-wind-up). The reach outline
## is centered on the monster's grid CELL, the cell the Hero-hit range check is measured from.
func _sync_windup_telegraph(entity: MonsterEntity, delta: float) -> void:
	var inst: MonsterInstance = entity.monster_instance
	if inst == null or not is_instance_valid(inst):
		return
	if entity.hero_windup_remaining <= 0.0:
		inst.clear_windup_telegraph()
		return
	var cell: Vector2i = _grid.world_to_cell(entity.global_position)
	var center_offset: Vector2 = _grid.cell_to_world(cell) - entity.global_position
	inst.set_windup_telegraph(
			MonsterInstance.windup_progress(entity.hero_windup_remaining, entity.resource.hero_attack_windup_seconds),
			entity.resource.boss_attack_range_cells, center_offset, delta)


## Feeds the red ground marking under the tower a blow is about to land on
## (boss blow or siege slam). Pull model like _sync_windup_telegraph.
func _sync_tower_mark(entity: MonsterEntity, delta: float) -> void:
	var inst: MonsterInstance = entity.monster_instance
	if inst == null or not is_instance_valid(inst):
		return
	var tower_id: int = -1
	var progress: float = 0.0
	if entity.siege_windup_remaining > 0.0:
		tower_id = entity.siege_target_id
		progress = MonsterInstance.windup_progress(entity.siege_windup_remaining, SIEGE_HOLD_SECONDS)
	elif entity.boss_attack_prepare_remaining > 0.0:
		tower_id = entity.boss_locked_target_id
		progress = MonsterInstance.windup_progress(
				entity.boss_attack_prepare_remaining, _tower_windup_seconds(entity))
	if tower_id < 0:
		inst.clear_tower_mark()
		return
	var center: Vector2 = _grid.get_tower_center(tower_id)
	if center == Vector2.INF:  # sold or destroyed mid wind-up
		inst.clear_tower_mark()
		return
	inst.set_tower_mark(progress, center, delta)


## Feeds the cracking circle of a boss's Wrath from the wind-up state.
func _sync_wrath(entity: MonsterEntity, delta: float) -> void:
	if entity.wrath_remaining <= 0.0 or not is_instance_valid(entity.monster_instance):
		return
	entity.monster_instance.set_wrath(
			MonsterInstance.windup_progress(entity.wrath_remaining, WRATH_SECONDS),
			WorldRange.radius_px(WRATH_RANGE_CELLS), delta)


# ---------------------------------------------------------------------------
# Pass 4 — Death & Absorbed flush
# ---------------------------------------------------------------------------

## ADR-0033: decides once per frame whether this frame's deaths emit
## individually (monster_died, the common case) or as a single
## monsters_died_batch (when count > DEATH_BATCH_THRESHOLD) — the two
## signals are mutually exclusive per frame, matching event-bus.md
## Formula 2 / AC-10 and the guarantee resource-economy.md/ADR-0017
## already depends on.
##
## Reassigns _pending_deaths to a fresh Array rather than calling .clear()
## on it — GDScript Arrays are reference types, so monsters_died_batch's
## emit(_pending_deaths) hands subscribers a live reference to this same
## array; clearing it in place would retroactively empty whatever any
## subscriber (or a deferred/queued consumer) holds onto, even though the
## signal already "fired" with real data. Reassignment leaves the emitted
## array's contents intact and untouched by future frames.
func _pass4_death_and_absorbed_flush() -> void:
	_spawn_pending_splits()
	if _pending_deaths.size() > DEATH_BATCH_THRESHOLD:
		GEventBus.monsters_died_batch.emit(_pending_deaths)
	else:
		for death_event: MonsterDiedEvent in _pending_deaths:
			GEventBus.monster_died.emit(death_event)
	_pending_deaths = []

	for entity_id: int in _pending_absorbed:
		GEventBus.monster_hp_absorbed.emit(entity_id, int(floor(_pending_absorbed[entity_id] as float)))
	_pending_absorbed.clear()

# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

## Spawns a monster by id. Returns the entity on success, null on failure.
## Tests can call this directly after populating _resource_table and injecting stubs.
## roll_affix: true only for wave spawns (_on_monster_spawn_requested), so
## direct calls (tests, QA drivers) get fixed, affix-free stats.
## swarmling: a tiny swarm member (AFFIX_SWARMLING: SWARMLING_HP_FRACTION of
## the HP, SWARMLING_BODY_SCALE body, reduced reward); never rolls an affix.
## captain_name_key: set on an ELITE, spawns it as a named mini-boss (CAPTAIN_*).
## Example: `manager.spawn_monster(&"spore_skitterling", cell, 5, 1, 1.0, false, true)`
func spawn_monster(monster_id: StringName, spawn_cell: Vector2i, wave_index: int,
		difficulty_tier: int, wave_reward_scalar: float = 1.0, roll_affix: bool = false,
		swarmling: bool = false, captain_name_key: StringName = &"") -> MonsterEntity:
	if not _resource_table.has(monster_id):
		push_error("[MonsterManager] ERROR: Unknown monster_id '%s'. Aborting spawn." % monster_id)
		return null
	if _grid.get_cell_type(spawn_cell) != Grid.CellType.SPAWN:
		push_error("[MonsterManager] ERROR: spawn_cell %s is not a SPAWN cell (type: %d). Aborting." % [
				spawn_cell, _grid.get_cell_type(spawn_cell)])
		return null
	if active_monsters.size() >= MAX_ACTIVE_MONSTERS:
		push_warning("[MonsterManager] WARN: active_monsters at cap (%d). Spawn of '%s' discarded." % [
				MAX_ACTIVE_MONSTERS, monster_id])
		return null
	return _spawn_entity(_resource_table[monster_id] as MonsterResource,
			spawn_cell, wave_index, difficulty_tier, wave_reward_scalar, {}, roll_affix, swarmling,
			captain_name_key)


## Mission events (2026-12-08): spawns a monster at `route[0]` that walks
## `route` to the gate instead of a spawn cell's lane (an ambush pack breaking
## in from the map edge). Same wave scaling as spawn_monster, no affix roll,
## and it springs in from a small size. Returns null on an unknown id, an
## empty route or the active cap.
## Example: `manager.spawn_on_route(&"goblin_runner", route, 4, 1)`
func spawn_on_route(monster_id: StringName, route: Array[Vector2i], wave_index: int,
		difficulty_tier: int, wave_reward_scalar: float = 1.0) -> MonsterEntity:
	if not _resource_table.has(monster_id) or route.is_empty():
		push_warning("[MonsterManager] spawn_on_route: unknown monster '%s' or empty route." % monster_id)
		return null
	if active_monsters.size() >= MAX_ACTIVE_MONSTERS:
		return null
	var start: Vector2 = _grid.cell_to_world(route[0])
	var entity: MonsterEntity = _spawn_entity(_resource_table[monster_id] as MonsterResource,
			route[0], wave_index, difficulty_tier, wave_reward_scalar,
			{"position": start, "origin": start, "path": route.duplicate(), "step": 0})
	if entity != null and entity.monster_instance != null:
		entity.monster_instance.set_body_scale(1.0, true)
	return entity


## Elite affixes (design/quick-specs/elite-affixes-2026-11-04.md): every
## ELITE spawn (not split children) rolls one; STANDARD spawns roll with a
## wave-scaled chance (standard_affix_chance). Swift/Fortified scale the
## spawn stats; Regenerating heals in Pass 2c; Vengeful hastes nearby
## monsters when it dies.
const ELITE_AFFIXES: Array[StringName] = [&"swift", &"fortified", &"regenerating", &"vengeful", &"shielded", &"splitting", &"vampiric"]
const AFFIX_SWIFT_SPEED_MULT: float = 1.25
const AFFIX_FORTIFIED_HP_MULT: float = 1.4
const AFFIX_REGEN_FRACTION_PER_SECOND: float = 0.015
const AFFIX_VENGEFUL_RADIUS_CELLS: int = 2
const AFFIX_VENGEFUL_HASTE_MULT: float = 1.4
const AFFIX_VENGEFUL_HASTE_SECONDS: float = 4.0
## Shielded: a one-time ward worth this share of the elite's max HP that
## soaks direct hits first. DoT ticks bypass it (the counter).
const AFFIX_SHIELD_FRACTION: float = 0.35
## An affixed elite is a harder kill, so it pays more: kill XP and drop
## quantity x this (balance check 2026-11-05).
const AFFIX_REWARD_MULT: float = 1.5
## Splitting affix: on death the elite breaks into this many smaller copies of
## itself, each with this share of its max HP and drawn at this body scale.
const AFFIX_SPLIT_COUNT: int = 2
## Vampiric affix: each hit that lands on the Hero heals this share of the
## elite's max HP. Set against max HP (not the hit's damage) so the drain keeps
## pace with difficulty HP scaling; 15% of a 280 HP troll is 42, about its
## 45 damage hit.
const AFFIX_VAMPIRIC_HEAL_FRACTION: float = 0.15
const AFFIX_SPLIT_HP_FRACTION: float = 0.3
const AFFIX_SPLIT_BODY_SCALE: float = 0.7
## Internal affix marking a Splitting elite's brood: no ring, no tag, never
## splits again, and each kill pays this share of a normal kill.
const AFFIX_SPLITLING: StringName = &"splitling"
const SPLITLING_REWARD_MULT: float = 0.25
## What the fallen leave round a Mire Totem (war-totems spec 2027-01-03).
const MIRE_SLIMELET: StringName = &"bog_slimelet"
## Swarm waves (2026-12-15): internal affix marking a swarm member (a
## WaveSpawnEntry with swarm_count > 0). No ring, no tag, no affix roll; it
## has SWARMLING_HP_FRACTION of the monster's scaled HP, is drawn at
## SWARMLING_BODY_SCALE and pays SWARMLING_REWARD_MULT of a kill. Balance:
## The Broodwarrens wave 5 swaps 4 skitterlings for a swarm of 30, so the
## wave pays 4 + 30 x 0.15 = 8.5 kills (was 8) and holds 4 + 30 x 0.3 = 13
## skitterlings' HP (was 8), in many small bodies that reward splash towers.
const AFFIX_SWARMLING: StringName = &"swarmling"
const SWARMLING_HP_FRACTION: float = 0.3
const SWARMLING_BODY_SCALE: float = 0.6
const SWARMLING_REWARD_MULT: float = 0.15
## Necromancer (2026-12-16): internal affix marking a raised body. Pale green
## ring and "Risen" tag, ghostly tint; it pays RISEN_REWARD_MULT of a kill,
## rolls no lure and leaves no corpse, so every body rises at most once.
const AFFIX_RISEN: StringName = &"risen"
const RISEN_REWARD_MULT: float = 0.25
## How long a body stays raisable after its death, and how many are kept.
const CORPSE_LIFETIME_SECONDS: float = 10.0
const MAX_CORPSES: int = 24
## A necromancer with no body in reach looks again after this long.
const RAISE_RETRY_SECONDS: float = 0.5

## Golden monster (2026-12-20, Queue "Rare golden monster"): from wave
## GOLDEN_FIRST_WAVE on, each STANDARD wave spawn has GOLDEN_CHANCE to turn
## golden instead of rolling an affix, at most one per wave. It runs
## GOLDEN_SPEED_MULT faster with GOLDEN_HP_MULT of the HP, and its kill pays
## GOLDEN_REWARD_MULT XP and drop quantity, and every drop entry is
## guaranteed (ResourceEconomy). Checked with tools/balance/progression_sim.py.
const AFFIX_GOLDEN: StringName = &"golden"
const GOLDEN_FIRST_WAVE: int = 2
const GOLDEN_CHANCE: float = 0.02
const GOLDEN_SPEED_MULT: float = 1.5
const GOLDEN_HP_MULT: float = 0.8
const GOLDEN_REWARD_MULT: float = 4.0

## Captains (2026-12-23, design/quick-specs/captains-2026-12-23.md): a named
## ELITE that anchors a mid-mission wave (WaveSpawnEntry.captain_name_key). It
## is tougher, larger and slower than its kind, always carries an affix from
## CAPTAIN_AFFIXES and gains a second one at half health. No Fortified (its HP
## is already raised) and no Splitting (its death ends the fight). Its kill
## pays CAPTAIN_REWARD_MULT and drops every entry of its table: AFFIX_CAPTAIN
## is only the tag its MonsterDiedEvent carries for that.
const AFFIX_CAPTAIN: StringName = &"captain"
const CAPTAIN_AFFIXES: Array[StringName] = [&"swift", &"regenerating", &"vengeful", &"shielded", &"vampiric"]
const CAPTAIN_HP_MULT: float = 2.2
const CAPTAIN_SPEED_MULT: float = 0.85
const CAPTAIN_BODY_SCALE: float = 1.3
const CAPTAIN_REWARD_MULT: float = 3.0
const CAPTAIN_SECOND_WIND_FRACTION: float = 0.5

## Affix roll source; seed it in tests for a fixed affix.
var affix_rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Golden roll source, kept apart from affix_rng so seeded affix rolls are
## unchanged; seed it (or set its state) in tests.
var golden_rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Wave index that already spawned a golden monster (0 = none yet).
var _golden_wave: int = 0


## True when a fresh wave spawn of `res` in `wave_index` turns golden: STANDARD
## tier, from GOLDEN_FIRST_WAVE, no golden yet this wave, GOLDEN_CHANCE roll.
## Example: `_roll_golden(goblin_runner, 1)` -> false (too early)
func _roll_golden(res: MonsterResource, wave_index: int) -> bool:
	if res.tier != 0 or wave_index < GOLDEN_FIRST_WAVE or wave_index == _golden_wave:
		return false
	if golden_rng.randf() >= GOLDEN_CHANCE:
		return false
	_golden_wave = wave_index
	return true


## Reward multiplier for a kill carrying `affix` (1.0 when none, 0.25 for a
## Splitting elite's brood, 1.5 for a rolled affix).
## Example: `MonsterManager.affix_reward_multiplier(&"shielded")` -> 1.5
static func affix_reward_multiplier(affix: StringName) -> float:
	if affix == &"":
		return 1.0
	if affix == AFFIX_SPLITLING:
		return SPLITLING_REWARD_MULT
	if affix == AFFIX_RISEN:
		return RISEN_REWARD_MULT
	if affix == AFFIX_SWARMLING:
		return SWARMLING_REWARD_MULT
	if affix == AFFIX_GOLDEN:
		return GOLDEN_REWARD_MULT
	if affix == AFFIX_CAPTAIN:
		return CAPTAIN_REWARD_MULT
	return AFFIX_REWARD_MULT


## Menagerie lure chance a death of `entity` rolls: the monster's own chance,
## times SWARMLING_REWARD_MULT for a swarm member (30 swarmlings would
## otherwise roll the lure 30 times).
## Example: `MonsterManager.lure_chance_for(entity)` -> 0.0075 for a swarmling skitterling
static func lure_chance_for(entity: MonsterEntity) -> float:
	var chance: float = entity.resource.menagerie_attraction_drop_chance
	if entity.affix == AFFIX_SWARMLING:
		chance *= SWARMLING_REWARD_MULT
	elif entity.affix == AFFIX_RISEN:
		chance = 0.0  # a raised body was already rolled once when it first died
	return chance


## Regular (STANDARD tier) monsters roll an affix too, with a chance that
## grows with the wave: 0 through wave STANDARD_AFFIX_FIRST_WAVE - 1, then
## STANDARD_AFFIX_CHANCE_PER_WAVE more each wave, capped at
## STANDARD_AFFIX_MAX_CHANCE (wave 3: 4%, wave 5: 12%, wave 8+: 25%).
## Checked with tools/balance/progression_sim.py (affixed kills pay x1.5).
const STANDARD_AFFIX_FIRST_WAVE: int = 3
const STANDARD_AFFIX_CHANCE_PER_WAVE: float = 0.04
const STANDARD_AFFIX_MAX_CHANCE: float = 0.25


## Chance (0..1) that a STANDARD monster spawned in `wave_index` (1-based)
## rolls an affix.
## Example: `MonsterManager.standard_affix_chance(5)` -> 0.12
static func standard_affix_chance(wave_index: int) -> float:
	var waves_in: int = wave_index - STANDARD_AFFIX_FIRST_WAVE + 1
	if waves_in <= 0:
		return 0.0
	return minf(STANDARD_AFFIX_MAX_CHANCE, STANDARD_AFFIX_CHANCE_PER_WAVE * float(waves_in))


## One of CAPTAIN_AFFIXES other than `taken` (the affix it already carries).
func _roll_captain_affix(taken: StringName = &"") -> StringName:
	var pool: Array[StringName] = CAPTAIN_AFFIXES.duplicate()
	pool.erase(taken)
	return pool[affix_rng.randi_range(0, pool.size() - 1)]


## Rolls an affix for a fresh spawn: every ELITE gets one; a STANDARD monster
## gets one with standard_affix_chance(wave_index); bosses and split children
## never do. A monster that already splits on death never rolls Splitting, and
## STANDARD monsters (which never attack the Hero) never roll Vampiric.
func _roll_affix(res: MonsterResource, is_split: bool, wave_index: int = 1) -> StringName:
	if is_split or res.tier == 2:
		return &""
	if res.tier == 0 and affix_rng.randf() >= standard_affix_chance(wave_index) + _twist_affix_chance:
		return &""
	var pool: Array[StringName] = ELITE_AFFIXES.duplicate()
	if res.tier == 0:
		pool.erase(&"vampiric")  # STANDARD monsters never strike the Hero
	if res.is_splitter() or res.is_carrier():
		pool.erase(&"splitting")
	return pool[affix_rng.randi_range(0, pool.size() - 1)]


## Monster HP factor of a difficulty tier. Tiers above Brutal are Ascension ranks:
## Brutal's HP times a per-rank growth.
## Example: tier_hp_multiplier(1) == 1.0; (3) == 1.7; (4) == 1.7 * 1.15
static func tier_hp_multiplier(tier: int) -> float:
	return (1.0 + HP_DIFFICULTY_GROWTH_RATE * float(mini(tier, DifficultyRewards.BRUTAL_TIER) - 1)) \
			* DifficultyRewards.ascension_hp_multiplier(tier)


func _spawn_entity(res: MonsterResource, spawn_cell: Vector2i, wave_index: int,
		difficulty_tier: int, wave_reward_scalar: float, split_origin: Dictionary = {},
		roll_affix: bool = false, swarmling: bool = false, captain_name_key: StringName = &"") -> MonsterEntity:
	_current_difficulty_tier = difficulty_tier
	# HP scaling: base_hp × (1 + rate × (wave-1)) × (1 + diff_rate × (diff-1))
	var hp_mult := 1.0 + HP_WAVE_GROWTH_RATE * float(wave_index - 1)
	var diff_mult := tier_hp_multiplier(difficulty_tier)
	var scaled_hp := maxf(1.0, res.base_hp * hp_mult * diff_mult * _wave_hp_mult * _twist_hp_mult)
	# Speed scaling: base_speed × (1 + rate × (wave-1)) × tarot_scalar
	var speed_mult := 1.0 + SPEED_WAVE_GROWTH_RATE * float(wave_index - 1)
	var scaled_speed := maxf(0.1, res.base_speed * speed_mult * _tarot_speed_scalar * _twist_speed_mult)
	var affix: StringName = &""
	var is_captain: bool = captain_name_key != &"" and res.tier == 1 and not swarmling
	if is_captain:
		affix = _roll_captain_affix()
		scaled_hp *= CAPTAIN_HP_MULT
		scaled_speed *= CAPTAIN_SPEED_MULT
	elif roll_affix and not swarmling:
		if split_origin.is_empty() and _roll_golden(res, wave_index):
			affix = AFFIX_GOLDEN
		else:
			affix = _roll_affix(res, not split_origin.is_empty(), wave_index)
	if swarmling:
		scaled_hp = maxf(1.0, scaled_hp * SWARMLING_HP_FRACTION)
		affix = AFFIX_SWARMLING
	if split_origin.has("hp"):
		# Splitting affix brood: a share of the parent's max HP, not the base.
		scaled_hp = maxf(1.0, split_origin["hp"] as float)
		affix = split_origin.get("affix", affix) as StringName
	if affix == &"swift":
		scaled_speed *= AFFIX_SWIFT_SPEED_MULT
	elif affix == &"fortified":
		scaled_hp *= AFFIX_FORTIFIED_HP_MULT
	elif affix == AFFIX_GOLDEN:
		scaled_speed *= GOLDEN_SPEED_MULT
		scaled_hp = maxf(1.0, scaled_hp * GOLDEN_HP_MULT)

	_entity_id_counter += 1
	var entity := MonsterEntity.new()
	entity.resource = res
	entity.entity_id = _entity_id_counter
	entity.current_hp = scaled_hp
	entity.scaled_hp = scaled_hp
	entity.scaled_speed = scaled_speed
	entity.affix = affix
	if is_captain:
		entity.captain_name_key = captain_name_key
	if affix == &"shielded":
		entity.shield_hp = scaled_hp * AFFIX_SHIELD_FRACTION
	entity.lifecycle_state = MonsterEntity.State.SPAWNING
	entity.spawn_wave_reward_scalar = wave_reward_scalar
	entity.wave_index = wave_index
	entity.path_anchor = _grid.cell_to_world(spawn_cell)
	entity.route_origin = entity.path_anchor
	if not split_origin.is_empty():
		entity.path_anchor = split_origin["position"] as Vector2
		entity.route_origin = split_origin.get("origin", entity.path_anchor) as Vector2
	entity.global_position = entity.path_anchor
	entity.lane_offset = lane_offset_for(entity.entity_id, res.tier)
	if res.is_healer():
		entity.heal_cooldown_remaining = res.heal_interval_seconds
	if res.is_dasher():
		entity.dash_cooldown_remaining = res.dash_interval_seconds
	if res.is_blinker():
		entity.blink_cooldown_remaining = res.blink_interval_seconds
	if res.is_warded():
		entity.ward_remaining = res.ward_hits
	elif _rule_ward_chance > 0.0 and res.tier == 0 and split_origin.is_empty() and not swarmling \
			and affix_rng.randf() < _rule_ward_chance:
		entity.ward_remaining = 1  # Rune Wards: never re-forms (ward_regrow_seconds is 0)
	if res.is_burrower():
		entity.burrow_cooldown_remaining = res.burrow_interval_seconds
	if res.is_saboteur():
		entity.sabotage_cooldown_remaining = res.sabotage_interval_seconds
	if res.is_siege_breaker():
		entity.siege_cooldown_remaining = res.siege_interval_seconds
	if res.is_haster():
		entity.heal_cooldown_remaining = res.haste_interval_seconds  # drummers reuse the pulse timer
	if res.is_necromancer():
		entity.raise_cooldown_remaining = res.raise_interval_seconds
	if res.is_carrier():
		entity.carry_drops_left = res.carry_drops
		entity.carry_cooldown_remaining = res.carry_interval_seconds
	if res.tier == 2:
		entity.boss_scan_frames_remaining = 0
		entity.boss_attack_cooldown_remaining = 0.0

	# TD-monster-003 fix: parent every spawned entity into the scene tree so it is a
	# real Godot node (not an orphan) from creation — required for queue_free() in
	# _emit_death()/_clear_all_state() to take effect correctly against the scene
	# tree, and for gdUnit4's orphan-node detector to stop flagging spawns. Parented
	# to MonsterManager itself (extends Node, no 2D transform) rather than a
	# dedicated container — safe because MonsterManager has no transform to compose
	# against, so entity.global_position (set above) is unaffected by parent order.
	add_child(entity)

	# Presentation layer (MonsterInstance, mirrors TowerInstance's pattern):
	# a plain Node2D child at local (0,0) that rides entity's global_position
	# for free. Failure here is non-fatal to spawning — an entity with no
	# visible sprite is still a fully correct simulation entity.
	var instance := MONSTER_INSTANCE_SCENE.instantiate() as MonsterInstance
	entity.add_child(instance)
	instance.set_scenery(scenery)
	instance.configure(res.monster_id, res.tier, res.display_name)
	instance.set_affix(affix)
	if affix == AFFIX_GOLDEN:
		GEventBus.golden_monster_spawned.emit(entity.entity_id, res.monster_id, entity.global_position)
	if entity.shield_hp > 0.0:
		instance.set_shield_fraction(1.0)
	if is_captain:
		instance.set_captain(tr(captain_name_key))
		instance.set_body_scale(CAPTAIN_BODY_SCALE)
	if split_origin.has("body_scale"):
		instance.set_body_scale(split_origin["body_scale"] as float, true)
	if res.is_flying():
		instance.set_flying(true)
	if entity.ward_remaining > 0:
		instance.set_ward(entity.ward_remaining)
	if _dare != &"":
		instance.set_dared(WaveDares.color_of(_dare))
	entity.monster_instance = instance
	# Wave start: a wave spawn arrives at its lane's open portal: walkers step
	# out of the rift, critters and burrowers dig up, flyers swoop down.
	if split_origin.is_empty():
		var portal: SpawnPortal = get_spawn_portal(spawn_cell)
		if portal != null and portal.is_open():
			var entrance: MonsterInstance.SpawnEntrance = MonsterInstance.spawn_entrance_for(
					res.monster_id, res.is_flying(), res.is_burrower())
			instance.play_spawn_entrance(entrance)
			if entrance == MonsterInstance.SpawnEntrance.PORTAL:
				portal.pulse()
	if swarmling:
		instance.set_body_scale(SWARMLING_BODY_SCALE, true)
	if split_origin.get("dropped", false):
		instance.play_drop_in(CARRY_DROP_HEIGHT_PX)

	var path: Array[Vector2i] = []
	var start_step: int = 0
	if not split_origin.is_empty():
		# A split child carries on along its parent's route from where it fell.
		path = split_origin["path"] as Array[Vector2i]
		start_step = split_origin["step"] as int
	else:
		var gate: Vector2i = TwoGates.NO_GATE
		if gate_source.is_valid():
			gate = gate_source.call(is_captain or res.tier == 2)
		if res.is_flying():
			var gates: Array[Vector2i] = [gate]
			path = flight_path(spawn_cell, gates if gate != TwoGates.NO_GATE else _grid.get_goal_cells())
		elif gate != TwoGates.NO_GATE:
			path = _pathfinding.find_path_to(spawn_cell, gate)
		else:
			path = _pathfinding.find_path(spawn_cell, res.tier)
	if path.is_empty():
		push_warning("[MonsterManager] No path for entity_id=%d at %s. Entity stays SPAWNING." % [
				entity.entity_id, spawn_cell])
		spawning_entities.append(entity)
		_entity_lookup[entity.entity_id] = entity
		return entity

	entity.current_path = path
	entity.path_step_index = mini(start_step, path.size() - 1)
	_sync_flow_position(entity)
	entity.lifecycle_state = MonsterEntity.State.ACTIVE
	active_monsters.append(entity)
	combat_registry.invalidate_positions()
	_entity_lookup[entity.entity_id] = entity

	if captor_source.is_valid():
		captor_source.call(entity)
	var ev := MonsterSpawnedEvent.new()
	ev.entity_id = entity.entity_id
	ev.monster_id = res.monster_id
	ev.wave_index = wave_index
	ev.grid_position = spawn_cell if split_origin.is_empty() else _grid.world_to_cell(entity.global_position)
	ev.hp_max = entity.scaled_hp
	GEventBus.monster_spawned.emit(ev)
	if is_captain:
		GEventBus.captain_spawned.emit(entity.entity_id, captain_name_key, affix, scaled_hp)
	return entity

# ---------------------------------------------------------------------------
# EventBus handlers
# ---------------------------------------------------------------------------

func _on_monster_spawn_requested(payload: MonsterSpawnRequest) -> void:
	_wave_hp_mult = payload.hp_mult
	var entity: MonsterEntity = spawn_monster(payload.monster_id, payload.spawn_cell, payload.wave_index,
			payload.difficulty_tier, payload.wave_reward_scalar, true, payload.swarmling, payload.captain_name_key)
	if entity != null and payload.surface_fraction > 0.0:
		if entity.resource.is_flying():
			start_sky_drop(entity, payload.surface_fraction)
		else:
			start_ambush_surface(entity, payload.surface_fraction)


## Ambush burrowers (2026-12-19): seconds a burrower spends tremoring under its
## surfacing spot (held, untargetable) before it bursts out, and the furthest
## share of the route it may skip.
const AMBUSH_TREMOR_SECONDS: float = 1.0
const AMBUSH_MAX_FRACTION: float = 0.8


## Route step an ambush burrower surfaces at: `fraction` of the way along a
## route of `path_size` cells, never the first cell nor the gate cell. 0 when
## the route is too short (it then walks out as usual).
## Example: `MonsterManager.ambush_surface_step(21, 0.35)` -> 7
static func ambush_surface_step(path_size: int, fraction: float) -> int:
	if path_size < 3 or fraction <= 0.0:
		return 0
	var share: float = minf(fraction, AMBUSH_MAX_FRACTION)
	return clampi(roundi(share * float(path_size - 1)), 1, path_size - 2)


## Moves a fresh ground spawn under its route, `fraction` of the way to the
## gate, where it tremors for AMBUSH_TREMOR_SECONDS (burrowed, held in place)
## and then surfaces (GEventBus.burrower_surfaced). Returns false (nothing
## changed) for flyers, monsters that aren't walking yet or a too-short route.
## Example: `manager.start_ambush_surface(entity, 0.35)`
func start_ambush_surface(entity: MonsterEntity, fraction: float) -> bool:
	if entity == null or not is_instance_valid(entity) or entity.resource.is_flying() \
			or entity.lifecycle_state != MonsterEntity.State.ACTIVE:
		return false
	var step: int = ambush_surface_step(entity.current_path.size(), fraction)
	if step <= 0:
		return false
	entity.path_step_index = step
	entity.path_anchor = _grid.cell_to_world(entity.current_path[step])
	_sync_flow_position(entity)
	entity.ambush_surface_remaining = AMBUSH_TREMOR_SECONDS
	entity.burrowed = true
	if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
		entity.monster_instance.play_ambush_tremor()
	GEventBus.monster_feat.emit(&"tremor", _grid.cell_to_world(entity.current_path[step]))
	return true


## Sky drops (2026-12-20): seconds a diving flyer's shadow grows on the lane
## (the flyer overhead, out of reach) before it swoops down onto that spot.
const SKY_DROP_WARN_SECONDS: float = 1.2


## Moves a fresh flyer `fraction` of the way along its flight line, where it
## circles out of reach for SKY_DROP_WARN_SECONDS while its shadow grows on the
## ground, then dives in (GEventBus.sky_drop_landed). It is held and
## untargetable meanwhile (the `burrowed` reach flag, without the dirt mound).
## Returns false (nothing changed) for ground monsters, flyers that aren't
## flying yet or a too-short line.
## Example: `manager.start_sky_drop(entity, 0.5)`
func start_sky_drop(entity: MonsterEntity, fraction: float) -> bool:
	if entity == null or not is_instance_valid(entity) or not entity.resource.is_flying() \
			or entity.lifecycle_state != MonsterEntity.State.ACTIVE:
		return false
	var step: int = ambush_surface_step(entity.current_path.size(), fraction)
	if step <= 0:
		return false
	entity.path_step_index = step
	entity.path_anchor = _grid.cell_to_world(entity.current_path[step])
	_sync_flow_position(entity)
	entity.ambush_surface_remaining = SKY_DROP_WARN_SECONDS
	entity.burrowed = true
	if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
		entity.monster_instance.play_sky_drop_warning(SKY_DROP_WARN_SECONDS)
	GEventBus.monster_feat.emit(&"swoop", _grid.cell_to_world(entity.current_path[step]))
	return true


## Counts down an ambush burrower's tremor (or a diving flyer's shadow); at 0
## it bursts out of the ground (or swoops down).
func _tick_ambush_surface(entity: MonsterEntity, delta: float) -> void:
	entity.ambush_surface_remaining -= delta
	if entity.ambush_surface_remaining > 0.0:
		return
	entity.ambush_surface_remaining = 0.0
	if entity.resource.is_flying():
		entity.burrowed = false
		if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
			entity.monster_instance.land_sky_drop()
		GEventBus.sky_drop_landed.emit(entity.entity_id, entity.global_position)
		return
	if entity.resource.is_burrower():
		entity.burrow_cooldown_remaining = entity.resource.burrow_interval_seconds
	_set_burrowed(entity, false)
	GEventBus.burrower_surfaced.emit(entity.entity_id, entity.global_position)


func _on_wave_started(wave_number: int, _total_waves: int, _wave_difficulty: float) -> void:
	_hero_alive = true
	_current_wave_index = wave_number
	_is_wave_active = true
	_open_portals()
	if wave_number == 1:
		_entity_id_counter = 0
		# ADR-0036: reset the Tarot speed-scalar aggregate on every mission's
		# first wave -- required for retry (MissionSelect.retry_current_mission()
		# reuses this same MonsterManager instance, re-emitting mission_launched
		# without destroying/recreating the scene), otherwise a retried mission
		# would compound this attempt's product against the failed attempt's
		# stale value instead of restarting from F4's "no card -> 1.0" baseline.
		_tarot_speed_scalar_raw = 1.0
		_tarot_speed_scalar = 1.0
	_pending_absorbed.clear()
	_pending_damage.clear()
	_pending_deaths.clear()
	_pending_splits.clear()
	_corpses.clear()
	# Leftovers only exist when something spawned outside a wave (wave_completed
	# already force-removed the last wave's monsters with events). Release them
	# and announce it, rather than dropping the lists silently: entity ids
	# restart at wave 1, so caches elsewhere would keep them as ghost targets.
	if not active_monsters.is_empty() or not spawning_entities.is_empty():
		clear_all_entities()
	combat_registry.invalidate_positions()
	_entity_lookup.clear()


## Story 002 (epic-04-wave-manager): wave_completed gained a third
## was_boss_breached: bool field. Godot requires connected handlers to accept
## every argument a signal emits (arity must match exactly, extra args are
## NOT silently dropped) — this handler ignores the new field but must
## declare it to avoid a runtime "Method expected 2 argument(s)" error.
## Kills of the tick that ended the wave stay in _pending_deaths, so they still pay;
## whoever is dead or through the gate already is not swept (announced) again.
func _on_wave_completed(_wave_number: int, _enemies_remaining: int, _was_boss_breached: bool) -> void:
	_is_wave_active = false
	_pending_absorbed.clear()
	_pending_damage.clear()
	_pending_splits.clear()
	for entity in active_monsters:
		if not is_instance_valid(entity) or entity.lifecycle_state == MonsterEntity.State.DEAD:
			continue
		if entity.lifecycle_state == MonsterEntity.State.BREACHED:
			if entity.resource.tier == 2:
				GEventBus.boss_died.emit(entity.entity_id, entity.resource.monster_id,
						_current_wave_index, &"breached")
			continue
		if entity.resource.tier == 2:
			GEventBus.boss_died.emit(entity.entity_id, entity.resource.monster_id,
					_current_wave_index, &"force_removed")
		var ev := MonsterDiedEvent.new()
		ev.entity_id = entity.entity_id
		ev.monster_id = entity.resource.monster_id
		ev.tier = entity.resource.tier
		ev.drop_table_id = entity.resource.drop_table_id
		ev.menagerie_attraction_drop_chance = lure_chance_for(entity)
		ev.world_position = entity.global_position
		ev.kill_source = &"wave_end"
		ev.wave_reward_scalar = entity.spawn_wave_reward_scalar
		GEventBus.monster_died.emit(ev)
	clear_all_entities()
	_close_portals(false)


## Releases and frees every live monster entity WITHOUT emitting monster_died /
## boss_died (no rewards, no kill credit): unregisters swarm/boss presenter
## handles, queue_free()s each entity (active and still-spawning), and empties
## active_monsters / spawning_entities / _entity_lookup. Used by
## _on_wave_completed() after it has emitted its wave_end deaths, and by
## _on_mission_launched() so a Retry after a mid-wave DEFEAT (where
## wave_completed never fires) does not leave the failed attempt's monsters
## orphaned in the scene.
func clear_all_entities() -> void:
	for entity in active_monsters:
		if not is_instance_valid(entity):
			continue
		_release_entity(entity)
	active_monsters.clear()
	for entity in spawning_entities:
		if not is_instance_valid(entity):
			continue
		_release_entity(entity)
	spawning_entities.clear()
	combat_registry.invalidate_positions()
	_entity_lookup.clear()
	for bond: ShadowBond in _bonds:
		bond.broken = true
	_bonds.clear()
	_lower_walls()
	GEventBus.monsters_cleared.emit()


func _lower_walls() -> void:
	for wall: RoadWall in _walls:
		wall.lower()
	_walls.clear()


## Unregisters an entity's presenter handles and queue_free()s it.
func _release_entity(entity: MonsterEntity) -> void:
	entity.queue_free()


## mission_launched (fresh launch OR Retry re-emit): frees any leftover
## entities from a previous attempt. Wave state is re-armed by wave_started.
func _on_mission_launched(_mission_id: String, modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	_is_wave_active = false
	_wave_hp_mult = 1.0
	_launch_modifiers = modifiers
	_apply_run_rules(modifiers)
	_pending_absorbed.clear()
	_pending_damage.clear()
	_pending_deaths.clear()
	_pending_splits.clear()
	_corpses.clear()
	clear_all_entities()
	_close_portals(true)


## Reads every monster rule (RunTwists) among `modifiers`.
func _apply_run_rules(modifiers: PackedStringArray) -> void:
	var twists: RunTwists = RunTwists.load_default()
	_twist_hp_mult = 1.0 + twists.total(modifiers, &"monster_hp")
	_twist_speed_mult = 1.0 + twists.total(modifiers, &"monster_speed")
	_twist_regen = twists.total(modifiers, &"monster_regen")
	_twist_affix_chance = twists.total(modifiers, &"monster_affix_chance")
	_rule_rush = twists.total(modifiers, &"monster_rush")
	_rule_rush_below = twists.total(modifiers, &"monster_rush_below")
	_rule_rise_chance = twists.total(modifiers, &"monster_rise_chance")
	_rule_rise_hp = twists.total(modifiers, &"monster_rise_hp")
	_rule_ward_chance = twists.total(modifiers, &"monster_ward_chance")
	_rule_bond_heal = twists.total(modifiers, &"monster_bond_heal")
	_rule_bond_cells = twists.total(modifiers, &"monster_bond_cells")


## An accepted dare (WaveDares) adds its rule to the launch's until its wave is over.
func _on_wave_dare_changed(dare_id: StringName, state: WaveDares.State) -> void:
	var modifiers: PackedStringArray = _launch_modifiers.duplicate()
	_dare = dare_id if WaveDares.is_rule_on(state) else &""
	if _dare != &"":
		modifiers.append(String(_dare))
	_apply_run_rules(modifiers)
	# An accepted dare already smoulders in the portals while the player builds.
	if state == WaveDares.State.TAKEN:
		_open_portals()
	elif not _is_wave_active:
		_close_portals(false)


## Opens a SpawnPortal on every spawn cell (creating them the first time).
func _open_portals() -> void:
	if _grid == null or not _grid.has_method("get_spawn_cells"):
		return
	for cell: Vector2i in _grid.get_spawn_cells():
		var portal: SpawnPortal = _portals.get(cell)
		if portal == null or not is_instance_valid(portal):
			portal = SpawnPortal.new()
			portal.name = "SpawnPortal_%d_%d" % [cell.x, cell.y]
			add_child(portal)
			_portals[cell] = portal
		var at: Vector2 = _grid.cell_to_world(cell)
		if scenery != null:
			at.y -= scenery.screen_lift(at)
		portal.position = at
		portal.set_dare_color(WaveDares.color_of(_dare) if _dare != &"" else SpawnPortal.NO_DARE)
		portal.open()


## Closes every portal; `instant` skips the closing animation.
func _close_portals(instant: bool) -> void:
	for portal: SpawnPortal in _portals.values():
		if is_instance_valid(portal):
			portal.close(instant)


## The portal on `cell`, or null (no wave has opened one there yet).
func get_spawn_portal(cell: Vector2i) -> SpawnPortal:
	var portal: SpawnPortal = _portals.get(cell)
	return portal if portal != null and is_instance_valid(portal) else null


## Terminal phases (DEFEAT / MISSION_COMPLETE): the Mission Outcome Screen keeps
## the scene alive, so stop simulating -- no marching, breaching or attacks.
## Entities stay visible (frozen) behind the panel; Retry's mission_launched
## frees them and wave_started re-arms _is_wave_active.
func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	if new_phase == "DEFEAT" or new_phase == "MISSION_COMPLETE":
		_is_wave_active = false


## ADR-0036: F2/F4 -- Formula F2's multiplicative running product across all
## equipped tarot_speed_scalar_mult cards, clamped [0.50, 2.00] per F4. Real
## bug fixed here (2026-08-12): this handler previously checked
## modifier_type == "monster_speed_scalar", a string that matches nothing
## Tarot ever emits (the real registered value is "tarot_speed_scalar_mult",
## tarot.md Rule 7's table) -- and even if it had matched, did a last-write-
## wins overwrite instead of F2's multiplicative stacking across cards.
func _on_mission_modifier_applied(modifier_type: String, modifier_value: float, _source: String) -> void:
	if modifier_type == "tarot_speed_scalar_mult":
		_tarot_speed_scalar_raw *= modifier_value
		_tarot_speed_scalar = clamp(_tarot_speed_scalar_raw, 0.50, 2.00)


## Dead code at MVP (Grid locks tower writes during WAVE_ACTIVE). Kept for post-MVP.
func _on_path_invalidated(_affected_cells: Array) -> void:
	pass


## Lane switch (2026-12-25): walkers still short of the fork take the newly
## opened lane; whoever is past it walks on, and so do flyers and fleeing thieves.
func _on_lane_switched(fork: Vector2i, _open_lane: int) -> void:
	for entity: MonsterEntity in active_monsters:
		if is_instance_valid(entity) and not entity.fleeing and not entity.resource.is_flying():
			entity.current_path = _pathfinding.rerouted(entity.current_path, entity.path_step_index, fork)


func _on_monster_damage_taken(payload: MonsterDamageTaken) -> void:
	if payload.source_type == MonsterDamageTaken.Source.TOWER and tower_element_source.is_valid():
		payload.element = tower_element_source.call(payload.source_tower_id)
	_pending_damage.append(payload)


# ---------------------------------------------------------------------------
# Archetype behaviours (2026-11-02, enemy-variety pass): flying, healing,
# splitting, stealth. Data lives on MonsterResource (its Archetype Behaviour
# group); everything here runs from the existing centralized
# _physics_process(), never a per-monster callback (ADR-0006).
# ---------------------------------------------------------------------------

## Straight-line cell route from `from_cell` to the nearest goal cell
## (Bresenham), ignoring walls and towers: a flyer crosses the maze instead of
## walking it. Every cell is in bounds because both endpoints are. Returns []
## when there is no goal.
##
## Usage: MonsterManager.flight_path(Vector2i(0, 4), GGrid.get_goal_cells())
static func flight_path(from_cell: Vector2i, goal_cells: Array[Vector2i]) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if goal_cells.is_empty():
		return result
	var goal: Vector2i = goal_cells[0]
	var best: int = chebyshev(from_cell, goal)
	for candidate: Vector2i in goal_cells:
		var d: int = chebyshev(from_cell, candidate)
		if d < best:
			best = d
			goal = candidate
	var x0: int = from_cell.x
	var y0: int = from_cell.y
	var dx: int = absi(goal.x - x0)
	var dy: int = -absi(goal.y - y0)
	var sx: int = 1 if x0 < goal.x else -1
	var sy: int = 1 if y0 < goal.y else -1
	var err: int = dx + dy
	while true:
		result.append(Vector2i(x0, y0))
		if x0 == goal.x and y0 == goal.y:
			break
		var e2: int = 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy
	return result


## Chebyshev (king-move) cell distance. Only flight_path's goal choice uses it now:
## gameplay ranges are WorldRange circles (option C, 2026-11-04).
static func chebyshev(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## Shared stealth rule (TowerSystem uses this same function): a stealthed
## monster is revealed while the Hero stands within its `radius` cells range
## circle (WorldRange). Vector2.INF for the Hero means no living Hero, so
## nothing is revealed.
## Usage: MonsterManager.is_revealed(monster.global_position, hero_pos, 3)
static func is_revealed(monster_pos: Vector2, hero_pos: Vector2, radius: int) -> bool:
	if hero_pos == Vector2.INF:
		return false
	return WorldRange.within(monster_pos, hero_pos, radius)


## Healing pulses and stealth visibility. Runs after the attack passes and
## before movement, over the same active_monsters array (no allocation).
func _pass2c_archetype_behaviours(delta: float) -> void:
	_corpse_clock += delta
	for entity in active_monsters:
		if not is_instance_valid(entity) or entity.lifecycle_state != MonsterEntity.State.ACTIVE:
			continue
		if entity.ambush_surface_remaining > 0.0:
			_tick_ambush_surface(entity, delta)
			continue  # still underground at its ambush spot: no pulses or digs
		if entity.swallowed_remaining > 0.0:
			_tick_swallowed(entity, delta)
			continue  # inside a Mire Maw: nothing works in there
		var res: MonsterResource = entity.resource
		if entity.conduction_cooldown > 0.0:
			entity.conduction_cooldown = maxf(0.0, entity.conduction_cooldown - delta)
		if MonsterTactics.support_ready(entity, delta):
			var applied: bool = _heal_pulse(entity) if res.is_healer() else _haste_pulse(entity)
			MonsterTactics.schedule_support(entity, applied)
		if entity.haste_remaining > 0.0:
			entity.haste_remaining = maxf(0.0, entity.haste_remaining - delta)
		entity.stone_remaining = maxf(0.0, entity.stone_remaining - delta)
		entity.mire_remaining = maxf(0.0, entity.mire_remaining - delta)
		var regen: float = (_twist_regen if res.tier != 2 else 0.0) + (AFFIX_REGEN_FRACTION_PER_SECOND if entity.has_affix(&"regenerating") else 0.0)
		if regen > 0.0 and entity.current_hp < entity.scaled_hp:
			entity.current_hp = minf(entity.scaled_hp, entity.current_hp + entity.scaled_hp * regen * delta)
		if regen > 0.0 and entity.monster_instance != null and is_instance_valid(entity.monster_instance):
			entity.monster_instance.set_regrowing(entity.current_hp < entity.scaled_hp)
		if _rule_rush > 0.0 and entity.monster_instance != null and is_instance_valid(entity.monster_instance):
			entity.monster_instance.set_rushing(_is_rushing(entity))
		if res.tier == 2:
			_tick_wrath(entity, delta)
		if entity.wrath_remaining > 0.0:
			pass  # planted for its Wrath: no charge, dive or siege slam meanwhile
		else:
			if res.is_dasher():
				_tick_dash(entity, delta)
			if res.is_burrower():
				_tick_burrow(entity, delta)
			if res.is_siege_breaker():
				_tick_siege(entity, delta)
		if res.is_saboteur():
			_tick_sabotage(entity, delta)
		if res.is_necromancer():
			_tick_raise(entity, delta)
		if res.is_carrier():
			_tick_carry(entity, delta)
		if res.is_curler():
			_tick_curl(entity, delta)
		if res.is_shardback():
			_tick_shard_hide(entity, delta)
		if res.is_blinker():
			_tick_blink(entity, delta)
		if res.is_warded():
			_tick_ward(entity, delta)
		if res.stealthed:
			var hidden: bool = not is_revealed(entity.global_position, _hero_world_position(),
					res.stealth_reveal_radius_cells) \
					and not (stealth_detection_source.is_valid()
						and stealth_detection_source.call(entity.global_position))
			if hidden != entity.stealth_hidden:
				entity.stealth_hidden = hidden
				if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
					entity.monster_instance.set_stealth_hidden(hidden)


## Burrow cycle: burrow_interval_seconds on the surface, then
## burrow_duration_seconds underground. A stun on the surface holds the dig
## timer. Each change of state goes to the MonsterInstance (mound or emerge).
func _tick_burrow(entity: MonsterEntity, delta: float) -> void:
	var res: MonsterResource = entity.resource
	if entity.burrowed:
		entity.burrow_remaining -= delta
		if entity.burrow_remaining <= 0.0:
			entity.burrow_remaining = 0.0
			entity.burrow_cooldown_remaining = res.burrow_interval_seconds
			_set_burrowed(entity, false)
			GEventBus.monster_feat.emit(&"surface", entity.global_position)
	elif entity.stun_remaining <= 0.0:
		entity.burrow_cooldown_remaining -= delta
		if entity.burrow_cooldown_remaining <= 0.0:
			entity.burrow_remaining = res.burrow_duration_seconds
			_set_burrowed(entity, true)
			GEventBus.monster_feat.emit(&"dive", entity.global_position)


## Sabotage cycle: when the timer runs out the saboteur throws at the nearest
## free tower in reach (tower_sabotage_sink). A hit restarts the full
## interval; with nothing in reach it looks again after SABOTAGE_RETRY_SECONDS.
## A stun or a taunt holds the timer, and it can't throw while underground.
func _tick_sabotage(entity: MonsterEntity, delta: float) -> void:
	if entity.stun_remaining > 0.0 or entity.taunt_remaining > 0.0 or entity.burrowed:
		return
	entity.sabotage_cooldown_remaining -= delta
	if entity.sabotage_cooldown_remaining > 0.0:
		return
	var res: MonsterResource = entity.resource
	var tower_id: int = -1
	if tower_sabotage_sink.is_valid():
		tower_id = tower_sabotage_sink.call(entity.global_position, res.sabotage_range_cells,
				res.sabotage_duration_seconds) as int
	entity.sabotage_cooldown_remaining = res.sabotage_interval_seconds if tower_id >= 0 			else SABOTAGE_RETRY_SECONDS


## Siege cycle: when the timer runs out the breaker marks the nearest tower in
## reach, stands still for SIEGE_HOLD_SECONDS winding up, then slams it
## (tower_siege_sink). The wind-up comes out of the next interval, so slams
## keep their pace. With nothing in reach, or another attack in flight, it
## looks again after SIEGE_RETRY_SECONDS. A stun or a taunt holds the timer and
## breaks a wind-up (_break_tower_windup); it can't slam while underground.
func _tick_siege(entity: MonsterEntity, delta: float) -> void:
	if entity.stun_remaining > 0.0 or entity.taunt_remaining > 0.0 or entity.burrowed:
		return
	var res: MonsterResource = entity.resource
	if entity.siege_windup_remaining > 0.0:
		entity.siege_windup_remaining = maxf(0.0, entity.siege_windup_remaining - delta)
		if entity.siege_windup_remaining <= 0.0:
			_land_siege_slam(entity)
		return
	entity.siege_cooldown_remaining -= delta
	if entity.siege_cooldown_remaining > 0.0:
		return
	var towers: Array[int] = []
	if tower_siege_sink.is_valid() and entity.boss_attack_prepare_remaining <= 0.0 \
			and entity.hero_windup_remaining <= 0.0:
		towers = _towers_in_reach(entity, res.siege_range_cells)
	if towers.is_empty():
		entity.siege_cooldown_remaining = SIEGE_RETRY_SECONDS
		return
	entity.siege_target_id = towers[0]
	entity.siege_windup_remaining = SIEGE_HOLD_SECONDS
	entity.blocked_remaining = maxf(entity.blocked_remaining, SIEGE_HOLD_SECONDS)
	GEventBus.monster_tower_attack_winding_up.emit.call_deferred(
			entity.entity_id, towers[0], SIEGE_HOLD_SECONDS)


## The wind-up ran out: slams the marked tower, or swings at nothing (and
## looks again soon) when it was sold or destroyed meanwhile.
func _land_siege_slam(entity: MonsterEntity) -> void:
	var tower_id: int = entity.siege_target_id
	entity.siege_target_id = -1
	var landed: bool = tower_siege_sink.is_valid() and tower_siege_sink.call(
			tower_id, entity.resource.siege_damage, entity.global_position) as bool
	entity.siege_cooldown_remaining = maxf(SIEGE_RETRY_SECONDS,
			entity.resource.siege_interval_seconds - SIEGE_HOLD_SECONDS) if landed else SIEGE_RETRY_SECONDS
	if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
		entity.monster_instance.end_tower_mark(landed)
		if landed:
			entity.monster_instance.play_siege_slam()


## Boss Wrath, once per boss: at WRATH_HP_FRACTION it waits until a tower is in
## reach and nothing else is in flight, then stands still for WRATH_SECONDS.
## Taking WRATH_BREAK_FRACTION of its max HP in that time breaks it (every
## damage source counts, HP is compared directly); apply_stun breaks it too.
func _tick_wrath(entity: MonsterEntity, delta: float) -> void:
	if entity.wrath_remaining > 0.0:
		if entity.current_hp <= entity.wrath_break_hp:
			_break_wrath(entity)
			return
		entity.wrath_remaining -= delta
		if entity.wrath_remaining <= 0.0001:
			_land_wrath(entity)
		return
	if entity.wrath_used or entity.current_hp > entity.scaled_hp * WRATH_HP_FRACTION \
			or not tower_smash_sink.is_valid():
		return
	if entity.stun_remaining > 0.0 or entity.burrowed or entity.curl_remaining > 0.0 \
			or entity.boss_attack_prepare_remaining > 0.0 or entity.hero_windup_remaining > 0.0 \
			or entity.siege_windup_remaining > 0.0 or entity.windup_remaining > 0.0 \
			or entity.dash_remaining > 0.0:
		return
	if _towers_in_reach(entity, WRATH_RANGE_CELLS).is_empty():
		return
	entity.wrath_used = true
	entity.wrath_remaining = WRATH_SECONDS
	var break_damage: float = entity.scaled_hp * WRATH_BREAK_FRACTION
	entity.wrath_break_hp = entity.current_hp - break_damage
	entity.blocked_remaining = maxf(entity.blocked_remaining, WRATH_SECONDS)
	GEventBus.boss_wrath_started.emit(entity.entity_id, entity.resource.monster_id, WRATH_SECONDS, break_damage)


## The player broke the Wrath: nothing lands, and the boss staggers. The
## stagger is a fixed length, not cut by BOSS_STUN_DURATION_SCALE.
func _break_wrath(entity: MonsterEntity) -> void:
	entity.wrath_remaining = 0.0
	entity.blocked_remaining = 0.0
	entity.stun_remaining = maxf(entity.stun_remaining, WRATH_STAGGER_SECONDS)
	apply_vulnerability(entity.entity_id, WRATH_STAGGER_VULNERABILITY, WRATH_STAGGER_SECONDS)
	if is_instance_valid(entity.monster_instance):
		entity.monster_instance.end_wrath(false)
	GEventBus.boss_wrath_ended.emit(entity.entity_id, true)


## The Wrath lands: the towers in reach through tower_smash_sink, and the Hero
## if it stands inside the circle.
func _land_wrath(entity: MonsterEntity) -> void:
	entity.wrath_remaining = 0.0
	tower_smash_sink.call(entity.global_position, WRATH_RANGE_CELLS,
			WRATH_TOWER_DAMAGE_FRACTION, WRATH_JAM_SECONDS)
	if _hero_distance(entity) <= WorldRange.radius_px(WRATH_RANGE_CELLS) and not _hero_dodges(entity):
		var ev := HeroIncomingDamageEvent.new()
		ev.amount = entity.resource.base_damage * WRATH_HERO_DAMAGE_MULT
		ev.damage_type = "physical"
		ev.source_type = 0
		ev.source_entity_id = entity.entity_id
		GEventBus.hero_incoming_damage.emit(ev)
	if is_instance_valid(entity.monster_instance):
		entity.monster_instance.end_wrath(true)
	GEventBus.boss_wrath_ended.emit(entity.entity_id, false)


## Curler: adds a hit to the recent-damage bucket; when the bucket reaches
## curl_trigger_fraction of max HP (and it is not curled or cooling down) it
## rolls up: held in place for curl_duration_seconds, hits reduced.
func _note_curl_damage(entity: MonsterEntity, amount: float) -> void:
	if entity.curl_remaining > 0.0 or entity.curl_cooldown_remaining > 0.0 or entity.burrowed \
			or entity.wrath_remaining > 0.0:
		return
	var res: MonsterResource = entity.resource
	entity.curl_recent_damage += amount
	if entity.curl_recent_damage < res.curl_trigger_fraction * entity.scaled_hp:
		return
	entity.curl_recent_damage = 0.0
	entity.curl_remaining = res.curl_duration_seconds
	entity.blocked_remaining = maxf(entity.blocked_remaining, res.curl_duration_seconds)
	if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
		entity.monster_instance.set_curled(true)


## Curl cycle: the recent-damage bucket drains over CURL_WINDOW_SECONDS; a
## curled monster counts down, then unrolls and starts curl_cooldown_seconds.
func _tick_curl(entity: MonsterEntity, delta: float) -> void:
	var res: MonsterResource = entity.resource
	if entity.curl_remaining > 0.0:
		entity.curl_remaining -= delta
		if entity.curl_remaining <= 0.0:
			entity.curl_remaining = 0.0
			entity.curl_cooldown_remaining = res.curl_cooldown_seconds
			if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
				entity.monster_instance.set_curled(false)
		return
	if entity.curl_cooldown_remaining > 0.0:
		entity.curl_cooldown_remaining = maxf(0.0, entity.curl_cooldown_remaining - delta)
	if entity.curl_recent_damage > 0.0:
		var drain: float = res.curl_trigger_fraction * entity.scaled_hp * delta / CURL_WINDOW_SECONDS
		entity.curl_recent_damage = maxf(0.0, entity.curl_recent_damage - drain)


## True while this monster is rolled up into a ball (Curler).
## Example: `if manager.is_curled(id): show_glance_hint()`
func is_curled(entity_id: int) -> bool:
	var entity: MonsterEntity = _entity_lookup.get(entity_id) as MonsterEntity
	return entity != null and is_instance_valid(entity) and entity.curl_remaining > 0.0


## Shardback: returns the hit after its crystals cut it, then adds a crystal
## (up to shard_max_stacks). A hit of at least shard_shatter_fraction of max HP
## (measured before the cut) shatters them all instead and lands in full.
func _apply_shard_hide(entity: MonsterEntity, dealt: int) -> int:
	var res: MonsterResource = entity.resource
	if res.shard_shatter_fraction > 0.0 and float(dealt) >= res.shard_shatter_fraction * entity.scaled_hp:
		if entity.shard_stacks > 0:
			entity.shard_stacks = 0
			GEventBus.monster_feat.emit(&"crystal", entity.global_position)
			if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
				entity.monster_instance.play_shard_shatter()
		return dealt
	var cut: float = res.shard_stack_reduction * float(entity.shard_stacks)
	var reduced: int = roundi(float(dealt) * (1.0 - cut))
	if entity.shard_stacks < res.shard_max_stacks:
		entity.shard_stacks += 1
		if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
			entity.monster_instance.set_shard_stacks(entity.shard_stacks)
	entity.shard_decay_remaining = res.shard_decay_seconds
	return reduced


## Shardback: one crystal sheds every shard_decay_seconds without a new hit
## resetting the clock.
func _tick_shard_hide(entity: MonsterEntity, delta: float) -> void:
	if entity.shard_stacks <= 0:
		return
	entity.shard_decay_remaining -= delta
	if entity.shard_decay_remaining > 0.0:
		return
	entity.shard_stacks -= 1
	entity.shard_decay_remaining = entity.resource.shard_decay_seconds
	if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
		entity.monster_instance.set_shard_stacks(entity.shard_stacks)


## Blinker: counts down to the next blink. When it is due, a slowed, stunned
## or blocked monster is pinned (no blink, retry in BLINK_RETRY_SECONDS);
## otherwise it jumps blink_cells ahead and its instance plays the rift tear.
func _tick_blink(entity: MonsterEntity, delta: float) -> void:
	entity.blink_cooldown_remaining -= delta
	if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
		entity.monster_instance.set_blink_tell(0.0 if is_blink_pinned(entity) else
				clampf(1.0 - entity.blink_cooldown_remaining / MonsterInstance.BLINK_TELL_SECONDS, 0.0, 1.0))
	if entity.blink_cooldown_remaining > 0.0:
		return
	if is_blink_pinned(entity):
		entity.blink_cooldown_remaining = BLINK_RETRY_SECONDS
		return
	entity.blink_cooldown_remaining = entity.resource.blink_interval_seconds
	var from: Vector2 = entity.global_position
	if blink_forward(entity, entity.resource.blink_cells) <= 0.0:
		return
	GEventBus.monster_blinked.emit(entity.entity_id, from, entity.global_position)
	if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
		entity.monster_instance.play_blink(from)


## True when a slow, stun, block or taunt holds a Blinker in place this frame.
## Example: `if manager.is_blink_pinned(entity): show_pinned_hint()`
func is_blink_pinned(entity: MonsterEntity) -> bool:
	return entity.stun_remaining > 0.0 or entity.blocked_remaining > 0.0 or entity.taunt_remaining > 0.0 \
			or not entity.active_slow_effects.is_empty()


## Moves the monster `cells` cells forward along its path, stopping one cell
## short of the gate (a blink never breaches). Emits monster_cell_entered for
## each cell it passes, like walking would. Returns the world distance moved.
## Example: `blink_forward(entity, 2.0)` skips two cells of a straight lane.
func blink_forward(entity: MonsterEntity, cells: float) -> float:
	var budget: float = cells * CELL_SIZE
	var moved: float = 0.0
	var last: int = entity.current_path.size() - 1
	while budget > 0.0 and entity.path_step_index < last:
		var cell: Vector2i = entity.current_path[entity.path_step_index]
		var target_world: Vector2 = _grid.cell_to_world(cell)
		var dist: float = entity.path_anchor.distance_to(target_world)
		if budget < dist:
			entity.path_anchor = entity.path_anchor.move_toward(target_world, budget)
			moved += budget
			break
		entity.path_anchor = target_world
		budget -= dist
		moved += dist
		GEventBus.monster_cell_entered.emit(entity.entity_id, cell, entity.path_step_index)
		entity.path_step_index += 1
	_sync_flow_position(entity)
	return moved


## Warded: an intact ward swallows the hit (returns 0) and loses a charge;
## any hit restarts the countdown to re-forming a broken ward.
func _apply_ward(entity: MonsterEntity, dealt: int) -> int:
	entity.ward_regrow_remaining = entity.resource.ward_regrow_seconds
	if entity.ward_remaining <= 0 or dealt <= 0:
		return dealt
	entity.ward_remaining -= 1
	if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
		entity.monster_instance.play_ward_pop(entity.ward_remaining)
	GEventBus.monster_ward_broken.emit(entity.entity_id, entity.global_position, entity.ward_remaining)
	return 0


## Warded: a broken ward re-forms in full after ward_regrow_seconds unhit.
func _tick_ward(entity: MonsterEntity, delta: float) -> void:
	var res: MonsterResource = entity.resource
	if entity.ward_remaining >= res.ward_hits or res.ward_regrow_seconds <= 0.0:
		return
	entity.ward_regrow_remaining -= delta
	if entity.ward_regrow_remaining > 0.0:
		return
	entity.ward_remaining = res.ward_hits
	if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
		entity.monster_instance.set_ward(entity.ward_remaining)


## Hits a warded monster's rune ward still swallows (0 for anything else).
## Example: `if manager.ward_remaining(id) > 0: aim_a_cheap_shot_first()`
func ward_remaining(entity_id: int) -> int:
	var entity: MonsterEntity = _entity_lookup.get(entity_id) as MonsterEntity
	if entity == null or not is_instance_valid(entity):
		return 0
	return entity.ward_remaining


## Crystals on a Shardback's back right now (0 for anything else).
## Example: `var cut := manager.shard_stacks(id) * res.shard_stack_reduction`
func shard_stacks(entity_id: int) -> int:
	var entity: MonsterEntity = _entity_lookup.get(entity_id) as MonsterEntity
	if entity == null or not is_instance_valid(entity):
		return 0
	return entity.shard_stacks


## Shield-bearers guard the ground monsters behind them: every live,
## unstunned, surfaced bearer gives each other ground monster within
## guard_radius_cells that has further to walk to the gate its
## guard_damage_reduction (the largest one wins; guards never stack). Runs
## every frame before movement; allocation-free.
func _pass2d_shield_guard() -> void:
	var any_bearer: bool = false
	for entity in active_monsters:
		if not is_instance_valid(entity):
			continue
		entity.guard_reduction = entity.stone_reduction if entity.stone_remaining > 0.0 else 0.0
		entity.guard_source = null
		entity.guarding_count = 0
		if entity.resource.is_shieldbearer():
			any_bearer = true
	if not any_bearer:
		return
	for bearer in active_monsters:
		if not is_instance_valid(bearer) or bearer.lifecycle_state != MonsterEntity.State.ACTIVE:
			continue
		var res: MonsterResource = bearer.resource
		if not res.is_shieldbearer() or bearer.stun_remaining > 0.0 or bearer.burrowed:
			continue
		var bearer_left: float = remaining_path_distance(bearer)
		for other: MonsterEntity in _support_candidates(bearer.global_position, res.guard_radius_cells):
			if other == bearer or not is_instance_valid(other) 					or other.lifecycle_state != MonsterEntity.State.ACTIVE 					or other.resource.is_flying() or other.burrowed:
				continue
			if not WorldRange.within(bearer.global_position, other.global_position, res.guard_radius_cells):
				continue
			if remaining_path_distance(other) <= bearer_left:
				continue  # level with or ahead of the shield
			bearer.guarding_count += 1
			if res.guard_damage_reduction > other.guard_reduction:
				other.guard_reduction = res.guard_damage_reduction
				other.guard_source = bearer


## Shield-bearer guard on the map (2026-12-09): a bearer shows its shield
## wall (dim when stunned or with no one behind it, bright while guarding);
## a guarded monster shows a link line to the bearer that shields it.
## Called from _pass3c_visual_sync; allocation-free.
func _sync_guard_visuals(entity: MonsterEntity) -> void:
	var inst: MonsterInstance = entity.monster_instance
	if entity.resource.is_shieldbearer():
		var level: int = MonsterInstance.GUARD_WALL_OFF
		if entity.lifecycle_state == MonsterEntity.State.ACTIVE and not entity.burrowed:
			if entity.stun_remaining > 0.0:
				level = MonsterInstance.GUARD_WALL_DOWN
			elif entity.guarding_count > 0:
				level = MonsterInstance.GUARD_WALL_GUARDING
			else:
				level = MonsterInstance.GUARD_WALL_IDLE
		inst.set_guard_wall(level)
	var source: MonsterEntity = entity.guard_source
	if source != null and is_instance_valid(source) and source.monster_instance != null 			and is_instance_valid(source.monster_instance):
		inst.set_guard_link(inst.to_local(source.monster_instance.global_position))
	else:
		inst.set_guard_link(Vector2.ZERO)


## Healer aura (2026-12-15): an active, unburied healer shows its heal circle
## charging toward the next pulse (dim while stunned); otherwise it is off.
## Called from _pass3c_visual_sync for healers only; allocation-free.
func _sync_heal_visuals(entity: MonsterEntity) -> void:
	var res: MonsterResource = entity.resource
	var radius: int = 0
	if entity.lifecycle_state == MonsterEntity.State.ACTIVE and not entity.burrowed:
		radius = res.heal_radius_cells
	var charge: float = 1.0 - clampf(entity.heal_cooldown_remaining / res.heal_interval_seconds, 0.0, 1.0)
	entity.monster_instance.set_heal_aura(radius, charge, entity.stun_remaining > 0.0)


## Compute the fixed tail once per route. A diagonal flight segment is longer
## than a ground step. Only the distance to the next waypoint changes per tick.
func remaining_path_distance(entity: MonsterEntity) -> float:
	var n: int = entity.current_path.size()
	var k: int = entity.path_step_index
	if k >= n:
		return 0.0
	if entity.route_tail_distances.size() != n:
		entity.route_tail_distances.resize(n)
		entity.route_tail_distances[n - 1] = 0.0
		var next: Vector2 = _grid.cell_to_world(entity.current_path[n - 1])
		for i: int in range(n - 2, -1, -1):
			var point: Vector2 = _grid.cell_to_world(entity.current_path[i])
			entity.route_tail_distances[i] = entity.route_tail_distances[i + 1] + point.distance_to(next)
			next = point
	var waypoint: Vector2 = _grid.cell_to_world(entity.current_path[k])
	return entity.path_anchor.distance_to(waypoint) + entity.route_tail_distances[k]


## Share of tower damage the monster's shield-bearer guard blocks right now
## (0.0 = unguarded or unknown id). Used by tests and HUD readouts.
func get_guard_reduction(entity_id: int) -> float:
	var entity: MonsterEntity = _entity_lookup.get(entity_id) as MonsterEntity
	if entity == null or not is_instance_valid(entity):
		return 0.0
	return entity.guard_reduction


## Dash cycle (2026-11-04) with the Charger's wind-up (2026-12-16):
## cooldown -> [wind-up, planted at CHARGE_WINDUP_SPEED_MULT] -> burst.
## A stun cancels a live burst or wind-up; a cancelled wind-up waits a full
## interval for the next charge, so a well-timed stun is the counter.
func _tick_dash(entity: MonsterEntity, delta: float) -> void:
	var res: MonsterResource = entity.resource
	if entity.stun_remaining > 0.0:
		entity.dash_remaining = 0.0  # a stun cancels the burst
		entity.windup_remaining = 0.0  # ... and the charge being wound up
	elif entity.windup_remaining > 0.0:
		entity.windup_remaining = maxf(0.0, entity.windup_remaining - delta)
		if entity.windup_remaining <= 0.0:
			entity.dash_remaining = res.dash_duration_seconds
	elif entity.dash_remaining > 0.0:
		entity.dash_remaining = maxf(0.0, entity.dash_remaining - delta)
	else:
		entity.dash_cooldown_remaining -= delta
		if entity.dash_cooldown_remaining <= 0.0:
			entity.dash_cooldown_remaining += res.dash_interval_seconds
			if res.is_charger():
				entity.windup_remaining = res.dash_windup_seconds
				GEventBus.monster_feat.emit(&"charge_boss" if res.tier == 2 else &"charge", entity.global_position)
			else:
				entity.dash_remaining = res.dash_duration_seconds
	if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
		var windup_t: float = -1.0
		if entity.windup_remaining > 0.0:
			windup_t = 1.0 - entity.windup_remaining / res.dash_windup_seconds
		if res.tier == 2 and windup_t >= 0.0:
			# Its speed now without the wind-up crawl, so slows and phase 2 count.
			var charge_speed: float = _effective_speed(entity) / CHARGE_WINDUP_SPEED_MULT * res.dash_speed_multiplier
			entity.monster_instance.set_charge_lane(_route_ahead(entity,
					charge_speed * res.dash_duration_seconds * CELL_SIZE))
		entity.monster_instance.set_charge(windup_t, entity.dash_remaining > 0.0)


## The next `distance_px` of the monster's route as points relative to it, the
## ground a boss's charge will cover (its red charge lane). Starts at zero.
func _route_ahead(entity: MonsterEntity, distance_px: float) -> PackedVector2Array:
	var points := PackedVector2Array([Vector2.ZERO])
	var point: Vector2 = entity.path_anchor
	var left: float = distance_px
	for i: int in range(entity.path_step_index, entity.current_path.size()):
		var next: Vector2 = _grid.cell_to_world(entity.current_path[i])
		var dist: float = point.distance_to(next)
		if dist <= 0.0:
			continue
		point = point.move_toward(next, left)
		points.append(point - entity.path_anchor)
		left -= dist
		if left <= 0.0:
			break
	return points


func _set_burrowed(entity: MonsterEntity, burrowed: bool) -> void:
	entity.burrowed = burrowed
	if burrowed and entity.boss_attack_prepare_remaining > 0.0:
		# Diving drops the blow; it picks a target again once it surfaces.
		entity.boss_attack_prepare_remaining = 0.0
		entity.boss_locked_target_id = -1
	if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
		entity.monster_instance.set_burrowed(burrowed)


## False while a monster is underground (burrowed): towers and the Hero skip
## it. Unknown or freed ids count as targetable, so callers keep their own
## existence checks. TowerSystem and Hero get this as monster_targetable_source.
## Example: _monster_manager.is_monster_targetable(entity_id)
func is_monster_targetable(entity_id: int) -> bool:
	var entity: MonsterEntity = _entity_lookup.get(entity_id) as MonsterEntity
	if entity == null or not is_instance_valid(entity):
		return true
	return not entity.burrowed


## Share the lane index with targeting on large waves. The caller still
## applies its specific radius, allegiance and movement restrictions.
func _support_candidates(center: Vector2, cells: float) -> Array[MonsterEntity]:
	if not combat_registry.use_index():
		return active_monsters
	var candidates: Array[MonsterEntity] = []
	for id: int in combat_registry.nearby(center, WorldRange.radius_px(cells), true):
		candidates.append(_entity_lookup[id])
	return candidates


## Restores heal_fraction of max HP to every OTHER live monster within the
## healer radius (bosses included, capped at their max). A healer never heals
## itself: killing it first is the counter.
func _heal_pulse(healer: MonsterEntity) -> bool:
	var applied: bool = false
	var origin: Vector2 = healer.global_position
	var radius: int = healer.resource.heal_radius_cells
	var fraction: float = healer.resource.heal_fraction
	for other: MonsterEntity in _support_candidates(origin, radius):
		if other == healer or not is_instance_valid(other) or other.lifecycle_state != MonsterEntity.State.ACTIVE:
			continue
		if other.current_hp <= 0.0 or other.current_hp >= other.scaled_hp:
			continue
		if not WorldRange.within(origin, other.global_position, radius):
			continue
		if not applied and healer.monster_instance != null and is_instance_valid(healer.monster_instance):
			healer.monster_instance.play_heal_pulse()
		applied = true
		other.current_hp = minf(other.scaled_hp, other.current_hp + other.scaled_hp * fraction)
		if other.monster_instance != null and is_instance_valid(other.monster_instance):
			other.monster_instance.play_heal_glow()
		if other.resource.tier == 2 or other.is_captain():
			GEventBus.boss_hp_changed.emit(other.entity_id, other.current_hp, other.scaled_hp)
	return applied


## Hastes every OTHER live monster within the drummer's radius for
## haste_duration_seconds. Refreshes rather than stacks: the timer resets and
## the larger multiplier wins, so two drummers do not compound.
## Vengeful affix: on death, hastes every other live monster nearby (same
## refresh-not-stack rule as the drummer's pulse).
func _vengeful_burst(dead: MonsterEntity) -> void:
	var origin: Vector2 = dead.global_position
	for other in active_monsters:
		if other == dead or not is_instance_valid(other) or other.lifecycle_state != MonsterEntity.State.ACTIVE:
			continue
		if not WorldRange.within(origin, other.global_position, AFFIX_VENGEFUL_RADIUS_CELLS):
			continue
		_hasten(other, AFFIX_VENGEFUL_HASTE_MULT, AFFIX_VENGEFUL_HASTE_SECONDS)


## Refreshes `entity`'s haste: the timer restarts and the larger multiplier wins.
func _hasten(entity: MonsterEntity, multiplier: float, seconds: float) -> void:
	var current: float = entity.haste_multiplier if entity.haste_remaining > 0.0 else 1.0
	entity.haste_multiplier = maxf(current, multiplier)
	entity.haste_remaining = maxf(entity.haste_remaining, seconds)


## Captives (captives spec 2027-01-03): called with every MonsterEntity that walks in, before
## monster_spawned reports its health. Set by Captives.
var captor_source: Callable


## The live `entity` drags a villager, with its health and speed multiplied. Returns false, changing nothing, for one that can't
## keep a captive on a rope (MonsterResource.takes_captives) or is golden, risen or one of a
## swarm or brood.
## Example: make_captor(entity, 1.6, 0.85)
func make_captor(entity: MonsterEntity, hp_mult: float, speed_mult: float) -> bool:
	if not entity.resource.takes_captives or entity.affix in [AFFIX_GOLDEN, AFFIX_SWARMLING, AFFIX_SPLITLING, AFFIX_RISEN]:
		return false
	entity.scaled_hp *= hp_mult
	entity.current_hp *= hp_mult
	entity.scaled_speed *= speed_mult
	return true


## What a war totem reaches: every live monster within `reach` world units but bosses
## and those underground or swallowed (war-totems spec 2027-01-03).
func _totem_targets(center: Vector2, reach: float) -> Array[MonsterEntity]:
	var found: Array[MonsterEntity] = []
	for entity in active_monsters:
		if is_instance_valid(entity) and entity.lifecycle_state == MonsterEntity.State.ACTIVE and entity.resource.tier != 2 \
				and not entity.burrowed and entity.ambush_surface_remaining <= 0.0 and entity.swallowed_remaining <= 0.0 \
				and center.distance_to(entity.global_position) <= reach:
			found.append(entity)
	return found


## Fury Totem: the monsters in reach walk `multiplier` times as fast for `seconds`.
## Example: monster_manager.haste_around(center, 176.0, 1.4, 0.8)
func haste_around(center: Vector2, reach: float, multiplier: float, seconds: float) -> void:
	for entity: MonsterEntity in _totem_targets(center, reach):
		_hasten(entity, multiplier, seconds)


## Mending Totem: `share` of their max HP grows back on the monsters in reach.
## Example: monster_manager.mend_around(center, 176.0, 0.015)
func mend_around(center: Vector2, reach: float, share: float) -> void:
	for entity: MonsterEntity in _totem_targets(center, reach):
		if entity.current_hp <= 0.0 or entity.current_hp >= entity.scaled_hp:
			continue
		entity.current_hp = minf(entity.scaled_hp, entity.current_hp + entity.scaled_hp * share)
		if entity.monster_instance != null and is_instance_valid(entity.monster_instance):
			entity.monster_instance.play_heal_glow()
		if entity.is_captain():
			GEventBus.boss_hp_changed.emit(entity.entity_id, entity.current_hp, entity.scaled_hp)


## Stone Totem: `reduction` of tower damage glances off the monsters in reach for `seconds`.
## Example: monster_manager.shield_around(center, 176.0, 0.35, 0.8)
func shield_around(center: Vector2, reach: float, reduction: float, seconds: float) -> void:
	for entity: MonsterEntity in _totem_targets(center, reach):
		entity.stone_reduction = reduction
		entity.stone_remaining = seconds


## Mire Totem: a monster in reach that falls within `seconds` leaves `count` slimelets, each
## with `hp_share` of its health.
## Example: monster_manager.mire_around(center, 176.0, 2, 0.2, 0.8)
func mire_around(center: Vector2, reach: float, count: int, hp_share: float, seconds: float) -> void:
	for entity: MonsterEntity in _totem_targets(center, reach):
		entity.mire_slimelets = count
		entity.mire_hp_share = hp_share
		entity.mire_remaining = seconds


## What leaves no body leaves none either, nor does a brood or whatever already breaks
## into one, so nothing multiplies twice.
func _leaves_slimelets(entity: MonsterEntity) -> bool:
	return _leaves_corpse(entity) and entity.resource.monster_id != MIRE_SLIMELET \
			and not entity.resource.is_splitter() and entity.affix not in [&"splitting", AFFIX_SPLITLING]


func _haste_pulse(drummer: MonsterEntity) -> bool:
	var applied: bool = false
	var origin: Vector2 = drummer.global_position
	var res: MonsterResource = drummer.resource
	for other: MonsterEntity in _support_candidates(origin, res.haste_radius_cells):
		if other == drummer or not is_instance_valid(other) or other.lifecycle_state != MonsterEntity.State.ACTIVE:
			continue
		if not WorldRange.within(origin, other.global_position, res.haste_radius_cells):
			continue
		var current: float = other.haste_multiplier if other.haste_remaining > 0.0 else 1.0
		if current >= res.haste_speed_multiplier and other.haste_remaining >= res.haste_duration_seconds:
			continue
		_hasten(other, res.haste_speed_multiplier, res.haste_duration_seconds)
		applied = true
	return applied


## Snapshots what a splitter brood needs (the entity is queue_free()d right
## after _emit_death()). Never reached by wave-end force clears or breaches,
## which do not go through _emit_death(). `extra` (Splitting affix) adds the
## brood's "hp", "affix" and "body_scale" overrides; boss phase summons override "reward_scalar".
func _queue_split(entity: MonsterEntity, monster_id: StringName, count: int,
		extra: Dictionary = {}) -> void:
	var split: Dictionary = {
		"monster_id": monster_id,
		"count": count,
		"position": entity.path_anchor,  # children re-derive their own lane offsets
		"origin": entity.route_origin,
		"path": entity.current_path,
		"step": entity.path_step_index,
		"wave_index": entity.wave_index,
		"reward_scalar": entity.spawn_wave_reward_scalar,
	}
	split.merge(extra, true)
	_pending_splits.append(split)


## True when `monster_id` is a registered monster that splits on death (its
## death plays a goo splash, see MonsterDeathVFX). False for unknown ids.
func is_splitter_monster(monster_id: StringName) -> bool:
	var res: MonsterResource = _resource_table.get(monster_id) as MonsterResource
	return res != null and res.is_splitter()


## Spawns every queued brood. Children start where the parent fell, spread a
## few units apart so they read as separate bodies, and follow its route.
## Respects MAX_ACTIVE_MONSTERS like any other spawn.
func _spawn_pending_splits() -> void:
	if _pending_splits.is_empty():
		return
	var splits: Array[Dictionary] = _pending_splits
	_pending_splits = []
	for split: Dictionary in splits:
		var res: MonsterResource = _resource_table.get(split["monster_id"]) as MonsterResource
		if res == null:
			push_warning("[MonsterManager] split target '%s' not registered" % split["monster_id"])
			continue
		var path: Array[Vector2i] = split["path"] as Array[Vector2i]
		if path.is_empty():
			continue
		var count: int = split["count"] as int
		for i: int in count:
			if active_monsters.size() >= MAX_ACTIVE_MONSTERS:
				return
			var angle: float = TAU * float(i) / float(maxi(count, 1))
			var origin: Dictionary = split.duplicate()
			origin["position"] = (split["position"] as Vector2) + Vector2.from_angle(angle) * float(split.get("spread", SPLIT_SPREAD_PX))
			_spawn_entity(res, path[0], split["wave_index"] as int, _current_difficulty_tier,
					split["reward_scalar"] as float, origin)


## Blood Rush: a monster under the rule's share of its HP. Never a boss.
func _is_rushing(entity: MonsterEntity) -> bool:
	return _rule_rush > 0.0 and entity.resource.tier != 2 \
			and entity.current_hp < entity.scaled_hp * _rule_rush_below


## Blood Bond: a death heals the living monsters close by. Never a boss, whose
## escort dying around it would make the fight endless.
func _bond_heal(dead: MonsterEntity) -> void:
	var healed: bool = false
	for other: MonsterEntity in active_monsters:
		if other == dead or not is_instance_valid(other) or other.lifecycle_state != MonsterEntity.State.ACTIVE:
			continue
		if other.resource.tier == 2 or other.current_hp >= other.scaled_hp:
			continue
		if not WorldRange.within(dead.global_position, other.global_position, _rule_bond_cells):
			continue
		other.current_hp = minf(other.scaled_hp, other.current_hp + other.scaled_hp * _rule_bond_heal)
		healed = true
		if other.monster_instance != null and is_instance_valid(other.monster_instance):
			other.monster_instance.play_heal_glow()
		if other.is_captain():
			GEventBus.boss_hp_changed.emit(other.entity_id, other.current_hp, other.scaled_hp)
	if healed:
		GEventBus.monster_feat.emit(&"bond", dead.global_position)


## Restless Dead: an ordinary monster may stand up again where it fell, as the
## Risen body a necromancer raises (in this frame's Pass 4). Splitters already
## leave their brood. True when it rises, so it leaves no body to raise twice.
func _try_rise(entity: MonsterEntity) -> bool:
	if _rule_rise_chance <= 0.0 or entity.resource.tier != 0 or entity.resource.is_splitter() \
			or entity.affix == &"splitting" or not _leaves_corpse(entity):
		return false
	if affix_rng.randf() >= _rule_rise_chance:
		return false
	var body: Dictionary = _corpse_of(entity)
	body["hp"] = entity.scaled_hp * _rule_rise_hp
	body["affix"] = AFFIX_RISEN
	body["body_scale"] = 1.0
	_pending_splits.append(body)
	GEventBus.monster_feat.emit(&"raise", entity.global_position)
	return true


## Bosses, captains, necromancers, risen bodies, swarmlings and thieves on the
## run leave no body.
func _leaves_corpse(entity: MonsterEntity) -> bool:
	var res: MonsterResource = entity.resource
	if res.tier == 2 or res.is_necromancer() or entity.fleeing or entity.current_path.is_empty():
		return false
	return entity.affix != AFFIX_RISEN and entity.affix != AFFIX_SWARMLING and not entity.is_captain()


## Necromancer (2026-12-16): keeps a raisable snapshot of a killed monster (see
## _leaves_corpse). The oldest body is dropped past MAX_CORPSES.
func _record_corpse(entity: MonsterEntity) -> void:
	if not _leaves_corpse(entity):
		return
	if _corpses.size() >= MAX_CORPSES:
		_corpses.pop_front()
	_corpses.append(_corpse_of(entity))


## What raising `entity` later needs, since the entity is freed after its death.
func _corpse_of(entity: MonsterEntity) -> Dictionary:
	return {
		"monster_id": entity.resource.monster_id,
		"count": 1,
		"position": entity.path_anchor,
		"origin": entity.route_origin,
		"path": entity.current_path,
		"step": entity.path_step_index,
		"wave_index": entity.wave_index,
		"reward_scalar": entity.spawn_wave_reward_scalar,
		"max_hp": entity.scaled_hp,
		"died_at": _corpse_clock,
		"world": entity.global_position,
	}


## Raise cycle: when the timer runs out the necromancer raises the bodies in
## reach (a success restarts the full interval; none in reach retries after
## RAISE_RETRY_SECONDS). A stun holds the timer.
func _tick_raise(entity: MonsterEntity, delta: float) -> void:
	if entity.stun_remaining > 0.0:
		return
	entity.raise_cooldown_remaining -= delta
	if entity.raise_cooldown_remaining > 0.0:
		return
	var raised: int = raise_corpses(entity)
	entity.raise_cooldown_remaining = entity.resource.raise_interval_seconds if raised > 0 \
			else RAISE_RETRY_SECONDS


## Queues up to the necromancer's raise_count of the nearest fresh bodies within
## raise_radius_cells as risen copies (raise_hp_fraction of their max HP, on
## their own route from where they fell). Each body is used up. Returns how
## many were raised; they appear in this frame's Pass 4.
## Example: `manager.raise_corpses(necromancer)` -> 2
func raise_corpses(necromancer: MonsterEntity) -> int:
	var res: MonsterResource = necromancer.resource
	var origin: Vector2 = necromancer.global_position
	var raised: int = 0
	while raised < res.raise_count:
		var best: int = -1
		var best_dist: float = INF
		for i: int in _corpses.size():
			var corpse: Dictionary = _corpses[i]
			if _corpse_clock - (corpse["died_at"] as float) > CORPSE_LIFETIME_SECONDS:
				continue
			var at: Vector2 = corpse["world"] as Vector2
			if not WorldRange.within(origin, at, res.raise_radius_cells):
				continue
			var d: float = origin.distance_squared_to(at)
			if d < best_dist:
				best_dist = d
				best = i
		if best < 0:
			break
		var body: Dictionary = _corpses[best]
		_corpses.remove_at(best)
		body["hp"] = (body["max_hp"] as float) * res.raise_hp_fraction
		body["affix"] = AFFIX_RISEN
		body["body_scale"] = 1.0
		_pending_splits.append(body)
		raised += 1
	if raised > 0:
		if necromancer.monster_instance != null and is_instance_valid(necromancer.monster_instance):
			necromancer.monster_instance.play_raise_cast()
		GEventBus.monsters_raised.emit(necromancer.entity_id, raised, origin)
	return raised


## Bodies a necromancer could still raise (fresh ones only). For tests and UI.
func get_corpse_count() -> int:
	var n: int = 0
	for corpse: Dictionary in _corpses:
		if _corpse_clock - (corpse["died_at"] as float) <= CORPSE_LIFETIME_SECONDS:
			n += 1
	return n


## Carry cycle: when the timer runs out the carrier drops its next load if a
## lane cell is under it (a drop restarts the full interval; none in reach
## retries after CARRY_RETRY_SECONDS). A stun holds the timer.
func _tick_carry(entity: MonsterEntity, delta: float) -> void:
	if entity.carry_drops_left <= 0 or entity.stun_remaining > 0.0:
		return
	entity.carry_cooldown_remaining -= delta
	if entity.carry_cooldown_remaining > 0.0:
		return
	entity.carry_cooldown_remaining = entity.resource.carry_interval_seconds if drop_cargo(entity) \
			else CARRY_RETRY_SECONDS


## Drops one load (carry_count of carry_monster_id) from a carrier onto the
## ground route cell nearest to it, if one is within CARRY_DROP_REACH_CELLS.
## The cargo walks that lane from there to the gate, with normal wave scaling
## and rewards, and falls in from above in this frame's Pass 4 (a ground boss
## carrier lays it in place instead: no fall-in). Returns false
## (nothing dropped) when the carrier is empty, off the lane or the cargo id is
## unknown.
## Example: `manager.drop_cargo(broodmother)` -> true
func drop_cargo(carrier: MonsterEntity) -> bool:
	var res: MonsterResource = carrier.resource
	if carrier.carry_drops_left <= 0 or not res.is_carrier():
		return false
	var cargo: MonsterResource = _resource_table.get(res.carry_monster_id) as MonsterResource
	if cargo == null or _pathfinding == null:
		return false
	var spawn_cell: Vector2i = _grid.world_to_cell(carrier.route_origin)
	# The load heads for the gate its carrier was making for.
	var route: Array[Vector2i] = _pathfinding.find_path_to(spawn_cell, carrier.current_path.back()) \
			if gate_source.is_valid() and not carrier.current_path.is_empty() \
			else _pathfinding.find_path(spawn_cell, cargo.tier)
	if route.is_empty():
		return false
	var here: Vector2 = carrier.global_position
	var best: int = -1
	var best_dist: float = INF
	for i: int in route.size():
		var d: float = here.distance_squared_to(_grid.cell_to_world(route[i]))
		if d < best_dist:
			best_dist = d
			best = i
	var landing: Vector2 = _grid.cell_to_world(route[best])
	if not WorldRange.within(here, landing, CARRY_DROP_REACH_CELLS):
		return false
	_pending_splits.append({
		"monster_id": res.carry_monster_id,
		"count": res.carry_count,
		"position": landing,
		"origin": carrier.route_origin,
		"path": route,
		"step": best,
		"wave_index": carrier.wave_index,
		"reward_scalar": carrier.spawn_wave_reward_scalar,
		"dropped": res.is_flying(),
	})
	carrier.carry_drops_left -= 1
	if carrier.monster_instance != null and is_instance_valid(carrier.monster_instance):
		carrier.monster_instance.play_cargo_release()
	GEventBus.carrier_dropped.emit(carrier.entity_id, res.carry_count, landing)
	return true
