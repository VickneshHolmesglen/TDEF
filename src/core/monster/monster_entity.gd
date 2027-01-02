class_name MonsterEntity
extends Area2D

## Runtime instance data for a single monster on the field.
##
## GDD source: design/gdd/monster.md — Group 1 (runtime entity fields, Rule 5)
## ADR-0006: Area2D root. No _physics_process — all per-entity logic runs in
##   MonsterManager._physics_process (4-pass centralized architecture).
##
## lifecycle_state transitions:
##   SPAWNING → ACTIVE (path received)
##   ACTIVE   → DEAD    (current_hp <= 0)
##   ACTIVE   → BREACHED (path exhausted with hp > 0)

enum State { SPAWNING, ACTIVE, DEAD, BREACHED }

## The authoritative definition for this entity's type (immutable after spawn).
var resource: MonsterResource = null

## Monotonically incrementing ID, never recycled within a mission.
var entity_id: int = -1

## Current HP — starts at scaled_hp; decremented by damage pass.
var current_hp: float = 0.0

## Immutable after spawn. Calculated by MonsterManager at spawn time (make_captor included).
var scaled_hp: float = 0.0

## Immutable after spawn (cells/sec). Calculated by MonsterManager at spawn time.
var scaled_speed: float = 0.0

## Ordered path cells from spawn toward GOAL. Populated at ACTIVE transition.
var current_path: Array[Vector2i] = []:
	set(value):
		current_path = value
		route_tail_distances.clear()

## World distance from each waypoint to the goal. Shared by all targeting
## queries for this entity until a replacement path invalidates it.
var route_tail_distances: PackedFloat64Array = PackedFloat64Array()

## Index of the next target cell within current_path.
var path_step_index: int = 0

## Free-flow movement (ADR-0006 amendment 2026-11-04): the unsmoothed route
## position. It walks cell centre to cell centre exactly as Pass 3 always did,
## and drives path_step_index / monster_cell_entered. global_position is derived
## from it every frame (rounded corners + lane offset) and is what everything
## else reads. Write this, not global_position, to move a monster along its route.
var path_anchor: Vector2 = Vector2.ZERO

## Where the route starts (the spawn cell's world position; current_path does
## not include it). Used as the point before current_path[0] when rounding a
## turn at the first route cell. Split children inherit their parent's.
var route_origin: Vector2 = Vector2.ZERO

## Signed sideways offset from the route centre line, as a fraction of
## MonsterManager.lane_spread_cells (-1..1). Fixed at spawn; 0 for bosses.
var lane_offset: float = 0.0

var lifecycle_state: int = State.SPAWNING

## Ownership of the most recent effective HP loss, updated as a pair.
var last_hit_source: StringName = &"tower"
## Non-tower and unowned hits clear any previous tower attribution.
var last_hit_tower_id: int = -1

## Elite affix (design/quick-specs/elite-affixes-2026-11-04.md): one of
## MonsterManager.ELITE_AFFIXES rolled at spawn for ELITE tier, else &"".
var affix: StringName = &""
## Captains (2026-12-23): name key of a named mini-boss (&"" = not one), and
## the affix its second wind added (&"" until then).
var captain_name_key: StringName = &""
var second_affix: StringName = &""
## Shielded affix: ward HP left; direct hits drain it before current_hp
## (DoTs go straight through). 0 = no ward.
var shield_hp: float = 0.0

## Forwarded from MonsterSpawnRequest into MonsterDiedEvent for Resource Economy.
var spawn_wave_reward_scalar: float = 1.0

## The wave this entity was spawned on (forwarded in boss_died and monster_died).
var wave_index: int = -1

## Art & Animation Pipeline Upgrade, vertical slice (2026-08-17): cached
## reference to this entity's presentation-layer child (set by
## MonsterManager._spawn_entity() right after instantiation) so
## _pass1_damage() can trigger play_hit_flash() without a string-based
## get_node() lookup. Null-safe — an entity with no visible sprite (art
## missing for its monster_id) is still a fully correct simulation entity,
## per MonsterInstance's own "non-fatal to spawning" doc comment.
var monster_instance: MonsterInstance = null

# ---- BOSS-only runtime fields (safe to leave at defaults for STANDARD/ELITE) ----

## Frames remaining before next tower scan. Initialized to 0 so BOSS scans on its first frame.
var boss_scan_frames_remaining: int = 0

## Seconds left in the wind-up of a blow at a tower, before
## boss_tower_attack_attempted emits (0 = none). Was a 4-frame count until
## 2026-12-23 (boss attack warnings).
var boss_attack_prepare_remaining: float = 0.0

## Seconds until the BOSS can start another attack sequence. Starts at 0 (can attack immediately).
var boss_attack_cooldown_remaining: float = 0.0

## tower_id locked in when the prepare phase starts. -1 = no locked target.
var boss_locked_target_id: int = -1

## Boss phase (1 or 2). MonsterManager moves a BOSS to 2 once, the first time its
## HP drops to MonsterResource.phase2_hp_fraction.
var boss_phase: int = 1

## Boss Wrath (2026-12-23): whether this boss already used its one Wrath, the
## seconds until the slam lands (0 = none in flight), and the HP at which the
## player has dealt enough damage to break it.
var wrath_used: bool = false
var wrath_remaining: float = 0.0
var wrath_break_hp: float = 0.0

## Seconds remaining in an in-flight Hero-targeted wind-up (hero-damage spec §4.2).
## 0 = no Hero wind-up. A monster has at most one wind-up in flight (tower or Hero);
## boss_locked_target_id holds MonsterManager.HERO_TARGET_ID while this is > 0.
var hero_windup_remaining: float = 0.0

## Independent in-flight burn/poison DoT instances (design/gdd/damage-status.md
## Rule I.3 amendment; ADR-0006 5th pass). Stacks, does not refresh — see
## ActiveStatusEffect's own doc comment for why.
var active_status_effects: Array[ActiveStatusEffect] = []

## Independent in-flight slow instances (design/gdd/damage-status.md Formula D6,
## amended 2026-08-13). Combines multiplicatively, does not refresh — see
## ActiveSlowEffect's own doc comment for why. Read by Monster System's movement
## pass to compute effective speed; never mutates scaled_speed itself.
var active_slow_effects: Array[ActiveSlowEffect] = []

## Skill secondary effects spec (2026-10-07). Seconds left stunned: no movement,
## and attack scans/wind-ups are frozen until it reaches 0.
var stun_remaining: float = 0.0
## Barricade (2026-12-14): seconds left held up at a lane barricade. Stops
## movement only (attacks, scans and wind-ups carry on, unlike a stun); the
## barricade refreshes it every frame a monster presses against it.
var blocked_remaining: float = 0.0
## Hero's Taunt (2026-12-24, GDD hero.md Rule 26e): seconds left going for the
## Hero instead of towers (MonsterManager.taunt_around).
var taunt_remaining: float = 0.0
## Armor shred as vulnerability: while vulnerability_remaining > 0, every hit
## and DoT tick on this monster is multiplied by (1 + vulnerability_bonus).
var vulnerability_remaining: float = 0.0
var vulnerability_bonus: float = 0.0
## Status pips (2026-11-03): last bitmask pushed to MonsterInstance.set_statuses()
## (bit i = MonsterInstance.STATUS_ORDER[i]); compared each frame so the
## pip list is only rebuilt when a status starts or ends.
var status_bits: int = 0

## Archetype behaviours (2026-11-02). Seconds until a healer's next heal pulse.
var heal_cooldown_remaining: float = 0.0
## True while a stealthed monster is hidden from towers (Hero not within its
## reveal radius). TowerSystem applies the same rule for targeting; this copy
## only drives the sprite fade.
var stealth_hidden: bool = false
## Dash (2026-11-04): seconds until the next burst, and seconds left in the
## current one (> 0 while dashing).
var dash_cooldown_remaining: float = 0.0
var dash_remaining: float = 0.0
## Charger (2026-12-16): seconds left in the wind-up before the next burst
## (> 0 while planted and telegraphing).
var windup_remaining: float = 0.0
## Burrow (2026-12-07): seconds until the next dig, seconds left underground,
## and whether it is underground now (untargetable, direct hits miss).
var burrow_cooldown_remaining: float = 0.0
var burrow_remaining: float = 0.0
var burrowed: bool = false
## Mire Maw (boss-blueprints spec 2026-12-27): seconds until it is back on the
## road (it is `burrowed`, so out of reach, meanwhile), who holds it and how many
## cells back it comes out.
var swallowed_remaining: float = 0.0
var swallowed_by: int = -1
var spit_cells: float = 0.0
## Duskbinder (boss-blueprints spec 2026-12-27): the bond its shadow is in, or null.
var bond: ShadowBond = null
## Warden's Wall (boss-blueprints spec 2026-12-27): seconds walls have held it so far.
var walled_seconds: float = 0.0
## Ambush burrowers (2026-12-19): seconds of tremor left before it surfaces
## mid-lane (> 0 while it waits underground, held in place).
var ambush_surface_remaining: float = 0.0
## Sabotage (2026-12-07): seconds until the next jinx bomb.
var sabotage_cooldown_remaining: float = 0.0
## Siege (2026-12-18): seconds until the next tower slam.
var siege_cooldown_remaining: float = 0.0
## Siege wind-up (2026-12-23): seconds until the slam lands on siege_target_id
## (0 / -1 = no slam in flight).
var siege_windup_remaining: float = 0.0
var siege_target_id: int = -1
## Shield-bearer guard (2026-12-07): share of tower damage blocked this frame
## (0 = unguarded). Recomputed every frame by MonsterManager._pass2d_shield_guard.
var guard_reduction: float = 0.0
## Shield-bearer guard visuals (2026-12-09): the bearer whose guard this
## monster takes (null = unguarded), and, on a bearer, how many monsters it
## guards this frame. Both recomputed with guard_reduction.
var guard_source: MonsterEntity = null
## Stone Totem (war-totems spec 2027-01-03): share of tower damage it turns away, and
## the seconds left since its last pulse. Joins guard_reduction; the larger one counts.
var stone_reduction: float = 0.0
var stone_remaining: float = 0.0
## Mire Totem (war-totems spec 2027-01-03): slimelets it leaves when it falls, the share
## of its health each has, and the seconds left since the totem's last pulse.
var mire_slimelets: int = 0
var mire_hp_share: float = 0.0
var mire_remaining: float = 0.0
var guarding_count: int = 0
## Haste from a drummer (2026-11-04): seconds left and the multiplier. A new
## pulse refreshes the timer and keeps the larger multiplier; hastes never stack.
var haste_remaining: float = 0.0
var haste_multiplier: float = 1.0
## Thief (2026-12-16): gold it grabbed at the gate and is carrying back to its
## spawn (0 = none), and whether it has turned round. Returned to the player
## when it dies; lost when it escapes.
var carried_gold: int = 0
var fleeing: bool = false
## Necromancer (2026-12-16): seconds until it next tries to raise the fallen.
var raise_cooldown_remaining: float = 0.0
## Flying carrier (2026-12-18): drops of cargo still on board, and seconds
## until the next one is ready.
var carry_drops_left: int = 0
var carry_cooldown_remaining: float = 0.0
## Curler (2026-12-20): recent damage in the leaky bucket, seconds left rolled
## up (> 0 while curled: held in place, hits reduced) and seconds before it
## can curl again.
var curl_recent_damage: float = 0.0
var curl_remaining: float = 0.0
var curl_cooldown_remaining: float = 0.0
## Shardback (2026-12-20): crystals on its back (each cuts later hits) and
## seconds until the next one sheds.
var shard_stacks: int = 0
var shard_decay_remaining: float = 0.0

## Warded (2026-12-21): hits the rune ward still swallows, and seconds
## without a hit until a broken ward re-forms.
var ward_remaining: int = 0
var ward_regrow_remaining: float = 0.0

## Blinker: seconds until the next blink attempt.
var blink_cooldown_remaining: float = 0.0

## Limits water conduction per monster across all attackers.
var conduction_cooldown: float = 0.0


## True for a named mini-boss (WaveSpawnEntry.captain_name_key).
func is_captain() -> bool:
	return captain_name_key != &""


## True when the monster carries `id` as its rolled affix or its second wind.
## Example: `entity.has_affix(&"regenerating")`
func has_affix(id: StringName) -> bool:
	return affix == id or second_affix == id


## True while its feet touch the ground or the river bed in plain sight: not
## flying, burrowed, hidden, dropping in or held in a tower's maw.
## Example: `if entity.has_feet_on_ground(): raise_dust()`
func has_feet_on_ground() -> bool:
	if resource.is_flying() or burrowed or stealth_hidden:
		return false
	return monster_instance == null or not (monster_instance.get_drop_lift() > 0.0 or monster_instance.is_in_maw())


## Width of its 3D body in px, 0 without one.
func get_body_width() -> float:
	var model: UnitModel3D = monster_instance.get_model_3d() if monster_instance != null else null
	return model.bounds().size.x if model != null else 0.0
