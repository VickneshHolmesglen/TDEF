class_name StanceLine
extends Label

## Hero panel line naming the combat stance and the key that switches it
## (GDD hero.md Rule 6b). Self-subscribing.
##
## Example: chrome.add_child(StanceLine.new())

const CLOSE_COLOR: Color = Color(1.0, 0.8, 0.5)
const LONGSHOT_COLOR: Color = Color(0.62, 0.9, 1.0)


func _ready() -> void:
	name = "StanceLine"
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_font_size_override("font_size", 12)
	GEventBus.hero_stance_changed.connect(_on_hero_stance_changed)
	_show_stance(false)


func _exit_tree() -> void:
	GEventBus.hero_stance_changed.disconnect(_on_hero_stance_changed)


func _show_stance(longshot: bool) -> void:
	text = tr(&"HUD_STANCE_LONGSHOT" if longshot else &"HUD_STANCE_CLOSE")
	add_theme_color_override("font_color", LONGSHOT_COLOR if longshot else CLOSE_COLOR)


func _on_hero_stance_changed(longshot: bool, _reach: float, _switched: bool) -> void:
	_show_stance(longshot)
