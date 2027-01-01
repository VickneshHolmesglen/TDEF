class_name ControlsGrid
extends GridContainer

## The pause menu's list of mission controls: what it does, keyboard/mouse, gamepad.
## Keys come from the InputMap, so the list follows the real bindings. The tutorial cards
## (CoachCard) name keys through the same functions.

## Text key -> the actions it covers.
const ROWS: Dictionary[String, Array] = {
	"CONTROLS_MOVE": [&"move_up", &"move_left", &"move_down", &"move_right"],
	"CONTROLS_ROLL": [&"dodge"],
	"CONTROLS_SPRINT": [&"sprint"],
	"CONTROLS_STANCE": [&"switch_stance"],
	"CONTROLS_TAUNT": [&"taunt"],
	"CONTROLS_SKILLS": [&"skill_1", &"skill_2", &"skill_3", &"skill_4"],
	"CONTROLS_ULTIMATE": [&"ultimate"],
	"CONTROLS_BOMB": [&"throw_bomb"],
	"CONTROLS_REPAIR": [&"repair"],
	"CONTROLS_LANE": [&"switch_lane"],
	"CONTROLS_EMOTE": [&"emote"],
	"CONTROLS_SPEED": [&"game_speed_cycle"],
	"CONTROLS_BUILD": [&"build"],
	"CONTROLS_BUILD_KEYS": PlanningCluster.BUILD_ACTIONS,
	"CONTROLS_OVERCHARGE": [&"build"],
	"CONTROLS_START_WAVE": [&"start_wave"],
	"CONTROLS_HOLD": [&"hold_countdown"],
	"CONTROLS_AUTO_WAVES": [&"auto_waves"],
	"CONTROLS_DARE": [&"take_dare"],
	"CONTROLS_UNDO": [&"undo_placement"],
	"CONTROLS_PAUSE": [&"pause"],
}
const PAD_BUTTONS: Dictionary[int, String] = {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "View", JOY_BUTTON_START: "Menu", JOY_BUTTON_LEFT_STICK: "L3",
	JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
}
const PAD_AXES: Dictionary[int, String] = {JOY_AXIS_TRIGGER_LEFT: "LT", JOY_AXIS_TRIGGER_RIGHT: "RT"}
const FONT_SIZE: int = 16
const NONE: String = "-"


func _ready() -> void:
	columns = 3
	add_theme_constant_override("v_separation", 5)
	for heading: String in ["", "CONTROLS_KEYBOARD", "CONTROLS_GAMEPAD"]:
		_add_cell(tr(heading) if heading != "" else "", ShellChromeStyle.UI_ACCENT)
	for row: String in ROWS:
		_add_cell(tr(row), ShellChromeStyle.UI_PARCHMENT)
		_add_cell(keys_text(ROWS[row]), ShellChromeStyle.UI_PARCHMENT)
		_add_cell(pad_text(ROWS[row]), ShellChromeStyle.UI_PARCHMENT)


## The keyboard and mouse inputs of `actions`; of several actions only the first key each.
## More than four show as a range.
## Example: keys_text([&"dodge"]) -> "C / Right-click"; the build keys -> "F1 - F9"
static func keys_text(actions: Array) -> String:
	var names: PackedStringArray = []
	for action: StringName in actions:
		for event: InputEvent in InputMap.action_get_events(action):
			var key: InputEventKey = event as InputEventKey
			if key != null:
				var code: Key = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
				names.append(OS.get_keycode_string(code | key.get_modifiers_mask()))
				if actions.size() > 1:
					break
			elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
				names.append(TranslationServer.translate("CONTROLS_RIGHT_CLICK"))
			elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				names.append(TranslationServer.translate("CONTROLS_LEFT_CLICK"))
	if actions.size() > 4 and names.size() > 1:
		return "%s - %s" % [names[0], names[-1]]
	return " / ".join(names) if not names.is_empty() else NONE


## The gamepad inputs of `actions`, by their Xbox names.
## Example: pad_text([&"ultimate"]) -> "Y"
static func pad_text(actions: Array) -> String:
	var names: PackedStringArray = []
	for action: StringName in actions:
		for event: InputEvent in InputMap.action_get_events(action):
			var text: String = ""
			if event is InputEventJoypadButton:
				var index: int = (event as InputEventJoypadButton).button_index
				match index:
					JOY_BUTTON_DPAD_UP: text = TranslationServer.translate("CONTROLS_DPAD_UP")
					JOY_BUTTON_DPAD_DOWN: text = TranslationServer.translate("CONTROLS_DPAD_DOWN")
					JOY_BUTTON_DPAD_LEFT: text = TranslationServer.translate("CONTROLS_DPAD_LEFT")
					JOY_BUTTON_DPAD_RIGHT: text = TranslationServer.translate("CONTROLS_DPAD_RIGHT")
					_: text = PAD_BUTTONS.get(index, str(index))
			elif event is InputEventJoypadMotion:
				text = PAD_AXES.get((event as InputEventJoypadMotion).axis, TranslationServer.translate("CONTROLS_LEFT_STICK"))
			if text != "" and not names.has(text):
				names.append(text)
	return " / ".join(names) if not names.is_empty() else NONE


func _add_cell(text: String, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_color", color)
	add_child(label)
