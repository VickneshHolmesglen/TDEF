class_name ObjectiveLine
extends Label

## Mission panel line for the bonus objective (mission-objectives spec
## 2026-12-26): what it asks for, how it stands, and whether it is met or lost.
## Hidden when the mission has none. Self-subscribing.
##
## Example: chrome.add_child(ObjectiveLine.new())

const OPEN_COLOR: Color = Color(0.93, 0.87, 0.72)
const RISK_COLOR: Color = Color(1.0, 0.72, 0.3)
const MET_COLOR: Color = Color(0.6, 0.92, 0.55)
const FAILED_COLOR: Color = Color(0.72, 0.55, 0.52)


func _ready() -> void:
	name = "ObjectiveLine"
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_font_size_override("font_size", 12)
	visible = false
	GEventBus.mission_objective_changed.connect(_on_mission_objective_changed)


func _exit_tree() -> void:
	GEventBus.mission_objective_changed.disconnect(_on_mission_objective_changed)


## The line's text. The state is always in words, never only in the colour.
## Example: line_text(&"few_towers", 3, 5, MissionObjectives.Status.OPEN)
static func line_text(kind: StringName, progress: int, target: int, status: MissionObjectives.Status) -> String:
	var asked: String = TranslationServer.translate("HUD_OBJECTIVE") % MissionObjectives.describe(kind, target)
	var state: String = ""
	match status:
		MissionObjectives.Status.MET:
			state = TranslationServer.translate("HUD_OBJECTIVE_MET")
		MissionObjectives.Status.FAILED:
			state = TranslationServer.translate("HUD_OBJECTIVE_FAILED")
		MissionObjectives.Status.AT_RISK:
			state = TranslationServer.translate("HUD_OBJECTIVE_OVER") % [progress, target]
		_:
			if kind == MissionObjectives.NO_TOWER_LOST:
				return asked
			if kind == MissionObjectives.HERO_HEALTHY:
				state = TranslationServer.translate("HUD_OBJECTIVE_LOWEST") % progress
			else:
				state = "%d/%d" % [progress, target]
	return "%s\n%s" % [asked, state]


func _on_mission_objective_changed(kind: StringName, progress: int, target: int, status: MissionObjectives.Status) -> void:
	visible = not kind.is_empty()
	if not visible:
		return
	text = line_text(kind, progress, target, status)
	var color: Color = OPEN_COLOR
	match status:
		MissionObjectives.Status.AT_RISK: color = RISK_COLOR
		MissionObjectives.Status.MET: color = MET_COLOR
		MissionObjectives.Status.FAILED: color = FAILED_COLOR
	add_theme_color_override("font_color", color)
