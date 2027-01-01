class_name ReduceMotion
extends RefCounted

## Single reduced-motion accessor (wind-up presentation spec §6). Backed by a project-setting
## key that defaults to false. The player's switch is Settings -> Reduce Motion in the main
## menu, which also saves it (main_menu.gd, display_settings.cfg).
##
## Honored by: every screen shake (ImpactFeedback skips it; its hit stop stays), the heavy-hit monster knockback (skipped), the low-HP vignette pulse (steady), the
## telegraph pulse (steady tint), and the death shockwave ring (skipped).
##
## Usage: if ReduceMotion.enabled(): return

const SETTING_KEY: String = "accessibility/reduce_motion"


## True when the player (or a test) has asked for reduced motion.
static func enabled() -> bool:
	return bool(ProjectSettings.get_setting(SETTING_KEY, false))


## Example: ReduceMotion.set_enabled(true)
static func set_enabled(on: bool) -> void:
	ProjectSettings.set_setting(SETTING_KEY, on)
