class_name CompanionAbilityResource
extends Resource

## What one Menagerie species does when it follows the hero into a mission
## (GDD menagerie.md Rule 15). One file per species in assets/data/companions/.
## Every magnitude is at 100 happiness; see strength_for().

const DIR: String = "res://assets/data/companions/"

@export var species_id: StringName = &""
## Seconds between two uses, counted during waves only.
@export_range(1.0, 60.0) var cooldown_s: float = 8.0
## How near a monster must be for the companion to act, in cells.
@export_range(0.5, 10.0) var reach_cells: float = 4.0
## Cells around the strike point that are hit; 0 = only the target.
@export_range(0.0, 6.0) var radius_cells: float = 0.0
## True: runs at the target and strikes on arrival. False: acts from where it stands.
@export var darts: bool = false
## True: the strike is centred on the companion instead of on its target.
@export var around_self: bool = false
@export var flies: bool = false
@export var color: Color = Color.WHITE
@export_group("Effects at 100 happiness")
@export var damage: float = 0.0
## Added to `damage` per wave after the first, as a share.
@export_range(0.0, 1.0) var damage_growth_per_wave: float = 0.12
## Bosses shrug this off: the companion acts on its own, so its stun must not
## break a boss wind-up or Wrath for free.
@export var stun_s: float = 0.0
@export_range(0.0, 0.9) var slow: float = 0.0
@export var slow_s: float = 0.0
## Shares of the monster's max HP over the duration.
@export_range(0.0, 0.5) var burn_share: float = 0.0
@export var burn_s: float = 0.0
@export_range(0.0, 0.5) var bleed_share: float = 0.0
@export var bleed_s: float = 0.0
## Share of the hero's max HP.
@export_range(0.0, 1.0) var hero_heal_share: float = 0.0
## Attack-speed bonus for towers within radius_cells.
@export_range(0.0, 1.0) var tower_haste: float = 0.0
@export var tower_haste_s: float = 0.0


## The ability of `species`, or null when it has none.
## Example: CompanionAbilityResource.for_species(&"duskfang_fox")
static func for_species(species: StringName) -> CompanionAbilityResource:
	var path: String = DIR + String(species) + ".tres"
	return load(path) as CompanionAbilityResource if ResourceLoader.exists(path) else null


## Share of the full effect a creature at `happiness` (0-100) gives: 0.5 to 1.0.
## Example: strength_for(70.0) -> 0.85
static func strength_for(happiness: float) -> float:
	return lerpf(0.5, 1.0, clampf(happiness / 100.0, 0.0, 1.0))
