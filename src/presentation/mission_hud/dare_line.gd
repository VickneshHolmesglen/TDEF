class_name DareLine
extends Label

## Status card line for the dare being fought (WaveDares): its name, and whether
## it can still be won. Hidden otherwise. Self-subscribing.
##
## Example: chrome.add_child(DareLine.new())


func _ready() -> void:
	name = "DareLine"
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_font_size_override("font_size", 12)
	visible = false
	GEventBus.wave_dare_changed.connect(_on_wave_dare_changed)


func _exit_tree() -> void:
	GEventBus.wave_dare_changed.disconnect(_on_wave_dare_changed)


func _on_wave_dare_changed(dare_id: StringName, state: WaveDares.State) -> void:
	visible = state == WaveDares.State.RUNNING or state == WaveDares.State.LOST
	if not visible:
		return
	var lost: bool = state == WaveDares.State.LOST
	text = "%s\n%s" % [tr("HUD_DARE_TITLE") % tr(RunTwists.name_key(dare_id)), tr("HUD_DARE_LOST" if lost else "HUD_DARE_RUNNING")]
	add_theme_color_override("font_color", ObjectiveLine.FAILED_COLOR if lost else WaveDares.color_of(dare_id))
