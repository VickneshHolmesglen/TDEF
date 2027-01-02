class_name SurgeLine
extends Label

## Hero panel line for the Arcane Surge modifier: how much harder the next skills
## hit and for how long. Hidden without a surge. Self-subscribing.
##
## Example: chrome.add_child(SurgeLine.new())

const COLOR: Color = Color(0.83, 0.66, 1.0)

var _left: float = 0.0
var _bonus: float = 0.0


func _ready() -> void:
	name = "SurgeLine"
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_font_size_override("font_size", 12)
	add_theme_color_override("font_color", COLOR)
	GEventBus.hero_surge_changed.connect(_on_surge_changed)
	_tick(0.0)


func _exit_tree() -> void:
	GEventBus.hero_surge_changed.disconnect(_on_surge_changed)


func _process(delta: float) -> void:
	_tick(delta)


func _tick(delta: float) -> void:
	_left = maxf(0.0, _left - delta)
	visible = _left > 0.0
	set_process(visible)
	if visible:
		text = tr(&"HUD_SURGE") % [roundi(_bonus * 100.0), ceili(_left)]


func _on_surge_changed(bonus: float, seconds: float) -> void:
	_bonus = bonus
	_left = seconds
	_tick(0.0)
