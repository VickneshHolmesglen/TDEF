class_name MissionRating
extends Resource

## Star rating of a won mission (design/quick-specs/mission-stars-2026-12-26.md):
## how many stars a victory earns for how much got past the gate.
## Numbers are read from assets/data/mission_rating/mission_rating.tres.
##
## Example:
##   var rating: MissionRating = load(MissionRating.PATH)
##   rating.stars_for(0, false)  # 3: nothing got through

const PATH: String = "res://assets/data/mission_rating/mission_rating.tres"
const MAX_STARS: int = 3
## MonsterResource.tier of a boss.
const BOSS_TIER: int = 2

## Most leaked monsters that still earn two stars, as long as none was a boss.
@export var two_star_max_leaks: int = 5


## Stars for a victory with `leaks` monsters through the gate.
## Example: stars_for(5, false) == 2; stars_for(1, true) == 1 (a boss got in).
func stars_for(leaks: int, boss_leaked: bool) -> int:
	if boss_leaked:
		return 1
	if leaks <= 0:
		return MAX_STARS
	return 2 if leaks <= two_star_max_leaks else 1
