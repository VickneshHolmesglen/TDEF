class_name TowerMissionState
extends RefCounted

## Per-placed-tower runtime state. Created at placement, freed when tower is
## sold or destroyed. RefCounted — no queue_free() required.
##
## ADR-0008: never @export on a persistent node (freed automatically when
##   placed_towers dict removes the entry).
##
## Amendment 2026-07-19 (ADR-0008 implementation catch-up): `tower_data:
## TowerData` (a bare shared reference to the blueprint) replaced by 4
## independent `duplicate_deep()`'d component copies. `placement_cost` is
## copied by value (immutable identity data, no isolation concern) rather
## than duplicated as a 5th component — it never has a "damaged"-style
## mutable-mission-state concept per tower.md's schema.

var tower_id: int = -1
var placement_cost: int = 0  ## price actually paid (hill price included)
## Hill level of the tower's cells (spec 2026-11-07-3d-terrain §4.2); every
## range read adds TowerSystem.terrain_range_bonus(terrain_level).
var terrain_level: int = 0
var foundation: FoundationComponent = null
var weapon: WeaponComponent = null
var focus: FocusComponent = null
var power: PowerComponent = null
## Shaft/Top (new 2026-09-01) — unlike TowerBlueprintData's own nullable
## fields, these are never null once TowerSystem.place_tower() finishes
## constructing this state: a blueprint with shaft/top == null gets a fresh
## inert ShaftComponent.new()/TopComponent.new() substituted at that point
## (see place_tower()'s own comment), so every consumer downstream of
## placement can assume non-null here.
##
## Defaulted to inert components (2026-10-04 smoke check) rather than null so a
## state built directly (tests, any future restore path) can never crash
## _try_attack()'s unguarded state.top.bonus_type read; place_tower() still
## overwrites both with the blueprint's own duplicated components.
var shaft: ShaftComponent = ShaftComponent.new()
var top: TopComponent = TopComponent.new()
var grid_position: Vector2i = Vector2i.ZERO
## Free placement (2026-11-04): centre of the tower's square in world units.
## grid_position is that square's logical (rounded) top-left cell.
var world_position: Vector2 = Vector2.ZERO
var current_hp: float = 0.0
var max_hp: float = 0.0
## The normal cadence counts idle ticks for performance stats. A ready shot
## can acquire between those ticks without recording another miss.
var acquisition_retry: float = -1.0
var attack_timer_remaining: float = 0.0 # Seconds until next attack (0 = fire immediately)
var damaged: bool = false

## SCATTER targeting mode (tower.md Rule 15) -- deterministic round-robin
## state, reset to these defaults at placement AND on wave_started. Only
## meaningful when focus.targeting_mode == "SCATTER"; unused otherwise.
var scatter_index: int = 0
var last_scatter_target_id: int = -1

## The blueprint's own Focus.targeting_mode at placement. focus.targeting_mode
## may change when the player picks another mode; this keeps the original in
## the tower's cycle (TowerSystem.targeting_modes_for).
var native_targeting_mode: String = ""
## Upgrade branch picked this mission (TowerSpecialization path id), &"" =
## none yet. Set once by TowerSystem.specialize_tower().
var specialization: StringName = &""

## Support/AURA buff state (TD-tower-008 fix) -- refreshed (overwritten, not
## stacked) whenever a Support tower's aura pulse reaches this tower, decayed
## by TowerSystem._tick_combat() each frame. 0.0 = no active buff. See
## TowerSystem.AURA_BUFF_DURATION's own doc comment for why this needs a
## decay timer at all rather than a simple "reapply forever" flag.
var damage_buff_fraction: float = 0.0
var damage_buff_remaining: float = 0.0
## Support aura variety (2026-12-12): War Drum haste (attack speed fraction)
## and Seer's Lantern range (whole cells), each with its own decay timer like
## the damage buff. Several Support towers of one kind keep the strongest.
var haste_buff_fraction: float = 0.0
var haste_buff_remaining: float = 0.0
var range_buff_cells: int = 0
var range_buff_remaining: float = 0.0
## Hero skills (2026-12-23): fire rate and damage bonus from Rally, Warlord's
## Banner and the like. Kept apart from the aura buffs above, whose pulses would
## otherwise renew a stronger skill buff forever. Cleared at wave end.
var rally_haste: float = 0.0
var rally_damage: float = 0.0
var rally_haste_remaining: float = 0.0
var rally_damage_remaining: float = 0.0
## Frost Totem (war-totems spec 2027-01-03): share of its attack speed lost, and the
## seconds left since the totem's last pulse.
var chill_slow: float = 0.0
var chill_remaining: float = 0.0
## Captives (2027-01-03): what the villager manning this tower adds, by trade: share of
## attack speed, share of damage (the smith) or cells of range (the elder). Lasts as long
## as the tower stands.
var crew_haste: float = 0.0
var crew_damage: float = 0.0
var crew_range_cells: int = 0
## Saboteurs (2026-12-07): seconds left jammed. A jammed tower doesn't attack
## and its attack timer holds; cleared at wave end.
var sabotaged_remaining: float = 0.0
## Overcharge (2026-12-12): seconds left at double fire rate, and seconds
## until the player may overcharge this tower again. Both clear at wave end.
var overcharge_remaining: float = 0.0
var overcharge_cooldown: float = 0.0

## tower.md Rule 23 (TowerWaveSummary) -- per-wave engagement counters,
## accumulated during WAVE_ACTIVE by TowerSystem._try_attack()/
## _apply_splash_damage(), reset to these defaults on wave_started (mirroring
## scatter_index/last_scatter_target_id's own identical reset above), read
## and emitted once per tower on wave_completed, per active tower.
var shots_fired: int = 0
var damage_dealt: float = 0.0
## Tower veterancy (design/quick-specs/tower-veterancy-2026-11-04.md):
## kills credited this mission and the rank they earned (0-3). Mission
## runtime only, never saved; a sold tower's rank is gone.
var kills: int = 0
var rank: int = 0
var idle_ticks: int = 0
## Fallen monsters that stay with this tower (WeaponComponent.spirit_cap) until
## the wave ends.
var spirits: int = 0
## Eggs in this tower's nest (WeaponComponent.clutch_size), -1 before the first
## look; the share of the next one that is laid, and seconds until another hatches.
var eggs: int = -1
var egg_progress: float = 0.0
var hatch_wait: float = 0.0
## The wall this tower holds up (WeaponComponent.wall_seconds), or null, and the
## seconds until it can raise the next one.
var wall: RoadWall = null
var wall_rest: float = 0.0
## Ember moths this tower has hatched (WeaponComponent.moth_count).
var moths_hatched: int = 0
## Support/AURA only -- number of tower_aura_pulse emissions this wave.
## Always 0 for non-Support archetypes (this tower's weapon never takes the
## AURA branch in _try_attack(), so this field is simply never incremented).
var aura_applications_this_wave: int = 0
## SCATTER Focus only -- entity_id -> hit_count for every target that
## received at least one confirmed shot this wave. Empty for non-SCATTER
## towers (never written to).
var scatter_target_cycle: Dictionary = {}  ## Dictionary[int, int]


## Buff time keeps advancing during sabotage. Only firing is suspended.
func tick_modifiers(delta: float) -> bool:
	if damage_buff_remaining > 0.0:
		damage_buff_remaining -= delta
		if damage_buff_remaining <= 0.0:
			damage_buff_remaining = 0.0
			damage_buff_fraction = 0.0
	if haste_buff_remaining > 0.0:
		haste_buff_remaining -= delta
		if haste_buff_remaining <= 0.0:
			haste_buff_remaining = 0.0
			haste_buff_fraction = 0.0
	if range_buff_remaining > 0.0:
		range_buff_remaining -= delta
		if range_buff_remaining <= 0.0:
			range_buff_remaining = 0.0
			range_buff_cells = 0
	rally_haste_remaining = maxf(0.0, rally_haste_remaining - delta)
	rally_damage_remaining = maxf(0.0, rally_damage_remaining - delta)
	chill_remaining = maxf(0.0, chill_remaining - delta)
	# Overcharge runs out on time even while the tower is jammed.
	if overcharge_cooldown > 0.0:
		overcharge_cooldown = maxf(0.0, overcharge_cooldown - delta)
	if overcharge_remaining > 0.0:
		overcharge_remaining = maxf(0.0, overcharge_remaining - delta)
	if sabotaged_remaining > 0.0:
		sabotaged_remaining = maxf(0.0, sabotaged_remaining - delta)
		return false
	return true
