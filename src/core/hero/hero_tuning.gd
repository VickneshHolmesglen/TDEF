class_name HeroTuning
extends Resource
## Hero tuning knobs that used to be constants in hero.gd (2026-11-04): the
## per-stat caps and diminishing-curve constants applied after Formula 1
## (ADR-0010; Hero Combat & Stats Redesign 2026-09-18 Section 3.2), the
## collision radius and the auto-attack interval. Values live in
## res://assets/data/hero/hero_tuning.tres; the defaults below match it, so a
## Hero with no tuning resource still behaves the same.
##
## Usage:
##   var t := HeroTuning.load_default()
##   var capped := minf(raw_cdr, t.cdr_cap)

const DEFAULT_PATH: String = "res://assets/data/hero/hero_tuning.tres"

## Diminishing-curve hard cap for crit chance (also the cap after Luck is added).
@export_range(0.0, 1.0) var crit_chance_cap: float = 0.85
## Raw crit chance at which the curve reaches half the cap.
@export var crit_chance_scaling_constant: float = 0.5
## Hard cap on the crit multiplier BONUS (added to Hero.CRIT_MULTIPLIER_BASE).
@export var crit_multiplier_bonus_cap: float = 2.0
@export var crit_multiplier_scaling_constant: float = 1.0
@export_range(0.0, 1.0) var luck_cap: float = 0.35
@export var luck_scaling_constant: float = 0.5
## Flat caps.
@export_range(0.0, 1.0) var elemental_resist_cap: float = 0.75
@export_range(0.0, 1.0) var lifesteal_cap: float = 0.4
@export_range(0.0, 1.0) var cdr_cap: float = 0.75
## Hero hitbox radius in pixels (a quarter of a 64 px cell).
@export var collision_radius: float = 16.0
## Seconds between auto-attacks. CDR does not affect it (Rule 3).
@export var auto_attack_interval_s: float = 1.0
## Dodge roll (2026-12-23): how far a roll carries the hero, in cells.
@export var roll_distance_cells: float = 2.5
## Seconds a roll takes.
@export var roll_duration_s: float = 0.35
## Seconds from the start of a roll during which blows miss the hero.
@export var roll_invulnerable_s: float = 0.3
## Seconds from the start of a roll until the next one; dodging a blow resets it.
@export var roll_cooldown_s: float = 2.5
## Sprint (2026-12-24): walk speed multiplier while sprinting.
@export var sprint_speed_multiplier: float = 1.6
## Longest wait for the next basic attack after a sprint ends.
@export var sprint_attack_recovery_s: float = 0.25
## Seconds without sprinting after a blow lands on the sprinting hero.
@export var sprint_winded_s: float = 1.5
## Three-hit combo (2026-12-23): damage multiplier of the 1st, 2nd and 3rd blow.
@export var combo_damage_multipliers: Array[float] = [1.0, 1.0, 1.5]
## Wait after each blow, in shares of auto_attack_interval_s. They average 1,
## so the combo keeps the attack rate: two quick sweeps, a slam, a breather.
@export var combo_interval_shares: Array[float] = [0.75, 0.75, 1.5]
## Seconds without a blow after which the combo starts over.
@export var combo_hold_s: float = 2.0
## The 3rd blow's shockwave: reach around the target in cells, and the share
## of the blow's damage it deals to everything else standing there.
@export var combo_splash_radius_cells: float = 1.0
@export_range(0.0, 1.0) var combo_splash_share: float = 0.4
## Longshot stance (2026-12-24): basic attack reach and damage multipliers
## against the Close stance.
@export var longshot_reach_multiplier: float = 1.6
@export var longshot_damage_multiplier: float = 0.7
## The 3rd bolt flies on to the end of the reach: the share of its damage it
## deals to everything else on that line, and the line's half width in cells.
@export_range(0.0, 1.0) var longshot_pierce_share: float = 0.6
@export var longshot_pierce_half_width_cells: float = 0.45
## Shortest wait for the next basic attack after switching stance.
@export var stance_switch_s: float = 0.4
## Repairing towers (2026-12-24): seconds per hammer blow, the share of the
## tower's max HP each one restores, how near the hero must stand (WorldRange
## cells), and how long damage taken stops the work.
@export var repair_blow_s: float = 0.6
@export_range(0.0, 1.0) var repair_share_per_blow: float = 0.06
@export var repair_range_cells: float = 1.0
## Seconds each blow takes off a jam (saboteur or Wrath).
@export var repair_jam_cut_s: float = 0.8
@export var repair_interrupt_s: float = 1.0
## Taunt (2026-12-24): its reach in cells, how long monsters stay on the hero
## and the wait for the next one, counted from the start of the last. Ordinary
## monsters standing within taunt_jab_range_cells claw at the hero together
## every taunt_jab_interval_s for this share of max HP each, before armour, up
## to taunt_jab_max_attackers of them.
@export var taunt_radius_cells: float = 3.5
@export var taunt_duration_s: float = 4.0
@export var taunt_cooldown_s: float = 18.0
@export var taunt_jab_range_cells: float = 1.5
@export var taunt_jab_interval_s: float = 1.0
@export_range(0.0, 1.0) var taunt_jab_share: float = 0.015
@export var taunt_jab_max_attackers: int = 5
## Level-up (2026-12-23): share of max HP healed when the hero levels up in a fight.
@export_range(0.0, 1.0) var level_up_heal_share: float = 0.3

static var _default: HeroTuning = null


## The shared tuning from DEFAULT_PATH, loaded once. Falls back to the
## built-in defaults if the file is missing.
static func load_default() -> HeroTuning:
	if _default == null:
		_default = load(DEFAULT_PATH) as HeroTuning
		if _default == null:
			push_warning("HeroTuning: %s missing; using built-in defaults." % DEFAULT_PATH)
			_default = HeroTuning.new()
	return _default
