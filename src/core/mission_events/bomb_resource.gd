class_name BombResource
extends Resource

## Numbers of the hero's throwable bomb (2026-12-24, GDD hero.md Rule 26c).
## Read by HeroBombs from assets/data/mission_events/hero_bomb.tres.
##
## Example:
##   var bomb: BombResource = load(HeroBombs.BOMB_PATH)
##   var damage: int = bomb.damage_for_wave(4)

## Most bombs the hero can carry; a cache opened with a full belt adds none.
@export var capacity: int = 3
## Bombs in one supply cache.
@export var per_cache: int = 1
## Farthest throw from the hero (cells); aiming further lands here.
@export var range_cells: float = 5.0
## Seconds from the throw to the blast.
@export var flight_seconds: float = 0.55
## Every monster above ground within this many cells of the blast is hit.
@export var blast_radius_cells: float = 1.5
## Damage at wave 1.
@export var damage: float = 120.0
## Extra damage share per wave after the first (wave 5 at 0.12 -> x1.48).
@export var damage_wave_growth: float = 0.12
## Stun on every monster hit (halved on bosses, like every stun).
@export var stun_seconds: float = 0.8
## How far the blast throws monsters back along their lane (not bosses).
@export var knockback_cells: float = 0.5


## Damage a bomb deals during wave `wave_number` (1-based).
## Example: damage 120, growth 0.12 -> damage_for_wave(1) == 120, (6) == 192
func damage_for_wave(wave_number: int) -> int:
	return roundi(damage * (1.0 + damage_wave_growth * float(maxi(wave_number, 1) - 1)))
