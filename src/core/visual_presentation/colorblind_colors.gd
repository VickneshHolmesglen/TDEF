class_name ColorblindColors
extends RefCounted

## The colour-blind mode's colours (Settings -> Colour-blind Mode in the main menu, saved
## in display_settings.cfg): one palette for protanopia, deuteranopia and tritanopia,
## swapped in for the marks whose colour carries meaning. Every group below was searched
## for the largest gap between its closest pair under simulation of all three types;
## colorblind_colors_test.gd guards that gap. Off, every mark keeps its own colour.
##
## Example: ColorblindColors.of(ColorblindColors.MARKS, &"valid", GHOST_VALID_COLOR)

const SETTING_KEY: String = "accessibility/colorblind_mode"

## Icons over a monster's head (MonsterInstance.STATUS_COLORS).
const STATUS: Dictionary[StringName, Color] = {
	&"burn": Color(1.0, 0.55, 0.0),
	&"poison": Color(0.22, 0.78, 0.52),
	&"bleed": Color(0.93, 0.0, 0.51),
	&"slow": Color(0.4, 0.33, 0.99),
	&"stun": Color(1.0, 0.85, 0.2),
	&"shred": Color(0.57, 0.48, 0.79),
	&"haste": Color(0.79, 0.6, 1.0),
	&"guard": Color(0.67, 0.82, 0.86),
	&"chill": Color(0.83, 1.0, 1.0),
	&"taunt": Color(0.63, 0.4, 0.0),
}
## Damage numbers by type (DamageNumberPop.TYPE_COLORS).
const NUMBERS: Dictionary[StringName, Color] = {
	&"fire": Color(0.88, 0.56, 0.0),
	&"ice": Color(0.44, 0.77, 0.86),
	&"frost": Color(0.44, 0.77, 0.86),
	&"poison": Color(0.0, 0.48, 0.61),
	&"lightning": Color(1.0, 0.81, 0.27),
	&"arcane": Color(0.68, 0.4, 1.0),
	&"bleed": Color(0.79, 0.03, 0.25),
}
## Circles of a built tower (TowerReachOverlay.COLORS).
const REACH: Dictionary[StringName, Color] = {
	&"attack": Color(1.0, 0.95, 0.82),
	&"aura": Color(0.5, 0.68, 1.0),
	&"effect": Color(0.92, 0.6, 0.0),
	&"detection": Color(0.41, 0.23, 0.89),
	&"blind": Color(0.67, 0.24, 0.02),
}
## Placing a tower, health bars and attack warnings on the ground.
const MARKS: Dictionary[StringName, Color] = {
	&"valid": Color(0.1, 0.45, 1.0),
	&"invalid": Color(0.85, 0.3, 0.0),
	&"aura": Color(0.4, 0.85, 1.0),
	&"link": Color(1.0, 0.78, 0.0),
	&"hp_full": Color(0.05, 0.4, 1.0),
	&"hp_hurt": Color(1.0, 0.91, 0.35),
	&"hp_low": Color(0.82, 0.15, 0.0),
	&"danger": Color(0.75, 0.1, 0.9),  # violet: red and orange sink into grass and road
	&"danger_hot": Color(1.0, 0.6, 1.0),
	&"heal": Color(0.4, 0.85, 1.0),
}


## True when the player (or a test) has switched the mode on.
static func enabled() -> bool:
	return bool(ProjectSettings.get_setting(SETTING_KEY, false))


## Example: ColorblindColors.set_enabled(true)
static func set_enabled(on: bool) -> void:
	ProjectSettings.set_setting(SETTING_KEY, on)


## `normal`, or with the mode on the palette's colour for `key` at `normal`'s alpha.
static func of(palette: Dictionary[StringName, Color], key: StringName, normal: Color) -> Color:
	return Color(palette[key], normal.a) if enabled() and palette.has(key) else normal
