class_name Colourblind
extends RefCounted

## The colourblind colours switch (Settings in the main menu, saved in
## display_settings.cfg by main_menu.gd). One palette for red-, green- and
## blue-blind players: blue for good, pale yellow for careful, orange for bad.
## colourblind_test.gd checks every set below in a simulation of all three.
##
## Usage: bar_color = Colourblind.pick(HP_GREEN, Colourblind.GOOD)

const SETTING_KEY: String = "accessibility/colourblind_colours"
const GOOD: Color = Color(0.25, 0.6, 1.0)
const CAREFUL: Color = Color(1.0, 0.88, 0.45)
const BAD: Color = Color(0.9, 0.38, 0.05)
## Damage numbers and the matching monster status icons.
const DAMAGE: Dictionary[StringName, Color] = {
	&"fire": Color(1.0, 0.38, 0.04),
	&"burn": Color(1.0, 0.38, 0.04),
	&"ice": Color(0.38, 0.81, 1.0),
	&"frost": Color(0.38, 0.81, 1.0),
	&"poison": Color(0.0, 0.67, 0.5),
	&"lightning": Color(0.97, 0.85, 0.18),
	&"arcane": Color(0.65, 0.43, 0.94),
	&"bleed": Color(0.7, 0.1, 0.33),
}
## Tower circles, by TowerReachOverlay kind.
const REACH: Dictionary[StringName, Color] = {
	&"attack": Color(1.0, 1.0, 0.95),
	&"aura": Color(0.44, 0.7, 1.0),
	&"effect": Color(0.96, 0.63, 0.14),
	&"detection": Color(0.4, 0.2, 0.84),
	&"blind": Color(0.7, 0.2, 0.0),
}


static func enabled() -> bool:
	return bool(ProjectSettings.get_setting(SETTING_KEY, false))


## Example: Colourblind.set_enabled(true)
static func set_enabled(on: bool) -> void:
	ProjectSettings.set_setting(SETTING_KEY, on)


## `safe` while the switch is on, else `normal` with its own transparency kept.
static func pick(normal: Color, safe: Color) -> Color:
	return Color(safe, normal.a) if enabled() else normal
