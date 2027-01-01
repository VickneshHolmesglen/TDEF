class_name TownTimeResource
extends Resource

## One time of day in the Sanctuary town (town-time spec 2026-12-28): the light it
## throws and what comes out with it. Data only; TownDaylight shows it.

@export var id: StringName = &""
## strings.csv key of its name ("Evening").
@export var name_key: String = ""

@export_group("Light")
@export var sun_color: Color = Color.WHITE
@export var sun_energy: float = 1.0
@export var sun_rotation_deg: Vector3 = Vector3(-52.0, -38.0, 0.0)
@export var ambient_color: Color = Color(0.5, 0.56, 0.68)
@export var ambient_energy: float = 0.5
@export var exposure: float = 0.88
@export var saturation: float = 0.88
## Sunbeams over the town, in Hd2dSceneryProfile.light_beams units.
@export var beams: float = 0.5
## What metal roofs and glass mirror.
@export var sky_color: Color = Color(0.72, 0.82, 0.95)

@export_group("Town")
## Street lamps and door lights, 0 (out) to 1.
@export_range(0.0, 1.0) var lamps: float = 0.0
## Brightness of windows, fires and crystals (glow_energy of town_building.gdshader).
@export var window_glow: float = 0.72
@export_range(0.0, 1.0) var mist: float = 0.0
@export_range(0.0, 1.0) var fireflies: float = 0.0
## Share of the townsfolk out on the streets.
@export_range(0.0, 1.0) var folk_out: float = 1.0
## Wash over everybody out there: their paint has its own light and ignores the sun.
## Alpha 0 = none; a lamp close by takes most of it away.
@export var folk_tint: Color = Color(0.0, 0.0, 0.0, 0.0)

@export_group("Sound")
## Looping background sound of this time (tools/audio/synth_town_ambience.py).
@export var ambience: AudioStreamOggVorbis
## False = only the buildings with `works_at_night` are heard at work.
@export var workshops_open: bool = true


## The light `weight` (0..1) of the way from `from` to `to`; id, name, folk and sound are `to`'s.
static func blend(from: TownTimeResource, to: TownTimeResource, weight: float) -> TownTimeResource:
	var mix := TownTimeResource.new()
	mix.id = to.id
	mix.name_key = to.name_key
	mix.folk_out = to.folk_out
	mix.ambience = to.ambience
	mix.workshops_open = to.workshops_open
	for property: StringName in [&"sun_color", &"sun_energy", &"sun_rotation_deg", &"ambient_color", &"ambient_energy",
			&"exposure", &"saturation", &"beams", &"sky_color", &"lamps", &"window_glow", &"mist", &"fireflies", &"folk_tint"]:
		mix.set(property, lerp(from.get(property), to.get(property), weight))
	return mix


## Load-time validation (registry convention: returns error strings).
func validate() -> Array[String]:
	var errors: Array[String] = []
	if id == &"" or name_key.is_empty():
		errors.append("id and name_key are required")
	if sun_rotation_deg.x >= 0.0:
		errors.append("%s: the sun must shine downward" % id)
	if folk_out <= 0.0:
		errors.append("%s: folk_out must be positive" % id)
	return errors
