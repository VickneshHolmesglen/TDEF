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
## What a trigger does:
## - "spikes": damage to every ground monster in reach.
## - "tar": slows every ground monster in reach by slow_value for
##   effect_seconds (one refreshed slow per monster, never stacking), so a
##   short rearm makes it a slow zone while they wade through.
## - "snare": roots the ground monster nearest the centre for effect_seconds
##   (halved on bosses, like a stun) and deals damage to it.
## - "barricade" (2026-12-14): blocks the lane. Every ground monster that
##   reaches it is held there (movement only) while it stands; each
##   rearm_seconds the monsters pressed against it strike it, one charge per
##   monster (at most max_strikers). A boss smashes it at once. No damage.
@export_enum("spikes", "tar", "snare", "barricade") var effect: String = "spikes"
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
## Slow share for "tar" (0.45 -> monsters move at 55 %).
@export var slow_value: float = 0.0
## Seconds the tar slow lingers after a pulse, or the snare's root time.
@export var effect_seconds: float = 0.0
## Barricade: most charges one strike round can take, however many monsters
## are piled against it (only the front rank can reach the planks).
@export var max_strikers: int = 4


## Damage one trigger deals during wave `wave_number` (1-based).
## Example: damage 30, growth 0.12 -> damage_for_wave(1) == 30, (6) == 48
func damage_for_wave(wave_number: int) -> int:
	return roundi(damage * (1.0 + damage_wave_growth * float(maxi(wave_number, 1) - 1)))


## One-line build-tile tooltip, e.g. "Spike Trap — 15g — 30 dmg per trigger, 15 charges (lane only)".
func summary() -> String:
	match effect:
		"tar":
			return "%s — %dg — slows %d%% while monsters wade through (lane only)" % [display_name, cost, roundi(slow_value * 100.0)]
		"snare":
			return "%s — %dg — roots one monster %.1fs, %d charges (lane only)" % [display_name, cost, effect_seconds, charges]
		"barricade":
			return "%s — %dg — holds ground monsters until they break it, %d toughness (lane only)" % [display_name, cost, charges]
	return "%s — %dg — %d dmg per trigger, %d charges (lane only)" % [display_name, cost, roundi(damage), charges]


## Lines for the build panel's stats card, title first.
## Example: tar -> ["Tar Pit", "Cost: 20g   Lane cells only", "Slow: 45% while in the tar", ...]
func stat_lines() -> PackedStringArray:
	var lines := PackedStringArray([display_name, "Cost: %dg   Lane cells only" % cost])
	match effect:
		"tar":
			lines.append("Slow: %d%% while in the tar (+%.1fs after)" % [roundi(slow_value * 100.0), effect_seconds])
			lines.append("Lasts %d pulses of %.1fs while occupied" % [charges, rearm_seconds])
			lines.append("Slows every ground monster on it")
		"snare":
			lines.append("Root: %.1fs (half on bosses), %d damage (+%d%% per wave)" % [effect_seconds, roundi(damage), roundi(damage_wave_growth * 100.0)])
			lines.append("Rearms in %.1fs, %d charges" % [rearm_seconds, charges])
			lines.append("Catches the first ground monster")
		"barricade":
			lines.append("Toughness: %d (each monster at it strikes every %.1fs)" % [charges, rearm_seconds])
			lines.append("Holds ground monsters in a pile; bosses smash it")
			lines.append("Flyers pass over, burrowers tunnel under")
		_:
			lines.append("Damage: %d per trigger (+%d%% per wave)" % [roundi(damage), roundi(damage_wave_growth * 100.0)])
			lines.append("Rearms in %.1fs, %d charges" % [rearm_seconds, charges])
			lines.append("Hits ground monsters on it")
	return lines
