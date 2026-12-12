class_name TrapResource
extends Resource

## Path traps (2026-12-13): one kind of trap the player can lay on a lane
## (PATH) cell between waves. Data only; PathTraps owns placement and firing.
## Shipped kinds live in assets/data/traps/ and are listed by PathTraps.TRAP_PATHS.
##
## Usage:
## [codeblock]
## var spikes: TrapResource = load("res://assets/data/traps/spike_trap.tres")
## var damage: int = spikes.damage_for_wave(4)
## [/codeblock]

## Stable id (also the build tile's name suffix), e.g. &"spike_trap".
@export var trap_id: StringName = &""
@export var display_name: String = ""
## What a trigger does: "spikes" deals damage to every ground monster in reach.
@export_enum("spikes") var effect: String = "spikes"
## Gold paid when the trap is laid.
@export var cost: int = 15
## Damage per trigger at wave 1 (spikes).
@export var damage: float = 30.0
## Extra damage share per wave after the first, so the trap keeps pace with
## monster HP growth (wave 5 at 0.12 -> x1.48).
@export var damage_wave_growth: float = 0.12
## Seconds after a trigger before the trap can fire again.
@export var rearm_seconds: float = 1.5
## Triggers before the trap breaks and leaves the lane.
@export var charges: int = 15
## A ground monster this close to the trap's centre (in cells) sets it off.
@export var trigger_radius_cells: float = 0.4
## Every ground monster this close to the centre (in cells) is hit.
@export var hit_radius_cells: float = 0.6


## Damage one trigger deals during wave `wave_number` (1-based).
## Example: damage 30, growth 0.12 -> damage_for_wave(1) == 30, (6) == 48
func damage_for_wave(wave_number: int) -> int:
	return roundi(damage * (1.0 + damage_wave_growth * float(maxi(wave_number, 1) - 1)))


## One-line build-tile tooltip, e.g. "Spike Trap — 15g — 30 dmg, 15 charges".
func summary() -> String:
	return "%s — %dg — %d dmg per trigger, %d charges (lane only)" % [display_name, cost, roundi(damage), charges]
