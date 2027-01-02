class_name Hero
extends CharacterBody2D

## Hero stat storage, stat resolution (Formula 1), movement, and grid position tracking.
##
## Design: design/gdd/hero.md (TR-hero-001, TR-hero-006)
## ADR: docs/architecture/adr-0010-hero-tower-synced-class.md — "Stat Resolution — Formula 1"
## Story: production/epics/epic-02-core-combat/story-001-hero-stat-resolution.md (stats)
## Story: production/epics/epic-02-core-combat/story-002-hero-movement.md (movement, S4-04)
## Story: production/epics/epic-02-core-combat/story-008-hero-lifecycle.md (lifecycle,
## death, and SaveRestorer implementation — see Story-008 sections near the bottom of
## this file)
##
## Scene root is CharacterBody2D per docs/architecture/control-manifest.md Core Layer Rules
## (required for move_and_slide()). Story-001 implements ONLY stat storage and
## get_effective_stat(). Story-002 (this addition) implements omnidirectional movement
## (Rule 26), collision with BLOCKED/tower-occupied cells (Rule 27), and grid-cell-change
## position tracking + hero_position_changed emission (Rule 28). Tower Cache / Tower
## Affinity (ADR-0010, story-005) is implemented below. Auto-attack damage (story-003)
## is also already implemented. Tower-Synced Class proximity accumulation and the 30s
## primary-class unlock/lock (ADR-0010, story-006) are implemented below too — story-006
## deliberately implements only ADR-0010's simpler 30s-primary-unlock subset (locking
## immediately in _physics_process on threshold crossing); the ADR's fuller 90s
## deep-unlock and SCOUT-phase-entry primary/secondary computation are out of scope,
## deferred to a later story.
##
## Control manifest requirement: all stat reads go through get_effective_stat() — no other
## system may read _base_stats / _flat_bonuses / _additive_bonuses directly, and effective
## (resolved) values are never cached as persistent fields; they are always recomputed.
##
## Control manifest requirement (Core Layer, ADR-0002): input polling happens in _process(),
## movement (move_and_slide()) happens in _physics_process(). The raw Input.get_vector() read
## is cached to _input_direction in _process() each frame; _physics_process() consumes the
## cached value. This differs from story-002's own Implementation Notes code sketch (which
## reads Input directly inside _physics_process) — the control manifest is the authoritative
## source and takes precedence over the story's illustrative sketch.
##
## Collision layer convention — see ADR-0015 (docs/architecture/adr-0015-collision-layer-convention.md)
## for the full table and rationale. Summary: Layer 1 = environment (BLOCKED-cell tilemap
## collision shapes, tower physics bodies — neither built yet as of ADR-0015); Layer 2 = hero.
## Hero: collision_layer = 2, collision_mask = 1 (hero collides against environment only;
## hero never blocks or is blocked by monsters, which are Area2D and do not participate in
## move_and_slide() collision response regardless of layer/mask).

## Formula 1 additive-bonus clamp bounds (ADR-0010): floor -0.75 -> 0.25x multiplier,
## cap +3.00 -> 4.0x multiplier.
const ADDITIVE_BONUS_FLOOR: float = -0.75
const ADDITIVE_BONUS_CAP: float = 3.0

## Per-stat post-formula caps, diminishing-curve constants, collision radius
## and auto-attack interval live in HeroTuning (res://assets/data/hero/
## hero_tuning.tres, 2026-11-04; were constants here). Leave `tuning` null to
## use the shared file; tests may assign their own.
@export var tuning: HeroTuning = null

## Story-002 collision layer/mask — see ADR-0015 (class doc comment above) for the
## full convention. Layer 1 = environment (BLOCKED tilemap + towers); Layer 2 = hero.
const COLLISION_LAYER_ENVIRONMENT: int = 1
const COLLISION_LAYER_HERO: int = 2


## Story-003 (S4-05) crit multiplier base (GDD event-bus.md / ADR-0010).
## Hero Combat & Stats Redesign (2026-09-18): base changed 1.75 -> 1.5 per
## the reconciled source doc. Now folded INTO get_effective_stat(&"crit_
## multiplier")'s own return value by _apply_stat_cap() below — callers no
## longer add this constant on top (see that function).
const CRIT_MULTIPLIER_BASE: float = 1.5

## Story-005 (ADR-0010 Formula 2): Tower Affinity sqrt-scaling reference tower count
## and the multiplier's hard cap.
const TOWERS_AFFINITY_REFERENCE: float = 16.0
const TOWER_AFFINITY_BONUS_CAP: float = 2.0

## Story-006 (ADR-0010 Tower-Synced Class): Chebyshev radius, in grid cells, within
## which the hero accumulates per-archetype proximity time toward a class unlock.
const CLASS_PROXIMITY_RADIUS: int = 3
## Name of the water slow (spec 2026-11-07-3d-terrain §4.3). Water-crossing
## equipment cancels it through set_water_immunity().
const WATER_DEBUFF_KEY: StringName = &"terrain_water"

## Story-006: cumulative seconds of proximity required to unlock a primary class.
## This story implements ONLY the 30s primary unlock (story-006 scope decision).
## ADR-0010's fuller model additionally defines a 90s "deep unlock"
## (CLASS_UNLOCK_THRESHOLD_ADVANCED_S) and SCOUT-phase-entry primary/secondary
## class computation from highest/second-highest proximity time among all
## unlocked classes — both are explicitly out of scope here per story-006's Out
## of Scope section (deferred to Story 007/008). This story's simpler model locks
## the FIRST archetype to cross 30s, immediately, inside _physics_process.
const CLASS_UNLOCK_THRESHOLD_S: float = 30.0

## Story-007 (TR-hero-005): per-skill base cooldown, keyed by skill StringName ID.
## TD-hero-006 (fixed 2026-09-02): self-populated at _ready() from
## GGameDataRegistry's real 32-skill SkillDefinitionResource catalogue
## (res://assets/data/skills/definitions/) if empty — see _ready()'s
## self-populate block. Previously read the legacy SkillResource pipeline
## (res://assets/data/skills/, 4 unrelated skill_ids with zero overlap with
## the real catalogue), which meant every real, player-equippable skill had
## no cooldown data and no damage — see TD-hero-006 in
## docs/tech-debt-register.md for the full bug. _inject_skill_data() (test
## seam, below) still overrides this wholesale for tests, matching the
## established MonsterManager/TowerSystem self-populate-if-empty pattern (S5-01).
##
## Epic 08 / ADR-0030 correction (Story 003, 2026-07-19): this field previously
## sat alongside a second `_ultimate_lookup` Dictionary + `_recompute_ultimate()`
## — Hero independently deriving the Ultimate from raw skill IDs via a
## combo-key lookup (TD-hero-002's original MVP mechanism). ADR-0030 (Hero
## Skill Build) explicitly forbids this: Hero Skill Build now owns Ultimate
## derivation entirely (category-profile -> shape -> Ultimate ID, a pure
## function), and Hero only ever applies the `ultimate_id` it receives via
## `ultimate_skill_changed`, verbatim, via _on_ultimate_skill_changed() below —
## never re-deriving it. `_ultimate_lookup`/`_recompute_ultimate()` removed;
## `UltimateComboTable.combos` (the old derivation table) is now unused by
## Hero, but `UltimateComboTable.ultimate_cooldowns` remains — Ultimate
## cooldown is content data keyed by ultimate_id, an unrelated concern this
## ADR does not touch.
##
## Declared directly as a `var` field (not `const` + a separate mutable copy) —
## see git history for the empty-literal-typed-Dictionary engine quirk this
## avoids (Godot 4.6.2, found via real test execution during Story 007).
var _skill_cooldowns: Dictionary[StringName, float] = {}

## Base stat values, set from HeroResource at mission start (wired in a later story).
## Keys are the 13 stat StringNames from design/gdd/hero.md, e.g. &"max_hp",
## &"physical_attack", &"move_speed", &"cdr", &"crit_chance", &"armor", &"magic_attack",
## &"attack_range", &"elemental_resist_fire", &"elemental_resist_frost", &"lifesteal",
## &"tower_affinity", &"crit_multiplier", &"luck".
var _base_stats: Dictionary[StringName, float] = {}

## Hero Leveling System (2026-09-19): persistent (cross-mission) level/XP —
## see docs/superpowers/specs/2026-09-19-hero-leveling-design.md. Resets to
## 1/0 only via reset_to_defaults() (called on a fresh/malformed save load,
## which is also this project's own established "new adventure" reset
## trigger — see that field's own doc comment precedent on _proximity_time).
var _current_level: int = 1
var _current_xp: int = 0
## Difficulty reward multiplier (DifficultyRewards), pushed in by the mission
## scene at launch. Scales every XP grant in _grant_xp(); 1.0 = Normal.
var _reward_multiplier: float = 1.0

## Hero Leveling System (2026-09-19), Critical fix (found in final review):
## the running total of every class-specific level-up bonus stat delta
## ever granted (Section 3.4's every-5th-level reward). Persisted directly
## rather than re-derived from _current_level, because it depends on
## whichever Primary class was active at EACH historical qualifying
## level-up -- which can differ from the Hero's CURRENT Primary class if
## the player has since changed it. Re-deriving from the current class
## would silently rewrite history for that case. Keys are the real
## stat StringNames (e.g. &"physical_attack"), matching CLASS_LEVEL_BONUS's
## own bonus_stat values.
var _accumulated_class_bonuses: Dictionary[StringName, float] = {}

## Level cap (Section 3.3 of the governing spec) — no further XP/levels
## past this point; excess XP at the cap is discarded, never banked.
const LEVEL_CAP: int = 50
## Flat growth per level, every level, whatever the class.
const LEVEL_MAX_HP_GROWTH: float = 10.0
const LEVEL_ATTACK_GROWTH: float = 2.0

## Formula L2 (kill XP bands). Keys match MonsterResource.tier's own
## 0/1/2 convention (STANDARD/ELITE/BOSS).
const KILL_XP_BY_TIER: Dictionary[int, int] = {0: 5, 1: 15, 2: 100}
const KILL_XP_OUTER_BAND_MULTIPLIER: float = 0.5
const KILL_XP_OUTER_BAND_RANGE_MULTIPLIER: float = 2.0
const WAVE_COMPLETION_XP: int = 25
const MISSION_COMPLETION_XP: int = 150
## Hero-damage spec §4.5: fraction of max HP recovered at each wave clear (first-pass tuning
## knob, unplaytested). Lifesteal remains the way to sustain beyond this.
const WAVE_CLEAR_HEAL_FRACTION: float = 0.25

## Retargeted 2026-09-20 to match design/gdd/hero-class-catalogue.md's real
## Primary perk per class (the catalogue existed since 2026-08-27, predating
## this mapping's original placeholder values, which were invented before
## that catalogue was known/reconciled). Each class's PRIMARY perk was
## chosen since this schema supports only one bonus per class per qualifying
## level: physical -> Bulwark Stance (flat Armor), ranged -> Extended Reach
## (Attack Range), elemental -> Arcane Attunement (Magic Attack, already
## correctly targeted before this change), support -> Field Medic
## (Lifesteal) -- support previously targeted CDR, which is that class's
## SECONDARY perk (Efficient Casting), not Primary; switched to match.
## Amounts are this system's own per-level increments (the catalogue's own
## safe ranges are one-time totals, not per-level -- see each entry below
## for how the chosen increment maps to the catalogue's stated range across
## the 10 qualifying levels between 5 and 50). Each entry: [stat_name, amount].
const CLASS_LEVEL_BONUS: Dictionary[StringName, Array] = {
	&"physical": [&"armor", 2.0],  ## Bulwark Stance; 10 levels -> +20, catalogue's own upper bound (+8 to +20)
	&"ranged": [&"attack_range", 6.0],  ## Extended Reach; 10 levels -> +60 world units (~27% of the 220 placeholder base, within the catalogue's +15%-30% range)
	&"elemental": [&"magic_attack", 1.0],  ## Arcane Attunement -- unchanged, already the right stat
	&"support": [&"lifesteal", 0.01],  ## Field Medic; 10 levels -> +10% (within the catalogue's +8%-15% range)
}
const SKILL_POINT_LEVEL_INTERVAL: int = 5
## Formula L1 growth per level. 1.15 -> 1.067 on 2026-11-02 (progression-
## targets.md, campaign + endgame pacing): the cap (50) now lands near
## mission 65 instead of ~1,500.
const XP_CURVE_GROWTH: float = 1.067
## Reserved sentinel for a level-derived skill_tree_point_earned emission --
## real tower ids from Tower Mastery's own emissions are always >= 0.
const LEVEL_DERIVED_SKILL_POINT_SOURCE_ID: int = -1

## Formula L1: xp_required(level) = floor(100 * XP_CURVE_GROWTH^(level-1)). Pure,
## static — no instance state, matching this file's established
## _diminishing_curve()/_apply_tower_affinity_bonus() precedent for
## formula helpers.
static func _xp_required_for_level(level: int) -> int:
	return int(floor(100.0 * pow(XP_CURVE_GROWTH, float(level - 1))))


## Formula L2: resolves kill XP for one monster death by distance band.
## Returns 0 if the death is outside both bands. Reads MonsterDiedEvent's
## own world_position/tier fields directly -- never _monster_cache, which
## _on_monster_died() erases the entry from before XP would resolve in
## some call orderings.
## Finding I2 (final review, 2026-09-19): a monster force-removed at
## wave-end (kill_source == "wave_end") is not a real kill -- matches
## ResourceEconomy._process_drops()'s own identical first-check convention
## for the same reason (MonsterDiedEvent's own doc comment: "Resource
## Economy must filter kill_source == 'wave_end' and suppress drop
## resolution" -- Hero Leveling is a second reward consumer subject to the
## same rule, just not originally called out for it).
func _resolve_kill_xp_band(payload: MonsterDiedEvent) -> int:
	if payload.kill_source == "wave_end":
		return 0
	var base_xp: int = roundi(KILL_XP_BY_TIER.get(payload.tier, 0) * MonsterManager.affix_reward_multiplier(payload.affix))
	if base_xp <= 0:
		return 0
	if is_direct_kill(payload):
		return base_xp
	var attack_range: float = get_effective_stat(&"attack_range")
	var distance: float = global_position.distance_to(payload.world_position)
	if distance <= attack_range * KILL_XP_OUTER_BAND_RANGE_MULTIPLIER:
		return int(floor(float(base_xp) * KILL_XP_OUTER_BAND_MULTIPLIER))
	return 0


## Formula L3: single entry point for every XP source. Resolves every
## level threshold crossed by this one grant (never just the first),
## applying Task 1/3's flat growth per level and emitting
## hero_xp_gained/hero_leveled_up. amount <= 0 is a silent no-op (a kill
## outside both bands, or a not-yet-authored zero-XP source, must never
## emit a spurious hero_xp_gained(0, ...)).
func _grant_xp(amount: int) -> void:
	# Scholar temperament (menagerie-rehoming spec): HABITAT bonus on every XP source.
	amount = roundi(float(amount) * _reward_multiplier * (1.0 + GMenagerie.trait_bonus(Temperament.SCHOLAR)))
	if amount <= 0:
		return
	if _current_level >= LEVEL_CAP:
		return
	_current_xp += amount
	var level_before: int = _current_level
	while _current_level < LEVEL_CAP and _current_xp >= _xp_required_for_level(_current_level + 1):
		_current_xp -= _xp_required_for_level(_current_level + 1)
		_current_level += 1
		_apply_level_up_rewards()
		GEventBus.hero_leveled_up.emit(_current_level)
	if _current_level >= LEVEL_CAP:
		_current_xp = 0
	# Finding I3 (final review, 2026-09-19): emitted AFTER the level-up loop
	# (was emitted before it, so new_level was the pre-grant level, not the
	# resulting one -- contradicted this signal's own doc comment).
	GEventBus.hero_xp_gained.emit(amount, _current_level)
	_broadcast_xp()
	if _current_level > level_before:
		_celebrate_level_up()


## Tells the HUD how far the hero is toward the next level (0 needed = at the cap).
func _broadcast_xp() -> void:
	var needed: int = 0 if _current_level >= LEVEL_CAP else _xp_required_for_level(_current_level + 1)
	GEventBus.hero_xp_progress_changed.emit(_current_level, _current_xp, needed)


## Level-up flourish (2026-12-23, GDD hero.md Rule 32a): once per XP grant, however
## many levels it crossed. In a fight the hero is healed by a share of max HP
## (which also refreshes the HP bar after max HP grew) and cheers.
func _celebrate_level_up() -> void:
	apply_heal(roundi(_max_hp * _tuning().level_up_heal_share))
	if _model != null and is_instance_valid(_scenery) and _current_hp > 0.0:
		# Standing still, the cheer turns to the player; on the move it keeps the heading.
		var facing: Vector2 = Vector2.DOWN if velocity.is_zero_approx() else Vector2.ZERO
		_model.play_cheer(facing, _scenery.get_z_stretch())


## Flat per-level stat growth (Section 3.4's first bullet) -- applies
## unconditionally, every level, regardless of Primary class designation.
## Task 4 extends this same function with the every-5th-level Skill Tree
## point + class bonus (gated on _current_level % 5 == 0), appended at the
## end of this function's body, not a separate call site -- see Task 4's
## own Step 1.
func _apply_level_up_rewards() -> void:
	_base_stats[&"max_hp"] = _base_stats.get(&"max_hp", 0.0) + LEVEL_MAX_HP_GROWTH
	_base_stats[&"physical_attack"] = _base_stats.get(&"physical_attack", 0.0) + LEVEL_ATTACK_GROWTH
	_base_stats[&"magic_attack"] = _base_stats.get(&"magic_attack", 0.0) + LEVEL_ATTACK_GROWTH
	# Finding M6 (final review): keep _max_hp's live cache in sync with the
	# just-raised base stat immediately, not only at the next
	# reset_to_defaults() call -- the HP bar/overheal clamp both read
	# _max_hp, not get_effective_stat(&"max_hp"), directly.
	_max_hp = get_effective_stat(&"max_hp")

	if _current_level % SKILL_POINT_LEVEL_INTERVAL != 0:
		return
	if _primary_class == &"":
		return
	GEventBus.skill_tree_point_earned.emit(String(_primary_class), LEVEL_DERIVED_SKILL_POINT_SOURCE_ID)
	var bonus_entry: Array = CLASS_LEVEL_BONUS.get(_primary_class, [])
	if bonus_entry.is_empty():
		return
	var bonus_stat: StringName = bonus_entry[0] as StringName
	var bonus_amount: float = bonus_entry[1] as float
	_base_stats[bonus_stat] = _base_stats.get(bonus_stat, 0.0) + bonus_amount
	# Finding C1 (final review): also record into the persisted running
	# total, so this exact bonus survives apply_placeholder_base_stats()'s
	# per-mission _base_stats reseed via _reapply_persistent_level_growth()
	# below -- see that function and _accumulated_class_bonuses's own doc
	# comment for why this can't just be re-derived from the current
	# Primary class instead.
	_accumulated_class_bonuses[bonus_stat] = _accumulated_class_bonuses.get(bonus_stat, 0.0) + bonus_amount
	_max_hp = get_effective_stat(&"max_hp")

## Finding C1 (final review, 2026-09-19): re-applies every persistent
## level-up reward on top of a freshly-reseeded _base_stats dict.
## Universal growth (+10 HP/+2 Physical Attack/+2 Magic Attack per level)
## is purely deterministic from _current_level, so it's recomputed fresh
## here rather than stored separately. The class bonus portion is NOT
## recomputed -- it's added back verbatim from _accumulated_class_bonuses,
## which was built up historically at the moment each qualifying level-up
## actually occurred (see that field's own doc comment for why).
func _reapply_persistent_level_growth() -> void:
	var levels_gained: int = _current_level - 1
	if levels_gained > 0:
		_base_stats[&"max_hp"] = _base_stats.get(&"max_hp", 0.0) + LEVEL_MAX_HP_GROWTH * float(levels_gained)
		_base_stats[&"physical_attack"] = _base_stats.get(&"physical_attack", 0.0) + LEVEL_ATTACK_GROWTH * float(levels_gained)
		_base_stats[&"magic_attack"] = _base_stats.get(&"magic_attack", 0.0) + LEVEL_ATTACK_GROWTH * float(levels_gained)
	for stat: StringName in _accumulated_class_bonuses:
		_base_stats[stat] = _base_stats.get(stat, 0.0) + _accumulated_class_bonuses[stat]

## Stopgap values for apply_placeholder_base_stats() below — see that
## method's own doc comment. Deduplicated 2026-09-17 from two identical
## copies (the_gap.gd's and mission_scene.gd's own _set_hero_placeholder_
## stats(), byte-for-byte the same dict) into this single source of truth.
const PLACEHOLDER_BASE_STATS: Dictionary[StringName, float] = {
	&"max_hp": 500.0,
	&"physical_attack": 25.0,
	&"move_speed": 220.0,
	&"cdr": 0.0,
	&"crit_chance": 0.1,
	&"armor": 0.0,
	&"magic_attack": 10.0,
	&"attack_range": 220.0,
	&"elemental_resist_fire": 0.0,
	&"elemental_resist_frost": 0.0,
	&"lifesteal": 0.0,
	&"tower_affinity": 1.0,
	&"crit_multiplier": 0.0,
	&"luck": 0.0,
}

## Alias kept for existing callers/tests; the list (and its maintenance
## note) lives in EquipmentBonuses.FAN_OUT_STATS.
const EQUIPMENT_FAN_OUT_STATS: Array[StringName] = EquipmentBonuses.FAN_OUT_STATS

## Flat (pre-multiplier) bonuses from gear, skills, etc.
var _flat_bonuses: Dictionary[StringName, float] = {}

## Additive percentage bonuses summed before the Formula 1 multiplier is applied
## (e.g. +0.10 means +10% before clamping).
var _additive_bonuses: Dictionary[StringName, float] = {}

## Hero Skill Tree expansion spec §7.4: permanent bonuses from bought Roots,
## fork nodes, keystones and bridges. Own bucket so _recompute_equipment_bonuses()
## (which replaces the equipment buckets wholesale) never touches it.
var _tree_flat: Dictionary[StringName, float] = {}
var _tree_additive: Dictionary[StringName, float] = {}

## Equipment-set-effects spec §3.5: transient stat modifiers set by
## SetEffectController (source key -> {stat: additive fraction}). Kept
## separate from _additive_bonuses so _recompute_equipment_bonuses() (which
## rebuilds that bucket wholesale) can never wipe a live buff. Never saved.
var _effect_modifiers: Dictionary[StringName, Dictionary] = {}
## Seconds left on the water slow (WATER_DEBUFF_KEY); > 0 means active.
var water_debuff_remaining: float = 0.0
var _water_immune: bool = false
## Authored y of each visual child lifted by set_visual_lift() (node name -> y).
var _visual_base_y: Dictionary = {}

## 3D look (ADR-0045): assets/art/units3d/<MODEL_ID>.glb, from
## tools/asset-pipeline/blender/hero_model.py. See set_scenery().
const MODEL_ID: StringName = &"hero_warden"
## Equipment slots worn on the 3D model, each item as
## assets/art/units3d/gear/<item_id>.glb (tools/asset-pipeline/blender/gear_model.py).
const MODEL_GEAR_SLOTS: Array[String] = ["helmet", "chest", "gloves", "pants", "boots", "main_hand", "offhand"]
## Carried when no main-hand item with a 3D model is equipped.
const MODEL_DEFAULT_WEAPON: StringName = &"hero_hammer"
## The Warden-Smith's own outfit: worn in every slot without an equipped item.
## Off-hand stays empty.
const MODEL_DEFAULT_GEAR: Dictionary[String, StringName] = {
	"helmet": &"hero_helm", "chest": &"hero_cuirass", "gloves": &"hero_gauntlets",
	"pants": &"hero_greaves", "boots": &"hero_boots", "main_hand": MODEL_DEFAULT_WEAPON,
}
## Drawn instead of the main-hand weapon in the Longshot stance (Rule 6b).
const MODEL_LONGSHOT_WEAPON: StringName = &"hero_crossbow"
var _scenery: Hd2dScenery = null
var _model: UnitModel3D = null
var _model_last_position: Vector2 = Vector2.ZERO

## Cached per-stat sum of _effect_modifiers, refolded only on set/clear.
var _effect_additive: Dictionary[StringName, float] = {}

## Skill secondary effects spec (2026-10-07): timed FLAT stat buffs from skill
## casts (lifesteal_bonus), key -> {&"stats": {stat: flat}, &"remaining": s}.
## Flat, not additive: an additive fraction on a 0-base stat like lifesteal
## would do nothing. Ticked in _physics_process(); never saved.
var _timed_flat_buffs: Dictionary[StringName, Dictionary] = {}
## Chain: extra targets must sit within this many cells of the previous one.
const CHAIN_RADIUS_CELLS: float = 3.0
## Skill modifiers (Rule 14): the shield from striking monsters holds this long and
## grows to this share of max HP; the damage casts add to each other likewise.
const FORTIFY_KEY: StringName = &"modifier:fortify"
const FORTIFY_SECONDS: float = 5.0
const FORTIFY_CAP: float = 0.2
const SURGE_KEY: StringName = &"modifier:surge"
const SURGE_SECONDS: float = 10.0
const SURGE_CAP: float = 0.3
## Casts so far of the skills that count them (HeroSkillEffectResource.nth_cast).
var _cast_counts: Dictionary[StringName, int] = {}
## Dash Strike (2026-12-08): every monster within this many cells of the dash
## line is struck; the dash stops half this far short of its target.
const DASH_HIT_HALF_WIDTH_CELLS: float = 1.0

## A skill pressed this many seconds before its cooldown ends is cast the moment
## it is ready, so an early press is never lost.
const SKILL_BUFFER_S: float = 0.3
var _queued_slot: int = -1

## Warding Stone (2026-12-08): live wards from ward, totem and channel skills,
## each {&"skill_id": StringName, &"position": Vector2, &"follows": bool,
## &"remaining": float, &"pulse_left": float}. A channel follows the hero. Ticked in _process(); cleared on death and when
## every monster is dropped. Never saved.
var _wards: Array[Dictionary] = []

## Set defensive effects spec §3.5: damage-absorbing shields by source key
## (SetEffectController owns durations). Absorbed before HP in
## _on_hero_damage_taken(), in insertion order. Never saved.
var _shields: Dictionary[StringName, int] = {}

## Rule 28: last grid cell the hero occupied. Sentinel (-1, -1) guarantees the
## first _update_position_tracking() call always emits, since (-1, -1) is never
## a valid on-grid cell.
var _prev_cell: Vector2i = Vector2i(-1, -1)

## Rule 26: raw directional input, polled in _process() and consumed by
## _physics_process(). Not normalized here — normalization happens at the point
## of use (_handle_movement()) per the story's documented formula.
var _input_direction: Vector2 = Vector2.ZERO
## False while the gamepad drives the build cursor: the hero ignores the stick and held keys.
var input_enabled: bool = true

## Dodge roll (2026-12-23): seconds left in the current roll, of its
## invulnerability and until the next roll, and the roll's unit direction.
var _roll_remaining: float = 0.0
var _roll_invulnerable_remaining: float = 0.0
var _roll_cooldown_remaining: float = 0.0
var _roll_direction: Vector2 = Vector2.ZERO
## Sprint (2026-12-24): the key is held, the hero is sprinting, and the seconds
## left before a winded hero can sprint again.
var _sprint_held: bool = false
var _sprinting: bool = false
var _winded_remaining: float = 0.0
## The last way the hero walked: a roll from standing goes there.
var _facing: Vector2 = Vector2.RIGHT

## Story-003 (S4-05): local monster cache (ADR-0010 — Hero never holds direct Monster
## node references; target acquisition reads only from this cache).
## Keyed by entity_id: int → {cell: Vector2i, hp: float, monster_id: StringName,
## tier: int, path_step: int}.
## "hp" is seeded once from monster_spawned's hp_max and never updated afterward —
## intentionally mirroring Tower System's shipped monster-cache limitation (ADR-0007
## precedent); this story does not subscribe to monster_damage_taken to "fix" that.
## "tier" is cached once at spawn from GameDataRegistry (immutable per monster type),
## avoiding a registry lookup on every attack.
var _monster_cache: Dictionary = {}
## Gridless ranges (option C, 2026-11-04): monster_position_source(entity_id) -> Vector2
## (Vector2.INF when unknown), injected by MissionScene. Unset = cached cell centres.
var monster_position_source: Callable = Callable()
## Burrowers (2026-12-07): monster_targetable_source(entity_id) -> bool, false
## while the monster is underground. Injected by MissionScene; unset = all targetable.
var monster_targetable_source: Callable = Callable()

const CombatRegistry = preload("res://src/core/monster/combat_registry.gd")
## Live route distance and HP, bound by the mission. Null in unit fixtures.
var combat_registry: CombatRegistry

## Story-003 (S4-05): auto-attack cadence timer (ADR-0010 Engine Note — Timer node,
## not _physics_process). Built and started in _ready().
var _attack_timer: Timer

## Three-hit combo (2026-12-23, GDD Rule 6a): the blow that slams.
const COMBO_FINISHER: int = 2
## A bomb leaves the hand this soon after the throwing swing starts.
const THROW_LEAD_SECONDS: float = 0.08
## The next blow (0-2), seconds before the combo starts over, and whether the
## model is already winding up for the next blow.
var _combo_step: int = 0
var _combo_hold_remaining: float = 0.0
var _swing_started: bool = false
## Combat stance (Rule 6b, 2026-12-24): false = Close, true = Longshot.
var _longshot: bool = false
## Hammering on a damaged tower (Rule 26d); set by HeroRepair.
var _repairing: bool = false
## Monsters the hero's bolts have hit: killing one is a direct kill at any distance.
var _bolt_hits: Dictionary[int, bool] = {}

## Story-005 (ADR-0010): unified tower cache — Hero never holds a direct Tower node
## reference; populated and maintained exclusively via the tower_placed / tower_removed /
## tower_destroyed EventBus signals. Keyed by tower_id: int -> {archetype: StringName,
## cell: Vector2i}. Untyped Dictionary, matching _monster_cache's existing style.
var _tower_cache: Dictionary = {}

## Story-005 field only — default empty (&"") means no primary class is designated yet,
## in which case ALL cached towers count as qualifying for Tower Affinity (see
## _count_qualifying_towers()). Story-006 populates this via proximity/class-unlock
## logic; this story only needs the field to exist so the qualifying-tower filter has
## something to check.
var _primary_class: StringName = &""

## Story-006 (ADR-0010): per-archetype cumulative proximity time in seconds,
## accumulated only while _proximity_active is true and the class is not yet
## locked. Keyed by archetype StringName.
var _proximity_time: Dictionary[StringName, float] = {}

## Story-006: gates the _physics_process proximity-accumulation loop. Flipped
## exactly once per phase transition via the mission_phase_changed subscription
## (_on_mission_phase_changed) — never recomputed per-frame, per the control
## manifest guardrail. True during WAVE_ACTIVE and INTERMISSION; false otherwise
## (AC-10 — SCOUT phase is excluded from proximity tracking).
var _proximity_active: bool = false

## Story-006: true once a primary class has been designated. Set the moment an
## archetype crosses CLASS_UNLOCK_THRESHOLD_S in _update_class_proximity(), and
## re-affirmed on SCOUT phase entry ONLY if _primary_class is already non-empty
## (bug fix, code review) — SCOUT entry never force-locks an undesignated
## (&"") primary class, since SCOUT is the first phase of every mission and
## doing so would permanently prevent unlocking for the rest of the
## playthrough. Once true, no other archetype can ever displace _primary_class
## (AC-11).
var _class_locked: bool = false


## Story-007 (Rule 8): the 4 active skill slots, A-D = indices 0-3. &"" means
## the slot is empty. Skills are identified by StringName ID only — the Hero
## never holds skill effect data/resources (out of scope per this story).
var _skill_slots: Array[StringName] = [&"", &"", &"", &""]

## Story-007 (Rule 9), corrected by ADR-0030 (Epic 08, Story 003): the hero's
## current Ultimate, applied verbatim from Hero Skill Build's
## ultimate_skill_changed emission. Never set directly outside of
## _on_ultimate_skill_changed() — Hero never derives this value itself.
var _ultimate_id: StringName = &""

## Story-007 (Rule 12, ADR-0010 Engine Note): one cooldown Timer per active
## skill slot (A-D), matching _attack_timer's established Timer-node pattern
## (story-003) rather than Time.get_ticks_msec() polling. Built in _ready().
## one_shot = true — each activation restarts its own slot's timer.
var _skill_cooldown_timers: Array[Timer] = []

## TD-hero-003 (fixed): the Ultimate's own cooldown Timer, independent of the
## 4 skill-slot timers (GDD Rule 10: "The Ultimate has its own cooldown defined
## by its data entry"). Discarded (stopped) on every _on_ultimate_skill_changed()
## call (ADR-0030) per GDD's mid-adventure slot-change EC — "any active
## Ultimate cooldown timer is discarded" when a source skill is removed. Built
## in _ready().
var _ultimate_cooldown_timer: Timer

## TD-hero-003 (fixed): per-second broadcast of hero_skill_cooldown_updated for
## every slot (0-3 skills, 4 = Ultimate) currently on cooldown — the story's own
## recommended fix ("a repeating Timer... emitting hero_skill_cooldown_updated
## for any slot with not timer.is_stopped()"). Built in _ready().
const COOLDOWN_BROADCAST_INTERVAL_S: float = 1.0
const ULTIMATE_SLOT_INDEX: int = 4
## Seconds of wind-up shown before the Ultimate's slam pose lands.
const ULTIMATE_POSE_LEAD_S: float = 0.1
## The same for an active skill.
const CAST_POSE_LEAD_S: float = 0.06
var _cooldown_broadcast_timer: Timer


# ---------------------------------------------------------------------------
# Story-008 (Rule 19, ADR-0002, ADR-0003): Hero Lifecycle, Death & Save
# ---------------------------------------------------------------------------

## Rule 19 state machine: IDLE_SANCTUARY -> SCOUT -> COMBAT -> INTERMISSION -> DEAD.
## Transitions are driven exclusively by the existing mission_phase_changed
## subscription (_on_mission_phase_changed, extended below) — Hero never reads
## WaveManager directly (control manifest requirement).
enum HeroPhase { IDLE_SANCTUARY, SCOUT, COMBAT, INTERMISSION, DEAD }
var _phase: HeroPhase = HeroPhase.IDLE_SANCTUARY

## restore_order is NOT a readable const/property inspected by SavePersistence —
## it is a call-site argument to GSavePersistence.register(). Declared as a
## const here purely so the value used at the _ready() call site is documented
## and named, matching this file's existing const-for-tuning-value style.
const RESTORE_ORDER: int = 30

## Current / max HP. max_hp is resolved from get_effective_stat(&"max_hp")
## in reset_to_defaults() — see that method's doc comment re: the known
## pre-HeroResource-wiring gap (returns 0.0 in production until a later story
## wires real hero data).
var _current_hp: float = 0.0
var _max_hp: float = 0.0


## Resolves a hero stat's effective value per ADR-0010 Formula 1:
##   effective = max(0, max(0, base + flat) x clamp(1 + additive, 0.25, 4.0))
##
## Rounding convention: no rounding is applied. The raw float is returned so downstream
## formulas (Tower Affinity - story-005, auto-attack damage - story-003, CDR - story-007)
## keep full precision; callers needing display precision round at the presentation layer.
## This is the story's documented, consistent rounding convention (AC-01).
##
## Per-stat caps (crit_chance, elemental_resist_fire/frost, lifesteal, cdr) are applied
## after the Formula 1 result, per story-001 Tuning Knobs.
##
## move_speed: the water debuff multiplies the result after the additive fold
## (a true ×water_hero_speed_mult, so +30% gear can't cancel it), before the cap.
func get_effective_stat(stat_name: StringName) -> float:
	var base: float = _base_stats.get(stat_name, 0.0)
	var flat: float = _flat_bonuses.get(stat_name, 0.0) + _tree_flat.get(stat_name, 0.0) + _timed_flat_total(stat_name)
	var additive: float = _additive_bonuses.get(stat_name, 0.0) + _effect_additive.get(stat_name, 0.0) 		+ _tree_additive.get(stat_name, 0.0)
	var intermediate: float = maxf(0.0, base + flat)
	var multiplier: float = 1.0 + clampf(additive, ADDITIVE_BONUS_FLOOR, ADDITIVE_BONUS_CAP)
	var effective: float = maxf(0.0, intermediate * multiplier)
	if stat_name == &"tower_affinity":
		effective = _apply_tower_affinity_bonus(effective)
	elif stat_name == &"move_speed" and water_debuff_remaining > 0.0:
		effective *= TerrainTuning.load_default().water_hero_speed_mult
	return _apply_stat_cap(stat_name, effective)


## Draws the hero higher on screen by `px` (the terrain's screen lift under
## them, ADR-0044) without moving the gameplay position or collision.
## Example: hero.set_visual_lift(scenery.screen_lift(hero.global_position))
func set_visual_lift(px: float) -> void:
	for node_name: String in ["Sprite2D", "GroundShadow"]:
		var node := get_node_or_null(NodePath(node_name)) as Node2D
		if node == null:
			continue
		if not _visual_base_y.has(node_name):
			_visual_base_y[node_name] = node.position.y
		node.position.y = (_visual_base_y[node_name] as float) - px


## Shows the hero as its rigged 3D model (MODEL_ID, ADR-0045) in `scenery`'s
## dynamic root and hides the 2D sprite and contact shadow. Null, or no model
## file, keeps the 2D sprite. Call again when the scenery changes.
## Example: hero.set_scenery(scenery)  # after scenery.build()
func set_scenery(scenery: Hd2dScenery) -> void:
	_free_model()
	_scenery = scenery
	var show_3d: bool = scenery != null and UnitModel3D.has_model(MODEL_ID)
	for node_name: String in ["Sprite2D", "GroundShadow"]:
		var node := get_node_or_null(NodePath(node_name)) as CanvasItem
		if node != null:
			node.visible = not show_3d
	if not show_3d:
		return
	_model = UnitModel3D.new()
	_model.name = "HeroModel3D"
	scenery.get_dynamic_root().add_child(_model)
	_model.build(MODEL_ID)
	_model.enable_idle_life()
	_model_last_position = global_position
	refresh_model_gear()
	if not GEventBus.equipment_slot_changed.is_connected(_on_equipment_slot_changed_model):
		GEventBus.equipment_slot_changed.connect(_on_equipment_slot_changed_model)


## Dresses the 3D model in the equipped items that have a gear model (the
## 2D paperdoll stays HeroAppearance's job). No-op without a model.
func refresh_model_gear() -> void:
	if _model == null:
		return
	dress_model(_model, MODEL_LONGSHOT_WEAPON if _longshot and not _repairing else &"")


## Dresses any hero model in the equipped gear, runes included. `weapon`: see
## model_gear_ids(). Shared by the mission, the Inventory and the town.
## Example: Hero.dress_model(town_hero_model)
static func dress_model(model: UnitModel3D, weapon: StringName = &"") -> void:
	model.set_attachments(model_gear_ids(weapon))
	model.set_held_weapon(held_model_id(weapon))
	model.set_rune_marks(model_rune_marks(weapon), held_model_id(weapon))


## Runes imbued in the worn gear, as gear model id -> count. The main-hand
## item's runes show on whatever the hero holds, the crossbow included.
static func model_rune_marks(weapon: StringName = &"") -> Dictionary[StringName, int]:
	var marks: Dictionary[StringName, int] = {}
	for slot: String in MODEL_GEAR_SLOTS:
		var equipped: Dictionary = GInventory.get_equipped_item(slot)
		var runes: int = (equipped.get("imbued_runes", []) as Array).size()
		if runes > 0:
			var model_id: StringName = held_model_id(weapon) if slot == "main_hand" else StringName(equipped["item_id"])
			marks[model_id] = runes
	return marks


## Gear model in the hero's right hand: `weapon` when it has a model, else the
## main-hand item, else MODEL_DEFAULT_WEAPON.
static func held_model_id(weapon: StringName = &"") -> StringName:
	if weapon != &"" and UnitModel3D.has_attachment(weapon):
		return weapon
	var item_id := StringName(GInventory.get_equipped_item("main_hand").get("item_id", ""))
	if item_id != &"" and UnitModel3D.has_attachment(item_id):
		return item_id
	return MODEL_DEFAULT_WEAPON


## Gear model ids for what GInventory has equipped: every MODEL_GEAR_SLOTS item
## with a gear model, and the MODEL_DEFAULT_GEAR piece in every other slot.
## `weapon`, when it has a model, is held instead of the main-hand item.
## Shared by the mission model, the Inventory preview and the Sanctuary town.
static func model_gear_ids(weapon: StringName = &"") -> Array[StringName]:
	var ids: Array[StringName] = []
	for slot: String in MODEL_GEAR_SLOTS:
		var item_id: StringName = held_model_id(weapon) if slot == "main_hand" \
				else StringName(GInventory.get_equipped_item(slot).get("item_id", ""))
		if item_id == &"" or not UnitModel3D.has_attachment(item_id):
			item_id = MODEL_DEFAULT_GEAR.get(slot, &"")
		if item_id != &"":
			ids.append(item_id)
	return ids


func _on_equipment_slot_changed_model(_slot: String, _new_item_id: String, _previous_item_id: String) -> void:
	refresh_model_gear()


## The hero's 3D model, or null while the hero is drawn as a 2D sprite.
func get_model_3d() -> UnitModel3D:
	return _model


## Places the model on the terrain under the hero, facing and stepping with
## the hero's travel this frame.
func _advance_model(delta: float) -> void:
	if _model == null or not is_instance_valid(_scenery):
		return
	var moved: Vector2 = global_position - _model_last_position
	_model_last_position = global_position
	# Lies where it fell until a new mission gives the health back.
	_model.set_downed(_current_hp <= 0.0)
	_model.set_relaxed(can_emote() and _select_target() == -1)
	_model.advance(_scenery.to_world(global_position, _scenery.ground_height(global_position)),
			moved, delta, _scenery.get_z_stretch())


func _free_model() -> void:
	if _model != null and is_instance_valid(_model):
		_model.queue_free()
	_model = null
	if GEventBus.equipment_slot_changed.is_connected(_on_equipment_slot_changed_model):
		GEventBus.equipment_slot_changed.disconnect(_on_equipment_slot_changed_model)


# The model lives in the scenery, outside this subtree: free it with the hero
# (not on _exit_tree, which a reparent also fires).
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_free_model()


## True while the water slow is active (in water, or within the linger after).
func is_water_debuffed() -> bool:
	return water_debuff_remaining > 0.0


## Water-crossing equipment hook: immunity clears the debuff and blocks new ones.
## Example: hero.set_water_immunity(true)
func set_water_immunity(immune: bool) -> void:
	_water_immune = immune
	if immune and water_debuff_remaining > 0.0:
		water_debuff_remaining = 0.0
		GEventBus.hero_water_debuff_changed.emit(false)


## In water: top the debuff up to the full linger. Out of water: count down.
## Emits hero_water_debuff_changed on each on/off edge.
func _tick_water_debuff(delta: float) -> void:
	var was_active: bool = water_debuff_remaining > 0.0
	if not _water_immune and GGrid.is_wading(GGrid.world_to_cell(global_position)):
		water_debuff_remaining = TerrainTuning.load_default().water_hero_linger_seconds
	else:
		water_debuff_remaining = maxf(0.0, water_debuff_remaining - delta)
	var active: bool = water_debuff_remaining > 0.0
	if active != was_active:
		GEventBus.hero_water_debuff_changed.emit(active)


## Equipment-set-effects spec §3.5. Replaces any modifier previously set under
## `source_key`. `stat_additive` values are additive fractions (0.25 = +25%),
## folded into the same clamp(1 + additive, floor, cap) as gear bonuses.
func set_effect_modifier(source_key: StringName, stat_additive: Dictionary) -> void:
	_effect_modifiers[source_key] = stat_additive.duplicate()
	_refold_effect_modifiers()


## True while a modifier is set under `source_key`. For the HUD effect list.
func has_effect_modifier(source_key: StringName) -> bool:
	return _effect_modifiers.has(source_key)


func clear_effect_modifier(source_key: StringName) -> void:
	if _effect_modifiers.erase(source_key):
		_refold_effect_modifiers()


func clear_all_effect_modifiers() -> void:
	if _effect_modifiers.is_empty():
		return
	_effect_modifiers.clear()
	_refold_effect_modifiers()


func _refold_effect_modifiers() -> void:
	_effect_additive.clear()
	for source_key: StringName in _effect_modifiers:
		var modifier: Dictionary = _effect_modifiers[source_key]
		for stat: Variant in modifier:
			var key: StringName = StringName(stat)
			_effect_additive[key] = _effect_additive.get(key, 0.0) + float(modifier[stat])


## Set defensive effects spec §3.5: replaces any shield previously set under `source_key`.
## Example: `hero.set_shield(&"set_brute:4", 56)`
func set_shield(source_key: StringName, amount: int) -> void:
	if amount <= 0:
		_shields.erase(source_key)
		return
	_shields[source_key] = amount


func clear_shield(source_key: StringName) -> void:
	_shields.erase(source_key)


## Remaining shield under `source_key` (0 when none). For the HUD effect list.
func get_shield(source_key: StringName) -> int:
	return _shields.get(source_key, 0)


func clear_all_shields() -> void:
	_shields.clear()


## Total damage the current shields can still absorb.
func get_total_shield() -> int:
	var total: int = 0
	for key: StringName in _shields:
		total += _shields[key]
	return total


## Takes up to `amount` out of the shields (oldest first, emptied ones removed)
## and returns how much damage is left over for HP.
func _absorb_with_shields(amount: int) -> int:
	var remaining: int = amount
	for key: StringName in _shields.keys():
		if remaining <= 0:
			break
		var absorbed: int = mini(remaining, _shields[key])
		remaining -= absorbed
		_shields[key] -= absorbed
		if _shields[key] <= 0:
			_shields.erase(key)
	return remaining


## Current HP (public read for SetEffectController's low_hp_state check).
func get_current_hp() -> float:
	return _current_hp


## The max HP the HP bar and heal clamp use (cached; refreshed on reset and level-up),
## so low_hp_state reads the same ratio the player sees.
func get_max_hp() -> float:
	return _max_hp


## Equipment-set-effects spec §3.4: a kill counts as a "direct kill" when it is
## a real kill (not a wave-end force-clear) inside Hero's effective attack
## range -- the same inner band kill XP uses. One rule, two consumers.
func is_direct_kill(payload: MonsterDiedEvent) -> bool:
	if payload.kill_source == "wave_end":
		return false
	return _bolt_hits.has(payload.entity_id) \
			or global_position.distance_to(payload.world_position) <= get_effective_stat(&"attack_range")


## Hero Combat & Stats Redesign (2026-09-18), Section 3.4.2: Luck contributes
## a secondary Crit Chance source on top of the dedicated Crit Chance stat,
## each independently diminishing-curved (get_effective_stat handles that per
## stat), then summed and re-clamped to tuning.crit_chance_cap so a heavily-stacked
## build can never exceed the "never quite guaranteed" ceiling even with both
## sources maxed. Both auto-attack and skill-cast crit rolls use this instead
## of a bare get_effective_stat(&"crit_chance") read.
func _effective_crit_chance() -> float:
	var combined: float = get_effective_stat(&"crit_chance") + get_effective_stat(&"luck")
	return minf(combined, _tuning().crit_chance_cap)


## This hero's tuning: the assigned resource, else the shared data file.
func _tuning() -> HeroTuning:
	if tuning == null:
		tuning = HeroTuning.load_default()
	return tuning


## Diminishing-returns curve (Hero Combat & Stats Redesign, 2026-09-18):
## Actual = (Raw x HardCap) / (Raw + ScalingConstant). Raw <= 0 short-circuits
## to 0.0 (avoids a needless divide when there is nothing to diminish, and
## keeps a negative Formula-1 intermediate — already impossible per
## get_effective_stat()'s own maxf(0.0, ...) floor — from ever reaching this
## function in a way that could misbehave).
static func _diminishing_curve(raw: float, hard_cap: float, scaling_constant: float) -> float:
	if raw <= 0.0:
		return 0.0
	return (raw * hard_cap) / (raw + scaling_constant)


## Applies the per-stat post-formula cap (story-001 Tuning Knobs), if any, to an
## already-resolved Formula 1 value. Stats with no defined cap pass through
## unchanged. crit_chance/crit_multiplier/luck use the diminishing-returns
## curve above (Hero Combat & Stats Redesign, 2026-09-18) instead of a flat
## clamp; crit_multiplier's curve computes only the BONUS portion, with
## CRIT_MULTIPLIER_BASE added on top so this function's return value is
## always the full, ready-to-use multiplier (callers never add the base
## separately anymore).
func _apply_stat_cap(stat_name: StringName, value: float) -> float:
	var t: HeroTuning = _tuning()
	match stat_name:
		&"crit_chance":
			return _diminishing_curve(value, t.crit_chance_cap, t.crit_chance_scaling_constant)
		&"crit_multiplier":
			return CRIT_MULTIPLIER_BASE + _diminishing_curve(value, t.crit_multiplier_bonus_cap, t.crit_multiplier_scaling_constant)
		&"luck":
			return _diminishing_curve(value, t.luck_cap, t.luck_scaling_constant)
		&"elemental_resist_fire", &"elemental_resist_frost":
			return minf(value, t.elemental_resist_cap)
		&"lifesteal":
			return minf(value, t.lifesteal_cap)
		&"cdr":
			return minf(value, t.cdr_cap)
		_:
			return value


## Story-005 (ADR-0010 Formula 2): multiplies the Formula-1-resolved tower_affinity base
## value by a sqrt-scaling bonus derived from the current qualifying tower count. Never
## cached as a field — recomputed on every read via _count_qualifying_towers(), per the
## control manifest requirement that effective stat reads always recompute.
func _apply_tower_affinity_bonus(base_result: float) -> float:
	var qualifying: int = _count_qualifying_towers()
	var bonus_multiplier: float = clampf(
		sqrt(float(qualifying) / TOWERS_AFFINITY_REFERENCE),
		0.0,
		TOWER_AFFINITY_BONUS_CAP
	)
	return base_result * bonus_multiplier


## Story-005 (ADR-0010): counts _tower_cache entries that qualify for Tower Affinity.
## When no primary class is set (_primary_class == &"", the default pre-Story-006 state),
## ALL cached towers qualify — ADR-0010's _recompute_tower_affinity() treats "no primary
## class" as "unfiltered count", not "zero qualifying". O(tower_cache_size); called only
## on a tower_affinity stat read, never per-frame or cached.
func _count_qualifying_towers() -> int:
	if _primary_class == &"":
		return _tower_cache.size()
	var count: int = 0
	for tower_id: int in _tower_cache:
		var entry: Dictionary = _tower_cache[tower_id] as Dictionary
		if entry["archetype"] == _primary_class:
			count += 1
	return count


# ---------------------------------------------------------------------------
# Story-002 (S4-04): Movement & Position Tracking
# ---------------------------------------------------------------------------

## Builds the hero's collision shape and layer/mask (see class doc comment for the
## convention this establishes). No Hero.tscn exists yet (S4-09 assembles the real
## mission scene) — the shape is built in code so move_and_slide() collision response
## (Rule 27) is real and testable before that scene exists.
func _ready() -> void:
	# ADR-0042 unit pass: contact shadow at the hero sprite's feet.
	var body_sprite: Sprite2D = get_node_or_null(^"Sprite2D") as Sprite2D
	if body_sprite != null and body_sprite.texture != null:
		GroundShadow.attach(self, 30.0, body_sprite.texture.get_height() * body_sprite.scale.y * 0.46)
	collision_layer = COLLISION_LAYER_HERO
	collision_mask = COLLISION_LAYER_ENVIRONMENT

	var shape := CircleShape2D.new()
	shape.radius = _tuning().collision_radius
	var collision_shape := CollisionShape2D.new()
	collision_shape.shape = shape
	add_child(collision_shape)

	_attack_timer = Timer.new()
	_attack_timer.wait_time = _tuning().auto_attack_interval_s
	_attack_timer.one_shot = false
	_attack_timer.autostart = true
	add_child(_attack_timer)
	_attack_timer.timeout.connect(_on_attack_timer_timeout)

	# Story-007 (Rule 12, ADR-0010 Engine Note): one one-shot cooldown Timer per
	# active skill slot (A-D). Not autostarted — a slot's timer only starts once
	# that slot's skill is actually activated (_start_cooldown_timer()).
	_skill_cooldown_timers.clear()
	for i: int in range(4):
		var cooldown_timer := Timer.new()
		cooldown_timer.one_shot = true
		cooldown_timer.autostart = false
		add_child(cooldown_timer)
		cooldown_timer.timeout.connect(_on_cooldown_finished.bind(i, cooldown_timer))
		_skill_cooldown_timers.append(cooldown_timer)

	# TD-hero-003 (fixed): Ultimate's own cooldown timer + per-second broadcast timer.
	_ultimate_cooldown_timer = Timer.new()
	_ultimate_cooldown_timer.one_shot = true
	_ultimate_cooldown_timer.autostart = false
	add_child(_ultimate_cooldown_timer)
	_ultimate_cooldown_timer.timeout.connect(_on_cooldown_finished.bind(ULTIMATE_SLOT_INDEX, _ultimate_cooldown_timer))

	_cooldown_broadcast_timer = Timer.new()
	_cooldown_broadcast_timer.wait_time = COOLDOWN_BROADCAST_INTERVAL_S
	_cooldown_broadcast_timer.one_shot = false
	_cooldown_broadcast_timer.autostart = true
	add_child(_cooldown_broadcast_timer)
	_cooldown_broadcast_timer.timeout.connect(_on_cooldown_broadcast_timeout)

	# TD-hero-006 (fixed 2026-09-02): self-populate from GGameDataRegistry's
	# real 32-skill catalogue if empty, mirroring MonsterManager/TowerSystem's
	# established self-populate-if-empty pattern (S5-01). Only self-populates
	# when empty so _inject_skill_data() (test seam) still works exactly as
	# before — a test that injects fixture data runs after this and overwrites
	# the field wholesale regardless. Previously read get_all_skill_resources()
	# (the legacy, unrelated 4-skill catalogue) — see this field's own doc
	# comment above and TD-hero-006 in docs/tech-debt-register.md.
	if _skill_cooldowns.is_empty():
		for skill_id: StringName in GGameDataRegistry.get_all_skill_definitions():
			var skill: SkillDefinitionResource = GGameDataRegistry.get_skill_definition(skill_id)
			_skill_cooldowns[skill_id] = skill.base_cooldown

	GEventBus.monster_spawned.connect(_on_monster_spawned)
	GEventBus.monster_cell_entered.connect(_on_monster_cell_entered)
	GEventBus.monster_died.connect(_on_monster_died)
	GEventBus.monsters_died_batch.connect(_on_monsters_died_batch)
	GEventBus.monsters_cleared.connect(_on_monsters_cleared)
	GEventBus.wave_completed.connect(_on_wave_completed)

	GEventBus.tower_placed.connect(_on_tower_placed)
	GEventBus.tower_removed.connect(_on_tower_removed)
	GEventBus.tower_destroyed.connect(_on_tower_destroyed)

	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)
	GEventBus.hero_dodged_blow.connect(_on_dodged_blow)

	GEventBus.active_skill_equipped.connect(_on_active_skill_equipped)
	GEventBus.ultimate_skill_changed.connect(_on_ultimate_skill_changed)
	GEventBus.hero_ultimate_activated.connect(_on_hero_ultimate_activated)
	GEventBus.hero_skill_cast_requested.connect(activate_skill)

	# Story-008: hero_damage_taken carries no target_id — Hero is the implicit
	# sole target (exactly one Hero per mission).
	GEventBus.hero_damage_taken.connect(_on_hero_damage_taken)

	# TD-story-001 AC-06 (fixed 2026-07-08): Hero owns lifesteal overheal clamping
	# per design/gdd/damage-status.md ("Hero owns lifesteal clamping... and overheal
	# clamping; D&S owns the heal-amount calculation").
	GEventBus.hero_healed.connect(_on_hero_healed)

	# Equipment-stats-wiring spec §3.1: Hero reads equipped gear passively
	# via these two signals; the initial recompute covers gear equipped in
	# the Sanctuary before this Hero existed (no signal fires for that).
	GEventBus.equipment_slot_changed.connect(_on_equipment_slot_changed)
	GEventBus.item_rune_imbued.connect(_on_item_rune_imbued)
	_recompute_equipment_bonuses()
	GEventBus.skill_tree_node_unlocked.connect(_on_skill_tree_changed)
	GEventBus.skill_tree_branch_changed.connect(_on_skill_tree_changed)
	recompute_tree_bonuses()

	# Story-008 (ADR-0003): establish sane starting HP/state before this Hero
	# is registered with SavePersistence, so a scene that never explicitly
	# calls GSavePersistence.load_slot() (e.g. a quick mission start, or a
	# test) still has valid HP rather than the field defaults (0.0).
	reset_to_defaults()
	GSavePersistence.register(self, RESTORE_ORDER)


## Story-003 (S4-05) / Story-005 / Story-006 / Story-008: mandatory disconnect
## (ADR-0001 Rule 6 — every subscriber must disconnect in _exit_tree()).
func _exit_tree() -> void:
	GEventBus.monster_spawned.disconnect(_on_monster_spawned)
	GEventBus.monster_cell_entered.disconnect(_on_monster_cell_entered)
	GEventBus.monster_died.disconnect(_on_monster_died)
	GEventBus.monsters_died_batch.disconnect(_on_monsters_died_batch)
	GEventBus.monsters_cleared.disconnect(_on_monsters_cleared)
	GEventBus.wave_completed.disconnect(_on_wave_completed)

	GEventBus.tower_placed.disconnect(_on_tower_placed)
	GEventBus.tower_removed.disconnect(_on_tower_removed)
	GEventBus.tower_destroyed.disconnect(_on_tower_destroyed)

	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)
	GEventBus.hero_dodged_blow.disconnect(_on_dodged_blow)

	GEventBus.active_skill_equipped.disconnect(_on_active_skill_equipped)
	GEventBus.ultimate_skill_changed.disconnect(_on_ultimate_skill_changed)
	GEventBus.hero_ultimate_activated.disconnect(_on_hero_ultimate_activated)
	GEventBus.hero_skill_cast_requested.disconnect(activate_skill)

	GEventBus.hero_damage_taken.disconnect(_on_hero_damage_taken)
	GEventBus.hero_healed.disconnect(_on_hero_healed)
	GEventBus.equipment_slot_changed.disconnect(_on_equipment_slot_changed)
	GEventBus.item_rune_imbued.disconnect(_on_item_rune_imbued)
	GEventBus.skill_tree_node_unlocked.disconnect(_on_skill_tree_changed)
	GEventBus.skill_tree_branch_changed.disconnect(_on_skill_tree_changed)
	GSavePersistence.unregister(self)


func _on_equipment_slot_changed(_slot: String, _new_item_id: String, _previous_item_id: String) -> void:
	_recompute_equipment_bonuses()


func _on_item_rune_imbued(_item_id: String, _rune_id: String, _rune_source: String) -> void:
	_recompute_equipment_bonuses()
	refresh_model_gear()


## Equipment-stats-wiring spec §3.2: fully re-derives _flat_bonuses/
## _additive_bonuses from GInventory's currently-equipped slots. Full
## replace, never incremental, so an unequipped item's contribution simply
## disappears. stat_overrides (the item's real roll) wins per-stat over the
## definition's base_stats template.
func _recompute_equipment_bonuses() -> void:
	var result: Dictionary = EquipmentBonuses.compute_equipped()
	_flat_bonuses = result["flat"]
	_additive_bonuses = result["additive"]


func _on_skill_tree_changed(_archetype: String, _slot_or_index: Variant) -> void:
	recompute_tree_bonuses()


## Rebuilds the tree bucket from GHeroSkillTree.active_tree_nodes() (full
## replace, so a retrained side's old bonuses disappear). Example:
## `hero.recompute_tree_bonuses()` after restoring a save mid-scene.
func recompute_tree_bonuses() -> void:
	_tree_flat = {}
	_tree_additive = {}
	for node: HeroTreeNodeResource in GHeroSkillTree.active_tree_nodes():
		for stat: StringName in node.flat_stats:
			_tree_flat[stat] = _tree_flat.get(stat, 0.0) + node.flat_stats[stat]
		for stat: StringName in node.additive_stats:
			_tree_additive[stat] = _tree_additive.get(stat, 0.0) + node.additive_stats[stat]


## Spec §3.3 key-handling rule: `additive_bonus_total` fans out into the
## additive bucket of every real stat; any other key is a flat bonus to that
## named stat. Unknown stat names are stored but never read (inert).
static func _fold_stat_entry(stat: StringName, value: float, new_flat: Dictionary[StringName, float], new_additive: Dictionary[StringName, float]) -> void:
	EquipmentBonuses.fold_stat_entry(stat, value, new_flat, new_additive)


## Rule 26: input polling happens in _process() per the control manifest (Core Layer
## Rules, ADR-0002) — not inside _physics_process(), which owns movement only.
func _process(delta: float) -> void:
	_input_direction = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down") \
			if input_enabled else Vector2.ZERO
	_sprint_held = input_enabled and Input.is_action_pressed(&"sprint")
	_wind_up_swing()
	_advance_model(delta)
	_tick_wards(delta)


## Rule 26 + Rule 28 + Story-006: movement (physics-integrated, via
## move_and_slide()), grid position tracking, and Tower-Synced Class proximity
## accumulation all run once per physics frame, per the control manifest.
func _physics_process(delta: float) -> void:
	_tick_water_debuff(delta)
	_winded_remaining = maxf(0.0, _winded_remaining - delta)
	_handle_movement()
	_tick_roll(delta)
	_tick_combo(delta)
	_update_position_tracking()
	_update_class_proximity(delta)
	_tick_timed_flat_buffs(delta)


## Rule 26: omnidirectional movement, instantaneous velocity (no acceleration curve
## at MVP). velocity = direction.normalized() x move_speed. move_and_slide() resolves
## collision against COLLISION_LAYER_ENVIRONMENT (BLOCKED cells, towers — Rule 27)
## once that geometry exists (S4-09 / tower placement).
func _handle_movement() -> void:
	if _roll_remaining > 0.0:
		velocity = _roll_direction * _roll_speed()
	else:
		_update_sprint()
		velocity = _input_direction.limit_length() * get_effective_stat(&"move_speed")  # a half-tilted stick walks slower
		if _sprinting:
			velocity *= _tuning().sprint_speed_multiplier
		if _input_direction != Vector2.ZERO:
			_facing = _input_direction.normalized()
	move_and_slide()
	if velocity != Vector2.ZERO:
		global_position = clamp_to_grid(global_position)


# ---------------------------------------------------------------------------
# Dodge roll (2026-12-23, GDD hero.md Rule 26a)
# ---------------------------------------------------------------------------

## Starts a dodge roll along the walk input, or along the hero's facing when
## standing. Towers and walls stop it like a walk; water does not slow it.
## Returns false while rolling, cooling down, or once the mission is over.
## Not gated on IDLE_SANCTUARY: like walking it works while scouting, and the
## launch reset leaves the hero in that phase until the first wave.
## Example: hero.try_roll()
func try_roll() -> bool:
	if _phase == HeroPhase.DEAD:
		return false
	if _roll_remaining > 0.0 or _roll_cooldown_remaining > 0.0:
		return false
	var t: HeroTuning = _tuning()
	_roll_direction = _input_direction.normalized() if _input_direction != Vector2.ZERO else _facing
	_facing = _roll_direction
	_roll_remaining = t.roll_duration_s
	_roll_invulnerable_remaining = t.roll_invulnerable_s
	_roll_cooldown_remaining = t.roll_cooldown_s
	if _model != null and is_instance_valid(_scenery):
		_model.play_roll(_roll_direction, t.roll_duration_s, _scenery.get_z_stretch())
	GEventBus.hero_rolled.emit(_roll_direction, t.roll_duration_s, t.roll_cooldown_s)
	return true


## True while blows pass through the hero (the first part of a roll). Read by
## MonsterManager when a blow lands.
func is_invulnerable() -> bool:
	return _roll_invulnerable_remaining > 0.0


func _roll_speed() -> float:
	var t: HeroTuning = _tuning()
	return t.roll_distance_cells * GGrid.get_cell_size() / maxf(t.roll_duration_s, 0.01)


func _tick_roll(delta: float) -> void:
	_roll_remaining = maxf(0.0, _roll_remaining - delta)
	_roll_invulnerable_remaining = maxf(0.0, _roll_invulnerable_remaining - delta)
	_roll_cooldown_remaining = maxf(0.0, _roll_cooldown_remaining - delta)


## A blow passed through the roll: the next roll is ready as soon as this one ends.
func _on_dodged_blow(_entity_id: int) -> void:
	_roll_cooldown_remaining = 0.0


# ---------------------------------------------------------------------------
# Sprint (2026-12-24, GDD hero.md Rule 26b)
# ---------------------------------------------------------------------------

## True while the hero sprints: faster, but without basic attacks.
## Example: hero.is_sprinting()
func is_sprinting() -> bool:
	return _sprinting


## Works in every phase the hero can walk in. A roll leaves the state alone, so
## a sprint carries on through it.
func _update_sprint() -> void:
	_set_sprinting(_sprint_held and _input_direction != Vector2.ZERO
			and _winded_remaining <= 0.0 and _phase != HeroPhase.DEAD)


func _set_sprinting(active: bool) -> void:
	if active == _sprinting:
		return
	_sprinting = active
	if _model != null and is_instance_valid(_model):
		_model.set_sprinting(active)
	GEventBus.hero_sprint_changed.emit.call_deferred(active)


## A blow landed: a sprinting hero stumbles back to a walk.
func _break_sprint() -> void:
	if not _sprinting:
		return
	_winded_remaining = _tuning().sprint_winded_s
	_set_sprinting(false)
	GEventBus.hero_winded.emit(_winded_remaining)


# ---------------------------------------------------------------------------
# Combat stances (2026-12-24, GDD hero.md Rule 6b)
# ---------------------------------------------------------------------------

## True in the Longshot stance (crossbow), false in the Close stance.
## Example: hero.is_longshot()
func is_longshot() -> bool:
	return _longshot


## World units the hero's basic attacks reach in the current stance. Skills,
## dashes and kill XP keep using the attack_range stat.
func get_basic_attack_reach() -> float:
	var reach: float = get_effective_stat(&"attack_range")
	return reach * _tuning().longshot_reach_multiplier if _longshot else reach


## Switches between the Close and Longshot stances. The combo starts over and
## the next basic attack waits at least stance_switch_s, so swapping back and
## forth never attacks faster. Returns false once the mission is over.
## Example: hero.toggle_stance()
func toggle_stance() -> bool:
	if _phase == HeroPhase.DEAD:
		return false
	_longshot = not _longshot
	_combo_step = 0
	_swing_started = false
	_attack_timer.start(maxf(_attack_timer.time_left, _tuning().stance_switch_s))
	refresh_model_gear()
	GEventBus.hero_stance_changed.emit(_longshot, get_basic_attack_reach(), true)
	return true


# ---------------------------------------------------------------------------
# Repairing towers (2026-12-24, GDD hero.md Rule 26d; HeroRepair runs the work)
# ---------------------------------------------------------------------------

## True while the hero may work on a tower: alive, standing still, not rolling.
func can_repair() -> bool:
	return _phase != HeroPhase.DEAD and _input_direction == Vector2.ZERO and _roll_remaining <= 0.0


## Starts or ends the repair work: no basic attacks meanwhile, and the
## crossbow makes way for the hammer or main-hand weapon.
## Example: hero.set_repairing(true)
func set_repairing(active: bool) -> void:
	if active == _repairing:
		return
	_repairing = active
	if _longshot:
		refresh_model_gear()


## The class the hero settled on, or &"" before the first weapon choice.
func get_primary_class() -> StringName:
	return _primary_class


func is_repairing() -> bool:
	return _repairing


## Swings the hammer at the tower at `tower_position`, landing in `lead` s. A
## basic attack already winding up keeps its own swing.
func play_repair_blow(tower_position: Vector2, lead: float) -> void:
	if _model != null and not _swing_started and is_instance_valid(_scenery):
		_model.play_swing(HeroSwing.HAMMER, tower_position - global_position, lead, _scenery.get_z_stretch())


## The Taunt's roar (Rule 26e), arms thrown wide toward `direction`. A basic
## attack already winding up keeps its own swing.
func play_taunt(direction: Vector2) -> void:
	if _model != null and not _swing_started and is_instance_valid(_scenery):
		_model.play_swing(HeroSwing.TAUNT, direction, HeroSwing.windup_seconds(HeroSwing.TAUNT),
				_scenery.get_z_stretch())


# ---------------------------------------------------------------------------
# Emotes (2026-12-24, GDD hero.md Rule 26f)
# ---------------------------------------------------------------------------

## The emotes in the order the key plays them, and their HeroSwing steps.
const EMOTES: Array[StringName] = [&"wave", &"salute", &"dance", &"laugh"]
const EMOTE_STEPS: Dictionary[StringName, int] = {
	&"wave": HeroSwing.WAVE,
	&"salute": HeroSwing.SALUTE,
	&"dance": HeroSwing.DANCE,
	&"laugh": HeroSwing.LAUGH,
}
var _next_emote: int = 0


## True while the hero stands with nothing in hand: alive, not walking,
## rolling, repairing or winding up a blow.
func can_emote() -> bool:
	return can_repair() and not _repairing and not _swing_started


## Plays the next emote toward the player. Never holds the hero up: walking or
## a basic attack cuts it short. Returns false when the hero is busy.
## Example: hero.try_emote()
func try_emote() -> bool:
	if not can_emote():
		return false
	var emote: StringName = EMOTES[_next_emote]
	_next_emote = (_next_emote + 1) % EMOTES.size()
	_play_emote_pose(EMOTE_STEPS[emote])
	GEventBus.hero_emoted.emit(emote)
	return true


func _play_emote_pose(step: int) -> void:
	if _model != null and is_instance_valid(_scenery):
		_model.play_swing(step, Vector2.DOWN, HeroSwing.windup_seconds(step), _scenery.get_z_stretch())


## Raises the weapon over a cleared wave, unless the hero is busy or already
## cheering a level-up.
func _salute_cleared_wave() -> void:
	if _model == null or not can_emote():
		return
	var swing: HeroSwing = _model.get_swing()
	if swing == null or swing.get_step() != HeroSwing.CHEER:
		_play_emote_pose(HeroSwing.SALUTE)


## Keeps a walk position on the grid: clamps `pos` into the grid's world rect,
## inset by the hero's collision radius, so the hero can't walk out onto the
## off-grid lane entrance (under the build panel) or past any map edge.
## Returns `pos` unchanged before the grid is initialised.
## Example: `global_position = clamp_to_grid(global_position)`.
func clamp_to_grid(pos: Vector2) -> Vector2:
	var rect: Rect2 = GGrid.get_world_rect()
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return pos
	var inset: float = minf(_tuning().collision_radius, minf(rect.size.x, rect.size.y) * 0.5)
	return pos.clamp(rect.position + Vector2.ONE * inset, rect.end - Vector2.ONE * inset)


## Rule 28: determines the hero's current grid cell every physics frame via the sole
## sanctioned spatial conversion (GGrid.world_to_cell — control manifest, Foundation
## Layer). Emits hero_position_changed only when the cell differs from the previous
## frame's cell (O(1) prev_cell guard — no per-frame emission). Physics caller, so the
## emission must be deferred per ADR-0001 Rule 2.
func _update_position_tracking() -> void:
	var current_cell: Vector2i = GGrid.world_to_cell(global_position)
	if current_cell != _prev_cell:
		_prev_cell = current_cell
		GEventBus.hero_position_changed.emit.call_deferred(current_cell)


# ---------------------------------------------------------------------------
# Story-006 (ADR-0010): Tower-Synced Class Proximity
# ---------------------------------------------------------------------------

## Story-006 (ADR-0010 Tower-Synced Class, MVP scope — see CLASS_UNLOCK_THRESHOLD_S
## doc comment for what is deliberately out of scope here). Accumulates
## per-archetype proximity time for towers within CLASS_PROXIMITY_RADIUS Chebyshev
## cells of the hero, while _proximity_active is true and no class is locked yet.
## The FIRST archetype whose accumulated time reaches CLASS_UNLOCK_THRESHOLD_S
## becomes _primary_class and locks immediately (AC-11) — this happens right here
## in _physics_process, not deferred to SCOUT-phase entry (that deferral is
## ADR-0010's fuller model; out of scope for this story).
##
## O(tower_cache_size) per frame; early-exits via the _proximity_active /
## _class_locked guard during SCOUT and all other phases (control manifest
## budget: ≤ 0.3 ms/frame at realistic tower counts, ≤ 50).
##
## Physics caller — hero_class_unlocked emission must be deferred (ADR-0001
## Rule 2), matching _update_position_tracking()'s existing
## hero_position_changed.emit.call_deferred() pattern.
func _update_class_proximity(delta: float) -> void:
	if not _proximity_active or _class_locked:
		return
	var hero_cell: Vector2i = GGrid.world_to_cell(global_position)
	for tower_id: int in _tower_cache:
		var entry: Dictionary = _tower_cache[tower_id] as Dictionary
		var tower_cell: Vector2i = entry["cell"] as Vector2i
		var dist: int = maxi(abs(hero_cell.x - tower_cell.x), abs(hero_cell.y - tower_cell.y))
		# A hill tower's reach grows on every range, this radius included
		# (spec 2026-11-07-3d-terrain §4.2).
		if dist <= CLASS_PROXIMITY_RADIUS + TowerSystem.terrain_range_bonus(entry.get("terrain_level", 0) as int):
			var arch: StringName = entry["archetype"] as StringName
			_proximity_time[arch] = _proximity_time.get(arch, 0.0) + delta
			if _proximity_time[arch] >= CLASS_UNLOCK_THRESHOLD_S:
				_primary_class = arch
				_class_locked = true
				# is_deep=false: this story only implements the 30s primary unlock.
				# The 90s deep-unlock case (is_deep=true) is out of scope — see
				# CLASS_UNLOCK_THRESHOLD_S doc comment.
				GEventBus.hero_class_unlocked.emit.call_deferred(arch, false)
				break


## Story-006: mission_phase_changed subscription (added this story — hero.gd did
## not previously subscribe to this signal). Gates _proximity_active per
## ADR-0010: proximity accumulation only during WAVE_ACTIVE/INTERMISSION,
## excluded during SCOUT and all other phases (AC-10). Also force-locks class
## designation on SCOUT phase entry, per the story's own Implementation Notes
## sketch — belt-and-suspenders alongside the immediate lock inside
## _update_class_proximity(): once _class_locked is true (by either path),
## _update_class_proximity() short-circuits and _primary_class can never change
## again (AC-11).
##
## Real signal (verified against src/foundation/event_bus/event_bus.gd):
##   mission_phase_changed(previous_phase: String, new_phase: String, timestamp: float)
## 3 args, String not StringName — this story's original 1-arg StringName sketch
## was stale and does not match the actual EventBus signature; corrected during
## readiness review.
##
## Bug fix (code review, this story): the SCOUT branch previously force-set
## _class_locked = true unconditionally, even when _primary_class was still
## &"" (no archetype had ever crossed CLASS_UNLOCK_THRESHOLD_S). Since SCOUT is
## the FIRST phase of every mission (design/gdd/hero.md's phase table), this
## permanently disabled Tower-Synced Class unlocking after the very first
## SCOUT transition for any playthrough that hadn't already unlocked a class —
## i.e. nearly all of them. Fix: only force-lock on SCOUT entry if a primary
## class has actually been designated; otherwise leave _class_locked false so
## proximity accumulation can resume on the next WAVE_ACTIVE/INTERMISSION entry
## (design/gdd/hero.md:337 — "no classes unlocked when SCOUT begins... is a
## valid early-game state", not a permanent one). Full death/mission-restart
## reset semantics for _proximity_time remain Story 008's scope (Save &
## Persistence) — not addressed here.
##
## Story-008 (Rule 19) EXTENDS this same method (does not duplicate it) to
## additionally drive the HeroPhase state machine from the identical new_phase
## values already being matched here for proximity gating. Real mission phase
## strings (verified against src/gameplay/wave_manager.gd's Phase enum and
## src/foundation/save_persistence/save_persistence.gd's own "SANCTUARY"
## check): SANCTUARY, SCOUT, PRE_WAVE, WAVE_ACTIVE, INTERMISSION,
## MISSION_COMPLETE, DEFEAT. Note this deviates from this story's own
## Acceptance Criteria wording ("DEFEAT"/"VICTORY" -> DEAD) — no "VICTORY"
## phase string exists anywhere in this codebase; the real win-condition phase
## name is "MISSION_COMPLETE" (WaveManager.Phase.MISSION_COMPLETE). Both
## DEFEAT and MISSION_COMPLETE transition Hero to DEAD (mission over either
## way; Hero has no distinct "victory" pose/state at MVP).
func _on_mission_phase_changed(_previous_phase: String, new_phase: String,
		_timestamp: float) -> void:
	_queued_slot = -1  # a press waiting on a cooldown must not fire in the next phase
	match new_phase:
		"WAVE_ACTIVE":
			_proximity_active = true
			_phase = HeroPhase.COMBAT
			_broadcast_health()
		"INTERMISSION":
			_proximity_active = true
			_phase = HeroPhase.INTERMISSION
		"SCOUT":
			# Empty slots are not broadcast at launch: read the whole loadout, so a
			# slot emptied since the save can't keep its old skill.
			if is_node_ready():
				var slots: Array[String] = GHeroSkillBuild.get_active_slots()
				for i: int in slots.size():
					_on_active_skill_equipped(i, slots[i])
				_on_ultimate_skill_changed(GHeroSkillBuild.get_all_slot_bindings()["U"])
			_proximity_active = false
			if _primary_class != &"":
				_class_locked = true
			_phase = HeroPhase.SCOUT
			_broadcast_health()
		"SANCTUARY":
			_proximity_active = false
			_phase = HeroPhase.IDLE_SANCTUARY
		"MISSION_COMPLETE":
			_proximity_active = false
			_phase = HeroPhase.DEAD
			_grant_xp(MISSION_COMPLETION_XP)
		"DEFEAT":
			_proximity_active = false
			_phase = HeroPhase.DEAD
		_:
			_proximity_active = false


## HUD's Hero HP readout only ever updated on damage/heal, so it read "--"
## for the whole mission until the hero was first hit (2026-10-04 smoke
## check). Announce the current value on mission start and each wave start.
func _broadcast_health() -> void:
	if _max_hp > 0.0:
		GEventBus.hero_health_changed.emit(_current_hp, _max_hp)


# ---------------------------------------------------------------------------
# Story-003 (S4-05): Auto-Attack
# ---------------------------------------------------------------------------

## Rule 3: fires unconditionally at tuning.auto_attack_interval_s (Timer node, non-physics
## caller — ADR-0010 Engine Note). CDR does not affect this rate; the Timer's
## wait_time is a fixed constant, never derived from get_effective_stat(&"cdr").
##
## Three-hit combo (Rule 6a, 2026-12-23): the interval is shared out unevenly
## over the three blows (same average), so the handler restarts the timer.
##
## Rule 4/5/6: selects the priority target (see _select_target()) and, if one exists,
## always hits (no miss chance), rolls a crit, and emits hero_auto_attacked
## synchronously with a fully pre-computed HeroAutoAttackEvent payload — D&S needs no
## back-reference to Hero (ADR-0010).
##
## Rule 7: a swing in progress completes even if the hero moves out of range —
## satisfied structurally: range is checked only inside _select_target(), never
## re-validated after the target is chosen, so this callback never aborts a swing
## once a target has been selected.
func _on_attack_timer_timeout() -> void:
	# DEAD covers a finished mission (DEFEAT or MISSION_COMPLETE): the monsters stay cached and frozen
	# behind the outcome panel until Retry, and a dead Hero must not keep striking them.
	if _phase == HeroPhase.DEAD:
		return
	var t: HeroTuning = _tuning()
	# Rules 26b, 26d: no new blow while sprinting or repairing. One already winding up still lands (Rule 7).
	if (_sprinting or _repairing) and not _swing_started:
		_attack_timer.start(t.sprint_attack_recovery_s)
		return
	var target_id: int = _select_target()
	if target_id == -1:
		_swing_started = false
		_attack_timer.start(t.auto_attack_interval_s * t.combo_interval_shares[0])
		return
	var step: int = _combo_step
	_start_swing(target_id, 0.0)
	_swing_started = false
	_combo_step = (step + 1) % t.combo_damage_multipliers.size()
	_combo_hold_remaining = t.combo_hold_s
	_attack_timer.start(t.auto_attack_interval_s * t.combo_interval_shares[step])

	var payload: HeroAutoAttackEvent = _build_auto_attack(target_id)
	payload.base_damage *= t.combo_damage_multipliers[step]
	if _longshot:
		payload.base_damage *= t.longshot_damage_multiplier
	payload.is_crit = randf() < _effective_crit_chance()
	payload.hero_lifesteal_fraction = get_effective_stat(&"lifesteal")
	var target_position: Vector2 = _monster_world_position(target_id,
			_monster_cache[target_id]["cell"] as Vector2i)
	if _longshot:
		_shoot_bolt(step, payload, target_position)
		return
	GEventBus.hero_auto_attacked.emit(payload)
	var splash_radius: float = 0.0
	if step == COMBO_FINISHER:
		splash_radius = t.combo_splash_radius_cells * GGrid.get_cell_size()
		_splash(target_id, target_position, splash_radius, payload.base_damage * t.combo_splash_share)
	GEventBus.hero_combo_struck.emit(step, target_position, splash_radius)


## Rule 6b: a Longshot basic attack. The third bolt flies on to the end of the
## reach and also hits every other targetable monster on that line.
func _shoot_bolt(step: int, payload: HeroAutoAttackEvent, target_position: Vector2) -> void:
	var from: Vector2 = global_position
	var end: Vector2 = target_position
	_bolt_hits[payload.target_id] = true
	GEventBus.hero_auto_attacked.emit(payload)
	if step == COMBO_FINISHER:
		var t: HeroTuning = _tuning()
		end = from + from.direction_to(target_position) * get_basic_attack_reach()
		var half_width: float = t.longshot_pierce_half_width_cells * GGrid.get_cell_size()
		_strike_others(payload.target_id, payload.base_damage * t.longshot_pierce_share, func(at: Vector2) -> bool:
			return Geometry2D.get_closest_point_to_segment(at, from, end).distance_to(at) <= half_width)
	GEventBus.hero_bolt_shot.emit(step, from, end)


## Rule 6: a basic attack on `target_id` at full base damage, no crit and no
## lifesteal (the caller adds those to the main blow only).
func _build_auto_attack(target_id: int) -> HeroAutoAttackEvent:
	var entry: Dictionary = _monster_cache[target_id] as Dictionary
	var payload := HeroAutoAttackEvent.new()
	# GDD Formula 2 (ADR-0010): damage x (1 + tower_affinity_bonus).
	payload.base_damage = get_effective_stat(&"physical_attack") * (1.0 + get_effective_stat(&"tower_affinity"))
	payload.target_id = target_id
	# CRIT_MULTIPLIER_BASE is now folded into get_effective_stat() itself
	# (Hero Combat & Stats Redesign, 2026-09-18, _apply_stat_cap()) — no
	# longer added here separately.
	payload.crit_multiplier_effective = get_effective_stat(&"crit_multiplier")
	payload.hero_bonus_tier = entry.get("tier", 0) as int
	# Auto-attack is always physical (Hero Combat & Stats Redesign,
	# 2026-09-18, Section 3.5) — damage_type left at its "physical" default,
	# target_elemental_resist left at its 0.0 default (never consulted for a
	# physical hit).
	payload.target_armor = entry.get("armor", 0.0) as float
	payload.target_evasion = entry.get("evasion", 0.0) as float
	payload.hero_level = _current_level
	return payload


## Rule 6a: the slam's shockwave deals `damage` to every other targetable
## monster within `radius` of the blow.
func _splash(target_id: int, center: Vector2, radius: float, damage: float) -> void:
	_strike_others(target_id, damage, func(at: Vector2) -> bool: return at.distance_to(center) <= radius)


## A basic attack of `damage` on every targetable monster but `target_id` whose
## world position passes `in_area`.
func _strike_others(target_id: int, damage: float, in_area: Callable) -> void:
	for entity_id: int in _monster_cache.keys():
		if entity_id == target_id or not _monster_cache.has(entity_id) or not _is_targetable(entity_id):
			continue
		var at: Vector2 = _monster_world_position(entity_id, _monster_cache[entity_id]["cell"] as Vector2i)
		if not in_area.call(at):
			continue
		var payload: HeroAutoAttackEvent = _build_auto_attack(entity_id)
		payload.base_damage = damage
		if _longshot:
			_bolt_hits[entity_id] = true
		GEventBus.hero_auto_attacked.emit(payload)


## The combo starts over once no blow has landed for combo_hold_s.
func _tick_combo(delta: float) -> void:
	_combo_hold_remaining = maxf(0.0, _combo_hold_remaining - delta)
	if _combo_hold_remaining == 0.0:
		_combo_step = 0


## Starts the model's wind-up early enough that the hammer lands with the blow.
func _wind_up_swing() -> void:
	if _model == null or _swing_started or _sprinting or _repairing or _phase == HeroPhase.DEAD:
		return
	if _attack_timer.time_left > HeroSwing.windup_seconds(_swing_step()):
		return
	var target_id: int = _select_target()
	if target_id != -1:
		_start_swing(target_id, _attack_timer.time_left)


## Swings the model at `target_id`, the blow landing in `lead` seconds. No-op
## while it is already winding up for this blow, or without a 3D model.
func _start_swing(target_id: int, lead: float) -> void:
	if _swing_started or _model == null or not is_instance_valid(_scenery):
		return
	_swing_started = true
	var at: Vector2 = _monster_world_position(target_id, _monster_cache[target_id]["cell"] as Vector2i)
	_model.play_swing(_swing_step(), at - global_position, lead, _scenery.get_z_stretch())


## The HeroSwing step that shows the next basic attack in the current stance.
func _swing_step() -> int:
	if not _longshot:
		return _combo_step
	return HeroSwing.HEAVY_BOLT if _combo_step == COMBO_FINISHER else HeroSwing.BOLT


## Swings the throwing arm of the 3D model toward `direction` (Rule 26c). A
## basic attack already winding up keeps its own swing.
## Example: hero.play_throw(landing - hero.global_position)
func play_throw(direction: Vector2) -> void:
	if _model != null and not _swing_started and is_instance_valid(_scenery):
		_model.play_swing(0, direction, THROW_LEAD_SECONDS, _scenery.get_z_stretch())


## Rule 4: target priority: shortest route left to the gate, then lower current HP,
## then first in cache order (spawn order). Without a combat registry (unit
## fixtures) the cached path step and HP stand in. Only monsters within range of
## the hero count: attack_range is a world-unit distance, measured to the live
## position from monster_position_source.
## Returns -1 when no monster is in range. `within` (world units) replaces the
## stance's basic attack reach (Rule 6b), for skills with a reach of their own.
## Monsters in `but` are passed over.
func _select_target(within: float = -1.0, but: Array[int] = []) -> int:
	var attack_range: float = within if within >= 0.0 else get_basic_attack_reach()
	var best_id: int = -1
	var best_distance: float = INF
	var best_hp: float = INF
	var indexed: bool = combat_registry != null and combat_registry.use_index()
	var candidates: Array = combat_registry.nearby(global_position, attack_range) if indexed else _monster_cache.keys()
	for entity_id: int in candidates:
		if not _monster_cache.has(entity_id) or but.has(entity_id):
			continue
		var entry: Dictionary = _monster_cache[entity_id] as Dictionary
		var world_pos: Vector2 = _monster_world_position(entity_id, entry["cell"] as Vector2i)
		if global_position.distance_to(world_pos) > attack_range:
			continue
		if not _is_targetable(entity_id):
			continue
		var distance: float = combat_registry.distance_to_goal(entity_id) if combat_registry != null \
				else -float(entry["path_step"])
		var hp: float = combat_registry.current_hp(entity_id) if combat_registry != null else float(entry["hp"])
		if distance < best_distance or (distance == best_distance and hp < best_hp):
			best_distance = distance
			best_hp = hp
			best_id = entity_id
	return best_id


## False while the monster is underground (see monster_targetable_source).
func _is_targetable(entity_id: int) -> bool:
	if combat_registry != null and not combat_registry.is_targetable(entity_id):
		return false
	return not monster_targetable_source.is_valid() or monster_targetable_source.call(entity_id)


## Live world position of a monster for targeting, falling back to its cached cell's centre.
func _monster_world_position(entity_id: int, cell: Vector2i) -> Vector2:
	if monster_position_source.is_valid():
		var live: Vector2 = monster_position_source.call(entity_id)
		if live != Vector2.INF:
			return live
	return GGrid.cell_to_world(cell)


## Story-003 (S4-05) monster cache population — same pattern as Tower System's
## monster cache (ADR-0007 precedent). Tier is resolved once here via
## GameDataRegistry (S4-02) since MonsterResource.tier is immutable per monster type.
func _on_monster_spawned(payload: MonsterSpawnedEvent) -> void:
	var resource: MonsterResource = GGameDataRegistry.get_monster_resource(payload.monster_id)
	_monster_cache[payload.entity_id] = {
		"cell": payload.grid_position,
		"hp": payload.hp_max,
		"monster_id": payload.monster_id,
		"tier": resource.tier if resource != null else 0,
		"path_step": 0,
		# Hero Combat & Stats Redesign (2026-09-18): cached once at spawn
		# (immutable per monster type, same reasoning as "tier" above) so
		# _on_attack_timer_timeout()/_resolve_skill_hit() can resolve target
		# mitigation without a second GameDataRegistry lookup per attack.
		"armor": resource.armor if resource != null else 0.0,
		"evasion": resource.evasion if resource != null else 0.0,
		"elemental_resistances": resource.elemental_resistances if resource != null else {},
	}


## path_step_index is the real substitute for a continuous path-progress float:
## a higher index means further along the route (closer to the GOAL), which is all
## Rule 4's target-priority formula needs.
func _on_monster_cell_entered(entity_id: int, grid_cell: Vector2i, path_step_index: int) -> void:
	if _monster_cache.has(entity_id):
		var entry: Dictionary = _monster_cache[entity_id] as Dictionary
		entry["cell"] = grid_cell
		entry["path_step"] = path_step_index


## Removes the monster from the cache — no longer a valid attack target.
## Hero Leveling System (2026-09-19): also grants kill XP by distance band
## (Formula L2) -- resolved BEFORE the cache erase line only in the sense
## that both read payload's own fields, never _monster_cache, so ordering
## between these two lines does not matter; kept in this order (XP first)
## purely for readability (XP is this handler's newer, less structural
## concern).
func _on_monster_died(payload: MonsterDiedEvent) -> void:
	_grant_xp(_resolve_kill_xp_band(payload))
	_monster_cache.erase(payload.entity_id)


## Monster System dropped every monster without per-entity deaths (launch /
## Retry): no XP, just forget them so the hero never targets a ghost id.
func _on_monsters_cleared() -> void:
	_monster_cache.clear()
	_bolt_hits.clear()
	_wards.clear()


## Hero Leveling System (2026-09-19): batched deaths (DEATH_BATCH_THRESHOLD
## exceeded, monster_manager.gd) resolve kill XP identically to individual
## monster_died -- Hero had no subscription to this signal before this
## addition (it only ever needed per-entity cache cleanup, which
## monsters_died_batch's own emitter does not require of subscribers).
## Each entry resolved independently, matching ResourceEconomy's own
## established "no shared/batched rounding state across a batch" precedent.
func _on_monsters_died_batch(payloads: Array[MonsterDiedEvent]) -> void:
	for payload: MonsterDiedEvent in payloads:
		_grant_xp(_resolve_kill_xp_band(payload))
		_monster_cache.erase(payload.entity_id)


## Hero Leveling System (2026-09-19), Section 3.2: flat XP per wave clear.
## was_boss_breached is ignored -- wave_completed fires once per wave clear
## regardless of breach outcome, and this XP source is deliberately
## unconditional per the governing spec (no partial-credit/breach-penalty
## rule was specified).
## Also heals WAVE_CLEAR_HEAL_FRACTION of max HP through _on_hero_healed. The XP grant
## runs FIRST, so a same-wave level-up that raises _max_hp makes the heal a quarter of
## the NEW max (intended, player-favourable; hero.md rule 25a).
func _on_wave_completed(_wave_number: int, _enemies_remaining: int, _was_boss_breached: bool) -> void:
	_grant_xp(WAVE_COMPLETION_XP)
	# Hero-damage spec §4.5: partial heal through the existing path, so the phase guard
	# (a DEAD Hero is never healed) and the overheal clamp both apply.
	var heal: int = roundi(_max_hp * WAVE_CLEAR_HEAL_FRACTION)
	if heal > 0:
		_on_hero_healed(heal)
	_salute_cleared_wave()


# ---------------------------------------------------------------------------
# Story-005 (ADR-0010): Tower Cache
# ---------------------------------------------------------------------------

## Populates the tower cache from the tower_placed payload. archetype arrives
## as String on this payload; cast to StringName for Hero's StringName
## stat/archetype convention. Only tower_id/archetype/grid_position are
## needed by Tower Affinity.
## Amendment 2026-07-19 (Epic 06 Story 008): tower_placed promoted to a
## TowerPlacedEvent Resource payload.
func _on_tower_placed(payload: TowerPlacedEvent) -> void:
	_tower_cache[payload.tower_id] = {"archetype": StringName(payload.archetype), "cell": payload.grid_position,
			"terrain_level": payload.terrain_level}


## Voluntary removal (SCOUT/INTERMISSION) — erase from cache. grid_position/archetype
## are not needed once the entry is being erased.
func _on_tower_removed(tower_id: int, _grid_position: Vector2i, _archetype: String, _constellation_eligibility_tag: String) -> void:
	_tower_cache.erase(tower_id)


## Mid-wave destruction — erase from cache. Functionally identical to
## _on_tower_removed; kept as a separate handler per ADR-0010's three-signal
## subscription contract (tower_placed / tower_removed / tower_destroyed).
func _on_tower_destroyed(tower_id: int, _grid_position: Vector2i, _archetype: String,
		_footprint: Array, _constellation_eligibility_tag: String) -> void:
	_tower_cache.erase(tower_id)


# ---------------------------------------------------------------------------
# Story-007 (TR-hero-005): Hero Skill System
# ---------------------------------------------------------------------------

## Test-only injection seam overriding the registry-self-populated
## _skill_cooldowns field (see its doc comment — TD-hero-002). Mirrors this
## codebase's established _inject() pattern (GameDataRegistry,
## PathfindingSystem, SceneManager). Call before exercising activate_skill() /
## slot assignment in tests; production code never calls this.
func _inject_skill_data(cooldowns: Dictionary[StringName, float]) -> void:
	_skill_cooldowns = cooldowns


## Rule 8: assigns a skill to an active slot (A-D) — bookkeeping only, for
## activate_skill()'s per-slot skill_id/cooldown lookup. Real signal signature
## (verified against src/foundation/event_bus/event_bus.gd):
## active_skill_equipped(slot_index: int, skill_id: String) — "Player assigns
## a skill to an active slot at Sanctuary." Hero SUBSCRIBES to this signal
## (connected in _ready(), disconnected in _exit_tree(), matching every other
## EventBus subscription in this file) — it does not expose a public
## assign_skill() API.
##
## ADR-0030 correction (Story 003, Epic 08): this handler previously also
## called _recompute_ultimate() to independently derive the Ultimate from
## _skill_slots — removed. Hero Skill Build (Autoload #13) now owns Ultimate
## derivation entirely and is the sole emitter of active_skill_equipped in
## production; Hero only ever applies the resolved ultimate_id it receives
## via ultimate_skill_changed (_on_ultimate_skill_changed() below), never
## re-deriving it from raw skill IDs (Rule 9's ownership boundary).
func _on_active_skill_equipped(slot_index: int, skill_id: String) -> void:
	assert(slot_index >= 0 and slot_index < 4, "Slot index must be 0-3")
	if _queued_slot == slot_index:
		_queued_slot = -1
	_skill_slots[slot_index] = StringName(skill_id)


## Rule 9 / Rule 10 / AC-12 (ADR-0030): applies the resolved Ultimate ID
## verbatim from Hero Skill Build's emission — Hero never re-derives it.
## Discards any active Ultimate cooldown timer unconditionally (GDD Rule 10
## EC: "any active Ultimate cooldown timer is discarded" whenever the active-
## skill combination changes) — Hero Skill Build re-emits ultimate_skill_changed
## on every active-slot change, even when the resolved ID is unchanged
## (AC-11), so discarding here on every receipt correctly reproduces the EC
## without Hero needing to detect the change itself.
func _on_ultimate_skill_changed(ultimate_id: String) -> void:
	_ultimate_id = StringName(ultimate_id)
	_ultimate_cooldown_timer.stop()


## Rule 12: activates the skill in the given slot (A-D). No-op if the slot is
## empty (Rule 8 edge case — no event emitted, no timer started). No-op if the
## slot's cooldown Timer is still running (code review fix — without this
## guard the Timer was cosmetic: nothing enforced it, so a slot could be
## reactivated instantly with zero rate-limiting). CDR is resolved fresh via
## get_effective_stat(&"cdr") every activation — never cached (control manifest
## requirement) — and applied per Rule 12's formula: effective_cooldown =
## base_cooldown x (1 - cdr), floored at 0.5s.
##
## TD-hero-001 (Skill Power implementation, 2026-08-26): also resolves the
## cast's damage via _resolve_skill_hit() — see that method's own doc comment.
## This closes the previous "no consumer of hero_skill_activated" gap
## (skill_resource.gd's original doc comment, and this method's own prior
## comment below) — damage-status.md Rule IX/Formula D7 now exists and is
## wired here as the emitting side.
##
## Rule 12a (2026-12-23): a skill that needs a target is refused, cooldown
## unspent, when nothing it could hit is in reach.
func activate_skill(slot_index: int) -> void:
	if _phase == HeroPhase.DEAD:
		return  # mission over (DEFEAT/MISSION_COMPLETE): no casts behind the outcome panel
	var skill_id: StringName = _skill_slots[slot_index]
	if skill_id == &"":
		return
	if not _skill_cooldown_timers[slot_index].is_stopped():
		if _skill_cooldown_timers[slot_index].time_left <= SKILL_BUFFER_S:
			_queued_slot = slot_index
		return  # still on cooldown — reject reactivation
	if not _can_cast(skill_id):
		GEventBus.hero_skill_out_of_reach.emit(slot_index)
		return
	var data: HeroSkillEffectResource = GHeroSkillBuild.get_effect(skill_id)
	var base_cooldown: float = _skill_cooldowns.get(skill_id, 0.0) * (data.cooldown_scale if data != null else 1.0)
	var cdr: float = get_effective_stat(&"cdr")  # capped at tuning.cdr_cap (0.75) by Formula 1
	var effective_cooldown: float = maxf(0.5, base_cooldown * (1.0 - cdr))
	_start_cooldown_timer(slot_index, effective_cooldown)
	GEventBus.hero_skill_cooldown_updated.emit(slot_index, effective_cooldown, effective_cooldown)
	# Real signal: hero_skill_activated(skill_id: String, target_position: Vector2)
	# — not "hero_skill_used" (that signal does not exist). String, not
	# StringName — cast at emit time.
	GEventBus.hero_skill_activated.emit(String(skill_id), global_position)
	_apply_cast_buff(skill_id)
	_resolve_skill_hit(skill_id)


## False when the skill needs a monster in reach and there is none (a dash may
## also follow the walk input).
func _can_cast(skill_id: StringName) -> bool:
	var data: HeroSkillEffectResource = GHeroSkillBuild.get_effect(skill_id)
	if data == null or not HeroSkillShape.strikes(data) or not HeroSkillShape.NEEDS_TARGET.has(data.delivery):
		return true
	if data.delivery == "dash":
		return _input_direction != Vector2.ZERO or _select_target(get_effective_stat(&"attack_range")) != -1
	return _select_target(HeroSkillShape.aim_range_cells(data) * GGrid.get_cell_size()) != -1


## The cast's buffs (Rule 12a): heal, shield, attack power, lifesteal and the
## towers around the hero. Most such skills strike nothing. Re-casting refreshes,
## never stacks: the hero's own buffs share one key and one timer.
func _apply_cast_buff(skill_id: StringName) -> void:
	var data: HeroSkillEffectResource = GHeroSkillBuild.get_effect(skill_id)
	if data == null:
		return
	var key := StringName("skill:%s" % skill_id)
	apply_heal(roundi(_max_hp * data.cast_heal))
	if data.cast_shield > 0.0:
		set_shield(key, roundi(_max_hp * data.cast_shield))
	if data.hero_power > 0.0:
		set_effect_modifier(key, {&"physical_attack": data.hero_power, &"magic_attack": data.hero_power})
	var stats: Dictionary = {}
	if data.secondary_effect == "lifesteal_bonus":
		stats[&"lifesteal"] = data.secondary_value
	if not stats.is_empty() or data.cast_shield > 0.0 or data.hero_power > 0.0:
		add_timed_flat_buff(key, stats, maxf(data.buff_duration, data.secondary_duration))
	if data.tower_haste > 0.0 or data.tower_damage > 0.0:
		GEventBus.hero_towers_rallied.emit(global_position, data.reach_cells * GGrid.get_cell_size(),
				data.tower_haste, data.tower_damage, data.buff_duration)


## Adds (or refreshes) a timed flat stat buff under `key`.
## Example: `hero.add_timed_flat_buff(&"skill:phys_last_stand", {&"lifesteal": 0.1}, 6.0)`
func add_timed_flat_buff(key: StringName, stats: Dictionary, duration: float) -> void:
	if duration <= 0.0:
		return
	_timed_flat_buffs[key] = {&"stats": stats.duplicate(), &"remaining": duration}


## True while a timed flat buff is live under `key`.
func has_timed_flat_buff(key: StringName) -> bool:
	return _timed_flat_buffs.has(key)


func _timed_flat_total(stat_name: StringName) -> float:
	var total: float = 0.0
	for key: StringName in _timed_flat_buffs:
		total += float((_timed_flat_buffs[key][&"stats"] as Dictionary).get(stat_name, 0.0))
	return total


func _tick_timed_flat_buffs(delta: float) -> void:
	if _timed_flat_buffs.is_empty():
		return
	for key: StringName in _timed_flat_buffs.keys():
		var left: float = float(_timed_flat_buffs[key][&"remaining"]) - delta
		if left <= 0.0:
			_timed_flat_buffs.erase(key)
			clear_shield(key)
			clear_effect_modifier(key)
		else:
			_timed_flat_buffs[key][&"remaining"] = left


## The data of one cast: the skill with its modifiers, struck harder by the hero's
## surge and by a counted cast. Counts the cast. Null for an unknown skill.
func _prepare_cast(skill_id: StringName) -> HeroSkillEffectResource:
	var data: HeroSkillEffectResource = GHeroSkillBuild.get_effect(skill_id)
	if data == null or not HeroSkillShape.strikes(data):
		return data
	var surge: float = _timed_flat_total(&"skill_surge")
	var scale: float = 1.0 + surge
	if data.nth_cast > 0:
		_cast_counts[skill_id] = _cast_counts.get(skill_id, 0) + 1
		if _cast_counts[skill_id] % data.nth_cast == 0:
			scale *= data.nth_cast_scale
		GEventBus.hero_strong_cast_changed.emit(skill_id, _cast_counts[skill_id] % data.nth_cast == data.nth_cast - 1)
	if data.surge > 0.0:
		add_timed_flat_buff(SURGE_KEY, {&"skill_surge": minf(surge + data.surge, SURGE_CAP)}, SURGE_SECONDS)
		GEventBus.hero_surge_changed.emit(minf(surge + data.surge, SURGE_CAP), SURGE_SECONDS)
	if scale != 1.0:
		data = data.duplicate()
		data.skill_power_coefficient *= scale
	return data


## Rule 12a (2026-12-23): resolves one cast by the skill's delivery. Skills
## without a damage type only buff (_apply_cast_buff) and strike nothing. A dash
## lunges; wards, totems and channels strike in pulses; a beam strikes the
## priority target and then chains; everything else strikes every targetable
## monster inside its HeroSkillShape, one hero_skill_attacked per monster
## (damage-status.md Rule IX.8). A cast with nothing to hit strikes nothing;
## activate_skill() refuses those before the cooldown starts.
func _resolve_skill_hit(skill_id: StringName) -> void:
	var data: HeroSkillEffectResource = _prepare_cast(skill_id)
	if data == null:
		return
	if not HeroSkillShape.strikes(data):
		_pose_cast(data, _facing)
		GEventBus.hero_skill_cast.emit(skill_id, global_position, global_position, data)
		return
	match data.delivery:
		"dash":
			_resolve_dash(data, skill_id)
			return
		"ward", "totem", "channel":
			_pose_cast(data, _facing)
			GEventBus.hero_skill_cast.emit(skill_id, global_position, global_position, data)
			_plant_ward(data, skill_id)
			return
	# One shot, and one more at another monster for every extra shot. All are aimed
	# before the first lands: a shot can kill the next one's target.
	var cell: float = GGrid.get_cell_size()
	var aims: Dictionary[int, Vector2] = {}
	for shot: int in 1 + data.extra_shots:
		var target_id: int = _select_target(HeroSkillShape.aim_range_cells(data) * cell, aims.keys())
		if target_id == -1:
			break
		aims[target_id] = _monster_world_position(target_id, _monster_cache[target_id]["cell"] as Vector2i)
	if aims.is_empty():
		return
	var origin: Vector2 = global_position
	_pose_cast(data, origin.direction_to(aims.values()[0]))
	for target_id: int in aims:
		GEventBus.hero_skill_cast.emit(skill_id, origin, aims[target_id], data)
		if data.delivery == "beam":
			_strike_ids(data, skill_id, [target_id])
		else:
			_strike_monsters(data, skill_id, HeroSkillShape.area(data, origin, aims[target_id], cell))


## Swings the model for a cast: heavy melee blows and planted totems use the
## combo's slam, the rest its quick sweep. Skipped mid-swing, so casting never
## delays a basic attack.
func _pose_cast(data: HeroSkillEffectResource, direction: Vector2) -> void:
	if _model == null or _swing_started or not is_instance_valid(_scenery):
		return
	var heavy: bool = data.delivery in ["totem", "ward"] or data.skill_power_coefficient >= 1.5
	_model.play_swing(COMBO_FINISHER if heavy else 0, direction, CAST_POSE_LEAD_S, _scenery.get_z_stretch())


## Skill secondary effects spec: chain leaps from the struck monster to further
## monsters, each the nearest unhit one within CHAIN_RADIUS_CELLS of the previous
## target: secondary_count of them at secondary_value of the power for a chaining
## skill, then the Chain modifier's own. `struck` maps every monster the cast hit
## to the cell it stood in (the hit may have killed it); the leaps start at the last.
func _resolve_chain(data: HeroSkillEffectResource, skill_id: StringName, struck: Dictionary[int, Vector2i]) -> void:
	var own_jumps: int = data.secondary_count if data.secondary_effect == "chain" else 0
	if own_jumps + data.bonus_chain_jumps == 0:
		return
	var hit: Array[int] = struck.keys()
	var from_cell: Vector2i = struck[hit[-1]]
	var from_pos: Vector2 = _monster_world_position(hit[-1], from_cell)
	var bolt: HeroSkillEffectResource = data
	if data.delivery != "beam":  # a leap looks like a bolt, whatever the skill looks like
		bolt = data.duplicate()
		bolt.delivery = "beam"
	for jump: int in own_jumps + data.bonus_chain_jumps:
		var best: int = -1
		var best_dist: float = CHAIN_RADIUS_CELLS + 0.001
		for entity_id: int in _monster_cache:
			if hit.has(entity_id) or not _is_targetable(entity_id):
				continue
			var d: float = Vector2(((_monster_cache[entity_id] as Dictionary).get("cell", Vector2i.ZERO) as Vector2i) - from_cell).length()
			if d < best_dist:
				best_dist = d
				best = entity_id
		if best == -1:
			return
		hit.append(best)
		from_cell = (_monster_cache[best] as Dictionary).get("cell", Vector2i.ZERO)
		var jump_to: Vector2 = _monster_world_position(best, from_cell)
		GEventBus.hero_skill_cast.emit(skill_id, from_pos, jump_to, bolt)
		from_pos = jump_to
		GEventBus.hero_skill_attacked.emit(_build_skill_payload(data, skill_id, best,
				data.secondary_value if jump < own_jumps else data.bonus_chain_power))


## Dash Strike (2026-12-08): lunges up to reach_cells toward the priority
## target, stopping DASH_HIT_HALF_WIDTH_CELLS / 2 short of it (or along the
## walk input when nothing is in range; no input and no target = no dash),
## then strikes every targetable monster within DASH_HIT_HALF_WIDTH_CELLS of
## the travelled line. Walls and towers stop the lunge (move_and_collide).
func _resolve_dash(data: HeroSkillEffectResource, skill_id: StringName) -> void:
	var cell: float = GGrid.get_cell_size()
	var start: Vector2 = global_position
	var direction: Vector2 = _input_direction.normalized()
	var travel: float = data.reach_cells * cell
	var target_id: int = _select_target(get_effective_stat(&"attack_range"))
	if target_id != -1:
		var to_target: Vector2 = _monster_world_position(target_id, _monster_cache[target_id]["cell"] as Vector2i) - start
		if to_target.length() > 0.001:
			direction = to_target.normalized()
		travel = clampf(to_target.length() - DASH_HIT_HALF_WIDTH_CELLS * cell * 0.5, 0.0, travel)
	if direction == Vector2.ZERO:
		return
	move_and_collide(direction * travel)
	global_position = clamp_to_grid(global_position)
	GEventBus.hero_dashed.emit(start, global_position)
	_strike_monsters(data, skill_id, func(world_pos: Vector2) -> bool:
		return Geometry2D.get_closest_point_to_segment(world_pos, start, global_position).distance_to(world_pos) <= DASH_HIT_HALF_WIDTH_CELLS * cell)


## Warding Stone (2026-12-08): plants a ward at the hero's feet. It strikes
## at once, then every zone_pulse_interval s while zone_duration lasts. Totems
## work the same; a channel is a ward that stays on the hero.
func _plant_ward(data: HeroSkillEffectResource, skill_id: StringName) -> void:
	var follows: bool = data.delivery == "channel"
	_wards.append({&"skill_id": skill_id, &"data": data, &"position": global_position, &"follows": follows,
			&"remaining": data.zone_duration, &"pulse_left": 0.0})
	if not follows:
		GEventBus.hero_ward_planted.emit(global_position, data.reach_cells * GGrid.get_cell_size(),
				data.zone_duration, data.zone_pulse_interval, data.damage_type, data.delivery == "totem")
	_tick_wards(0.0)


## Counts every ward down and fires its pulses. Pulses fire from _process (not
## the physics step) so their hero_skill_attacked emissions are never physics callers.
func _tick_wards(delta: float) -> void:
	if _wards.is_empty():
		return
	if _phase == HeroPhase.DEAD:
		_wards.clear()
		return
	for i: int in range(_wards.size() - 1, -1, -1):
		var ward: Dictionary = _wards[i]
		var data: HeroSkillEffectResource = ward[&"data"]
		var pulse_left: float = float(ward[&"pulse_left"]) - delta
		var remaining: float = float(ward[&"remaining"]) - delta
		# remaining - pulse_left is the ward's life left at the moment the pulse
		# fell due, so a pulse due exactly at expiry still fires (5 pulses for
		# a 6 s ward at 1.5 s) even when the frame overshoots it.
		if pulse_left <= 0.0 and remaining - pulse_left >= -0.001:
			pulse_left += data.zone_pulse_interval
			var centre: Vector2 = global_position if ward[&"follows"] else ward[&"position"]
			var radius: float = data.reach_cells * GGrid.get_cell_size()
			_strike_monsters(data, ward[&"skill_id"], func(world_pos: Vector2) -> bool:
				return centre.distance_to(world_pos) <= radius)
		if remaining <= 0.0:
			_wards.remove_at(i)
			continue
		ward[&"pulse_left"] = pulse_left
		ward[&"remaining"] = remaining


## Number of wards currently planted (for the HUD and tests).
func get_ward_count() -> int:
	return _wards.size()


## Emits one full-power skill hit at every targetable monster whose live world
## position passes `in_area`. Ids are gathered first: a hit can kill a monster
## and erase it from _monster_cache mid-loop.
func _strike_monsters(data: HeroSkillEffectResource, skill_id: StringName, in_area: Callable) -> void:
	var struck: Array[int] = []
	for entity_id: int in _monster_cache:
		if not _is_targetable(entity_id):
			continue
		if in_area.call(_monster_world_position(entity_id, _monster_cache[entity_id]["cell"] as Vector2i)):
			struck.append(entity_id)
	_strike_ids(data, skill_id, struck)


## Strikes `targets` at full power, then lets the cast chain on and shields the
## hero for what it struck (Fortify).
func _strike_ids(data: HeroSkillEffectResource, skill_id: StringName, targets: Array[int]) -> void:
	var struck: Dictionary[int, Vector2i] = {}
	for entity_id: int in targets:
		if _monster_cache.has(entity_id):
			struck[entity_id] = _monster_cache[entity_id]["cell"]
			GEventBus.hero_skill_attacked.emit(_build_skill_payload(data, skill_id, entity_id, 1.0))
	if struck.is_empty():
		return
	_resolve_chain(data, skill_id, struck)
	if data.fortify_shield > 0.0:
		set_shield(FORTIFY_KEY, roundi(_max_hp * minf(FORTIFY_CAP,
				float(get_shield(FORTIFY_KEY)) / _max_hp + data.fortify_shield * struck.size())))
		add_timed_flat_buff(FORTIFY_KEY, {}, FORTIFY_SECONDS)


## One skill hit's payload against `target_id`; `power_scale` scales the skill's
## coefficient (1.0 for the main hit, the chain fraction for jumps).
func _build_skill_payload(data: HeroSkillEffectResource, skill_id: StringName, target_id: int, power_scale: float) -> HeroSkillAttackEvent:
	var entry: Dictionary = _monster_cache[target_id] as Dictionary
	# "" (non-damage support/buff skill) normalizes to "physical" here —
	# matches this codebase's existing behavior of always emitting a real
	# damage hit regardless of a skill's effect_data.damage_type (D&S has
	# never gated on it); Section 3.6 flags this as a separate, out-of-scope
	# question this redesign does not attempt to resolve.
	var damage_type: String = data.damage_type
	if damage_type == "":
		damage_type = "physical"
	var attack_stat: StringName = &"physical_attack" if damage_type == "physical" else &"magic_attack"
	var elemental_resistances: Dictionary = entry.get("elemental_resistances", {}) as Dictionary
	var payload := HeroSkillAttackEvent.new()
	payload.skill_id = skill_id
	payload.effect = data
	payload.target_id = target_id
	# GDD Formula 2: effective_attack_final = effective_attack x
	# (1 + tower_affinity_bonus) — identical shape to
	# _on_attack_timer_timeout()'s base_damage line.
	payload.skill_power = get_effective_stat(attack_stat) * (1.0 + get_effective_stat(&"tower_affinity"))
	payload.skill_power_coefficient = data.skill_power_coefficient * power_scale
	payload.is_crit = randf() < _effective_crit_chance()
	# CRIT_MULTIPLIER_BASE is now folded into get_effective_stat() itself
	# (Hero Combat & Stats Redesign, 2026-09-18, _apply_stat_cap()).
	payload.crit_multiplier_effective = get_effective_stat(&"crit_multiplier")
	payload.hero_bonus_tier = entry.get("tier", 0) as int
	payload.damage_type = damage_type
	payload.target_armor = entry.get("armor", 0.0) as float
	payload.target_evasion = entry.get("evasion", 0.0) as float
	payload.target_elemental_resist = elemental_resistances.get(damage_type, 0.0) as float
	payload.hero_level = _current_level
	return payload


## Rule 8: starts (restarting if already running) the given slot's dedicated
## cooldown Timer — each slot's cooldown is fully independent of the other 3.
func _start_cooldown_timer(slot_index: int, effective_cooldown: float) -> void:
	var timer: Timer = _skill_cooldown_timers[slot_index]
	timer.stop()
	timer.wait_time = effective_cooldown
	timer.start()


## TD-hero-003 (fixed): Hero SUBSCRIBES to hero_ultimate_activated (fired by
## Mission HUD when the player presses the Ultimate button) — mirrors
## activate_skill()'s no-op/reject-reactivation guard pattern. No-op if no
## Ultimate is currently resolved (Rule 10 EC: empty slots or no table entry
## -> _ultimate_id == &""). No-op if still on cooldown (reject reactivation).
## Rule 12's CDR formula does NOT apply here — it is explicitly scoped to
## "active skill cooldowns" only; the raw data-defined cooldown is used as-is.
##
## Rule 10a (2026-12-23): the blast strikes every targetable monster in reach;
## MonsterManager adds the categories' riders per hit. Nothing in reach: refused,
## the charge is kept.
func _on_hero_ultimate_activated() -> void:
	# "EMPTY" is Hero Skill Build's own sentinel for "fewer than 4 slots
	# filled" (ADR-0030) — never a real, cooldown-having ultimate_id. Guarded
	# here alongside the pre-Hero-Skill-Build &"" default so a no-resolved-
	# Ultimate activation attempt is a silent no-op, not a spurious
	# "no cooldown data" error log (code review fix).
	if _phase == HeroPhase.DEAD or _ultimate_id == &"" or _ultimate_id == &"EMPTY":
		return
	if not _ultimate_cooldown_timer.is_stopped():
		return
	var table: UltimateComboTable = GGameDataRegistry.get_ultimate_combo_table()
	var cooldown: float = 0.0 if table == null else table.get_cooldown_for_ultimate(_ultimate_id)
	var effect: Dictionary = {} if table == null else table.get_effect(_ultimate_id)
	if cooldown <= 0.0 or effect.is_empty():
		push_error("[Hero] No cooldown or effect data for ultimate_id '%s' — Ultimate not activated." % _ultimate_id)
		return
	var centre: Vector2 = global_position
	var radius: float = float(effect["radius_cells"]) * GGrid.get_cell_size()
	var in_reach: Callable = func(world_pos: Vector2) -> bool: return centre.distance_to(world_pos) <= radius
	if not _any_targetable_in(in_reach):
		GEventBus.hero_ultimate_out_of_reach.emit()
		return
	_ultimate_cooldown_timer.start(cooldown)
	GEventBus.hero_skill_cooldown_updated.emit(ULTIMATE_SLOT_INDEX, cooldown, cooldown)
	_pose_ultimate()
	GEventBus.hero_ultimate_unleashed.emit(_ultimate_id, centre, radius)
	apply_heal(roundi(_max_hp * table.get_rider(_ultimate_id, "support", "heal_share")))
	var blast := HeroSkillEffectResource.new()
	blast.damage_type = effect["damage_type"]
	blast.skill_power_coefficient = effect["power"]
	_strike_monsters(blast, _ultimate_id, in_reach)


## True if any targetable monster's live world position passes `in_area`.
func _any_targetable_in(in_area: Callable) -> bool:
	for entity_id: int in _monster_cache:
		if _is_targetable(entity_id) \
				and in_area.call(_monster_world_position(entity_id, _monster_cache[entity_id]["cell"] as Vector2i)):
			return true
	return false


## The Ultimate looks like the combo's slam. The combo starts over after it, so
## the next blow does not cut the pose short.
func _pose_ultimate() -> void:
	_combo_step = 0
	_swing_started = false
	_attack_timer.start(_tuning().auto_attack_interval_s)
	if _model != null and is_instance_valid(_scenery):
		_model.play_swing(COMBO_FINISHER, _facing, ULTIMATE_POSE_LEAD_S, _scenery.get_z_stretch())


## A cooldown ended: tell the HUD at once (the 1 s broadcast only covers slots
## still cooling down, so without this the button would stay disabled).
func _on_cooldown_finished(slot_index: int, timer: Timer) -> void:
	GEventBus.hero_skill_cooldown_updated.emit(slot_index, 0.0, timer.wait_time)
	if slot_index == _queued_slot:
		_queued_slot = -1
		activate_skill(slot_index)


## TD-hero-003 (fixed): fires every COOLDOWN_BROADCAST_INTERVAL_S (1s) for
## Mission HUD's cooldown-fill display (design/gdd/hero.md Row 489). Slots 0-3
## are the 4 active skills; ULTIMATE_SLOT_INDEX (4) is the Ultimate — "Same
## mechanism as skill buttons" per the GDD's own UI Requirements note. Only
## slots currently on cooldown broadcast (the story's own recommended fix).
func _on_cooldown_broadcast_timeout() -> void:
	for i: int in range(_skill_cooldown_timers.size()):
		var timer: Timer = _skill_cooldown_timers[i]
		if not timer.is_stopped():
			GEventBus.hero_skill_cooldown_updated.emit(i, timer.time_left, timer.wait_time)
	if not _ultimate_cooldown_timer.is_stopped():
		GEventBus.hero_skill_cooldown_updated.emit(
				ULTIMATE_SLOT_INDEX, _ultimate_cooldown_timer.time_left, _ultimate_cooldown_timer.wait_time)


# ---------------------------------------------------------------------------
# Story-008 (Rule 19/20, AC-13, ADR-0002, ADR-0003): Hero Lifecycle, Death & Save
# ---------------------------------------------------------------------------

## Rule 20 + AC-13: real signal (verified against src/foundation/event_bus/event_bus.gd):
## hero_damage_taken(amount: int, source_type: int) — "Deferred one frame from
## hero_incoming_damage after D4 armor reduction applied." Carries no target_id;
## Hero is the implicit sole target (exactly one Hero per mission).
##
## Rule 20: outside COMBAT/INTERMISSION (i.e. IDLE_SANCTUARY, SCOUT, or DEAD),
## this is a no-op — no HP change, no hero_health_changed emission, no death check.
##
## AC-13: on lethal damage (HP <= 0 after this hit), hero_died fires
## synchronously from this same non-physics callback — no call_deferred, no
## 1-frame delay (ADR-0002 Rule 2 permits synchronous emission from
## non-physics callers). _phase is also set to DEAD directly here (not just
## via the mission_phase_changed round-trip below) so Hero's own DEAD state is
## guaranteed same-frame and self-contained, independent of WaveManager's
## internal locking state.
##
## TD-hero-005 (fixed 2026-07-08): this method used to ALSO directly emit
## mission_phase_changed(..., "DEFEAT", ...) itself. That was a real bug, not
## a design choice — WaveManager._on_hero_died() (Story 001, epic-04) is ALSO
## connected to hero_died and ALSO calls _transition_to(Phase.DEFEAT), which
## emits its own mission_phase_changed("DEFEAT") with proper _phase_locked
## reentrancy guards. Both emissions fired for a single hero_died, a genuine
## duplicate-emission bug (caught by
## hero_lifecycle_test.gd::test_ac13_damage_equal_to_current_hp_triggers_death_at_exactly_zero
## expecting exactly 1 mission_phase_changed emission, observing 2). The old
## doc comment here claimed "WaveManager's own DEFEAT transition logic is
## explicitly Out of Scope for its current implementation" — true when Hero's
## own Story 008 was written (2026-07-04), but Wave Manager's Story 001
## (2026-07-05, one day later) shipped real DEFEAT handling and this comment
## was never updated to match, so the duplicate was never caught until this
## test's full-suite regression run surfaced it. Fixed by removing Hero's own
## emission — WaveManager is the sole mission-phase FSM owner (matching
## ADR-0002's architecture); Hero already correctly reacts to WAVE_MANAGER's
## mission_phase_changed("DEFEAT") via _on_mission_phase_changed()'s existing
## match arm, so no functional behavior is lost, only the duplicate emission.
func _on_hero_damage_taken(amount: int, _source_type: int) -> void:
	if _phase != HeroPhase.COMBAT and _phase != HeroPhase.INTERMISSION:
		return  # Rule 20: hero cannot be attacked in IDLE_SANCTUARY/SCOUT/DEAD
	_break_sprint()
	# Set defensive effects spec §3.5: shields soak the (already mitigated) hit first.
	var to_hp: int = _absorb_with_shields(amount)
	if to_hp <= 0:
		return
	_current_hp = maxf(0.0, _current_hp - float(to_hp))
	GEventBus.hero_health_changed.emit(_current_hp, _max_hp)
	if _current_hp <= 0.0:
		_phase = HeroPhase.DEAD
		GEventBus.hero_died.emit()


## TD-story-001 AC-06 (fixed 2026-07-08), GDD Formula 6: D&S already computes
## heal_amount and only emits hero_healed when it is > 0 (event_bus.gd doc
## comment). Hero's sole responsibility here is the overheal clamp —
## `min(amount, max_hp - current_hp)` — never exceeding max_hp. No-op if the
## hero is not alive (DEAD) or not yet initialized (IDLE_SANCTUARY, _max_hp==0)
## — mirrors _on_hero_damage_taken()'s Rule 20 phase guard for symmetry, since
## a heal landing on a dead/uninitialized hero is not a real scenario at MVP.
## Does NOT re-emit hero_healed (event_bus.gd: "Hero System must NOT re-emit
## from its hero_healed handler" — that note guards against re-triggering the
## same cascade, not against emitting a different signal); emits
## hero_health_changed instead, matching _on_hero_damage_taken()'s existing
## precedent for HP-change observability (Mission HUD's HP bar).
func _on_hero_healed(amount: int) -> void:
	apply_heal(amount)


## Set defensive effects spec §3.5: the one heal path, shared by Damage & Status
## lifesteal (_on_hero_healed) and set effects (SetEffectController on_kill_heal).
## Same Rule 20 phase guard and max-HP clamp; never emits hero_healed.
## Example: `hero.apply_heal(9)`
func apply_heal(amount: int) -> void:
	if amount <= 0:
		return
	if _phase != HeroPhase.COMBAT and _phase != HeroPhase.INTERMISSION:
		return
	_current_hp = minf(_current_hp + float(amount), _max_hp)
	GEventBus.hero_health_changed.emit(_current_hp, _max_hp)


# ---------------------------------------------------------------------------
# Story-008 (ADR-0003): SaveRestorer interface
# ---------------------------------------------------------------------------

## ADR-0003 SaveRestorer interface (per save_persistence.gd's own doc comment).
## Called by GSavePersistence._collect_save_data() to key this system's entry
## in the master save Dictionary.
func get_save_key() -> String:
	return "hero"


## ADR-0003 primitive-only rule: Dictionary keys must be String, values must be
## primitive — StringName is not in the allowed-type list, only String is.
## _proximity_time (Dictionary[StringName, float]) and _skill_slots
## (Array[StringName]) are converted to String explicitly here via str()/String()
## rather than relying on Godot's store_var() to serialize StringName keys
## natively. This is required by ADR-0003's Primitive-Only Rule regardless of
## store_var()'s actual native StringName-key behaviour in 4.6.2 (which is not
## documented in docs/engine-reference/godot/ — see this story's report for the
## explicit call made on that open question).
func get_save_data() -> Dictionary:
	var proximity_data: Dictionary = {}
	for arch: StringName in _proximity_time:
		proximity_data[String(arch)] = _proximity_time[arch]
	var slots: Array = []
	for slot_id: StringName in _skill_slots:
		slots.append(String(slot_id))
	var class_bonuses_data: Dictionary = {}
	for stat: StringName in _accumulated_class_bonuses:
		class_bonuses_data[String(stat)] = _accumulated_class_bonuses[stat]
	return {
		"hp": _current_hp,
		"proximity_time": proximity_data,
		"primary_class": String(_primary_class),
		"class_locked": _class_locked,
		"skill_slots": slots,
		"level": _current_level,
		"xp": _current_xp,
		"class_bonuses": class_bonuses_data,
		"longshot": _longshot,
	}


## The state SavePersistence keeps when the Hero leaves the tree (mission end,
## defeat, retry). HP does not carry between missions: the next mission's Hero
## restores from this, so it is stored at full HP. Level, XP, class and slots
## carry over unchanged (hero.md Rule 32: growth persists across missions).
##
## Usage: called by GSavePersistence.unregister(); not for direct use.
func get_save_data_on_unregister() -> Dictionary:
	var data: Dictionary = get_save_data()
	data["hp"] = get_effective_stat(&"max_hp")
	return data


## Restores all Story-006/007/008 persisted fields. Returns false (not void!)
## on any malformed/missing data so SavePersistence's _restore_all_systems()
## falls back to reset_to_defaults() for this system — see that method's doc
## comment in save_persistence.gd. Validates presence and basic shape of every
## expected key before mutating any field (no partial-restore side effects on
## a rejected payload).
func restore_save_data(data: Dictionary) -> bool:
	if not (data.has("hp") and data.has("proximity_time") and data.has("primary_class")
			and data.has("class_locked") and data.has("skill_slots")
			and data.has("level") and data.has("xp") and data.has("class_bonuses")):
		return false

	var hp_value: Variant = data["hp"]
	if not (hp_value is float or hp_value is int):
		return false

	var proximity_raw: Variant = data["proximity_time"]
	if not (proximity_raw is Dictionary):
		return false

	var slots_raw: Variant = data["skill_slots"]
	if not (slots_raw is Array) or (slots_raw as Array).size() != 4:
		return false

	var class_locked_raw: Variant = data["class_locked"]
	if not (class_locked_raw is bool):
		return false

	var primary_class_raw: Variant = data["primary_class"]
	if not (primary_class_raw is String):
		return false

	var level_raw: Variant = data["level"]
	if not (level_raw is int) or (level_raw as int) < 1 or (level_raw as int) > LEVEL_CAP:
		return false

	var xp_raw: Variant = data["xp"]
	if not (xp_raw is int) or (xp_raw as int) < 0:
		return false

	var class_bonuses_raw: Variant = data["class_bonuses"]
	if not (class_bonuses_raw is Dictionary):
		return false

	var restored_proximity: Dictionary[StringName, float] = {}
	for key: Variant in (proximity_raw as Dictionary):
		var value: Variant = (proximity_raw as Dictionary)[key]
		if not (value is float or value is int):
			return false
		restored_proximity[StringName(String(key))] = float(value)

	var restored_slots: Array[StringName] = [&"", &"", &"", &""]
	for i in range(4):
		var slot_value: Variant = (slots_raw as Array)[i]
		if not (slot_value is String):
			return false
		restored_slots[i] = StringName(slot_value as String)

	var restored_class_bonuses: Dictionary[StringName, float] = {}
	for key: Variant in (class_bonuses_raw as Dictionary):
		var value: Variant = (class_bonuses_raw as Dictionary)[key]
		if not (value is float or value is int):
			return false
		restored_class_bonuses[StringName(String(key))] = float(value)

	_current_hp = float(hp_value)
	_proximity_time = restored_proximity
	_primary_class = StringName(primary_class_raw as String)
	_class_locked = class_locked_raw as bool
	_skill_slots = restored_slots
	_current_level = level_raw as int
	_current_xp = xp_raw as int
	_accumulated_class_bonuses = restored_class_bonuses
	_longshot = data.get("longshot", false) == true  # optional: saves before 2026-12-24 lack it
	return true


## Clears all Story-006/007/008 persisted fields to their starting values.
## Called by SavePersistence when no save data exists for this key, or when
## restore_save_data() rejects malformed data. max_hp is resolved fresh via
## get_effective_stat(&"max_hp") — returns 0.0 in production until a later
## story wires a real HeroResource (known, accepted pre-existing gap; see
## class doc comment history for Story 001/005/006).
func reset_to_defaults() -> void:
	if water_debuff_remaining > 0.0:  # a retry starts dry (ADR-0044)
		water_debuff_remaining = 0.0
		GEventBus.hero_water_debuff_changed.emit(false)
	_current_hp = get_effective_stat(&"max_hp")
	_max_hp = _current_hp
	_proximity_time.clear()
	_primary_class = &""
	_class_locked = false
	_skill_slots = [&"", &"", &"", &""]
	_queued_slot = -1
	_phase = HeroPhase.IDLE_SANCTUARY
	_combo_step = 0
	_combo_hold_remaining = 0.0
	_swing_started = false
	_longshot = false
	_repairing = false
	_bolt_hits.clear()
	_roll_remaining = 0.0
	_roll_invulnerable_remaining = 0.0
	_roll_cooldown_remaining = 0.0
	_winded_remaining = 0.0
	_set_sprinting(false)
	_current_level = 1
	_current_xp = 0
	_accumulated_class_bonuses.clear()
	clear_all_effect_modifiers()
	clear_all_shields()
	_timed_flat_buffs.clear()


## Stopgap, unchanged in effect from the two identical call sites this
## replaces (the_gap.gd's and mission_scene.gd's own _set_hero_placeholder_
## stats()) — no real HeroResource pipeline exists yet to author
## _base_stats externally (see that field's own doc comment). Both mission
## entry scenes now call this instead of poking _base_stats directly with
## their own duplicated literal, so the one placeholder value set has one
## source of truth (PLACEHOLDER_BASE_STATS above) until the real pipeline
## lands. Also calls reset_to_defaults() so _current_hp/_max_hp resolve
## against the newly-set base_stats immediately, matching both original
## call sites' own sequencing.
## Sets the difficulty reward multiplier for this mission (see
## DifficultyRewards.multiplier_for_tier()).
func set_reward_multiplier(multiplier: float) -> void:
	_reward_multiplier = maxf(multiplier, 0.0)


func apply_placeholder_base_stats() -> void:
	# Finding C1 (final review, 2026-09-19): reset_to_defaults() below also
	# resets _current_level/_current_xp to 1/0 -- this stopgap runs on
	# EVERY mission launch, well after Hero._ready()'s own correct
	# SavePersistence-driven restore already happened, so calling
	# reset_to_defaults() unguarded here was silently wiping a player's
	# real progress on every single mission entry. Save/restore level and
	# xp around this call, and re-derive/re-apply the level-up growth this
	# reseed would otherwise discard (see _reapply_persistent_level_growth()).
	# Round-2 fix (scoped re-review, 2026-09-19): _accumulated_class_bonuses
	# needs the identical save/restore treatment -- reset_to_defaults()
	# clears it unconditionally too, and the first pass of this fix missed
	# that, silently losing the ledger on a second call in the same session
	# or on the next save.
	var saved_level: int = _current_level
	var saved_xp: int = _current_xp
	var saved_class_bonuses: Dictionary[StringName, float] = _accumulated_class_bonuses.duplicate()
	var saved_longshot: bool = _longshot
	_base_stats = PLACEHOLDER_BASE_STATS.duplicate()
	_current_level = saved_level
	_reapply_persistent_level_growth()
	reset_to_defaults()
	_current_level = saved_level
	_current_xp = saved_xp
	_accumulated_class_bonuses = saved_class_bonuses
	_longshot = saved_longshot
	refresh_model_gear()
	# HP was just re-derived; the SCOUT-phase broadcast can land before this runs
	# (it fires on mission_phase_changed, this on mission_launched), which showed a
	# gear-only Max HP in the HUD -- announce the real value now too.
	_broadcast_health()
	_broadcast_xp()
	GEventBus.hero_stance_changed.emit(_longshot, get_basic_attack_reach(), false)


