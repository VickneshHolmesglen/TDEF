class_name ControlsHintLine
extends Label

## Hero panel line saying where all keys are listed (pause menu, Controls). It steps
## aside during a wave, when the panel has more urgent things to say. Self-subscribing.
##
## Example: chrome.add_child(ControlsHintLine.new())

const COLOR: Color = Color(0.78, 0.74, 0.66)


func _ready() -> void:
	name = "ControlsHintLine"
	text = tr(&"HUD_CONTROLS_HINT")
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_font_size_override("font_size", 12)
	add_theme_color_override("font_color", COLOR)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)


func _exit_tree() -> void:
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)


func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	visible = new_phase != "WAVE_ACTIVE"
