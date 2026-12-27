class_name TownDayResource
extends Resource

## The Sanctuary town's day (town-time spec 2026-12-28): its times in order and where
## the street lamps stand. Every mission won moves the town on by one time.
##
## Example:
##   var day: TownDayResource = load(TownDayResource.PATH)
##   day.time_for(GAchievements.get_total(Achievements.WINS)).id   # &"evening" after the first win

const PATH: String = "res://assets/data/sanctuary_town/town_day.tres"

## The first one is what a new player sees.
@export var times: Array[TownTimeResource] = []
## Feet of the street lamps, in diorama px (SanctuaryBuildingResource.position's space).
@export var lamp_spots: Array[Vector2] = []


## The time of day after `wins` missions won.
func time_for(wins: int) -> TownTimeResource:
	return times[posmod(wins, times.size())]


## Load-time validation (registry convention: returns error strings).
func validate() -> Array[String]:
	var errors: Array[String] = []
	if times.is_empty():
		errors.append("times must not be empty")
	for time: TownTimeResource in times:
		errors.append_array(time.validate())
	return errors
