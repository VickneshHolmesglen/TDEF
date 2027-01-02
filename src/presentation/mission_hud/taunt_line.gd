class_name TauntLine
extends Label

## Hero panel line for the Taunt (GDD hero.md Rule 26e): its key while ready,
## then "Taunting!" and the seconds until the next one. Self-subscribing.
##
## Example: chrome.add_child(TauntLine.new())

const READY_COLOR: Color = Color(1.0, 0.62, 0.45)
const ACTIVE_COLOR: Color = Color(1.0, 0.42, 0.25)
const WAIT_COLOR: Color = Color(0.66, 0.62, 0.56)

## How long "no monsters near" stays up.
const REFUSED_SECONDS: float = 1.5

var _refused: float = 0.0
var _active: float = 0.0
var _cooldown: float = 0.0
## The whole seconds shown, so the text only changes once a second.
var _shown_seconds: int = -1


func _ready() -> void:
	name = "TauntLine"
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_font_size_override("font_size", 12)
	GEventBus.hero_taunted.connect(_on_hero_taunted)
	GEventBus.hero_taunt_out_of_reach.connect(_on_out_of_reach)
	GEventBus.mission_launched.connect(_on_mission_launched)
	_show_ready()


func _exit_tree() -> void:
	GEventBus.hero_taunted.disconnect(_on_hero_taunted)
	GEventBus.hero_taunt_out_of_reach.disconnect(_on_out_of_reach)
	GEventBus.mission_launched.disconnect(_on_mission_launched)


func _process(delta: float) -> void:
	_active = maxf(0.0, _active - delta)
	_cooldown = maxf(0.0, _cooldown - delta)
	_refused = maxf(0.0, _refused - delta)
	if _refused > 0.0:
		return
	if _cooldown <= 0.0:
		_show_ready()
	elif _active <= 0.0 and ceili(_cooldown) != _shown_seconds:
		_shown_seconds = ceili(_cooldown)
		_show_line(tr(&"HUD_TAUNT_WAIT") % _shown_seconds, WAIT_COLOR)


func _show_ready() -> void:
	set_process(false)
	_show_line(tr(&"HUD_TAUNT"), READY_COLOR)


func _show_line(line: String, color: Color) -> void:
	text = line
	add_theme_color_override("font_color", color)


## The line says why nothing happened, then offers the key again.
func _on_out_of_reach() -> void:
	_refused = REFUSED_SECONDS
	_show_line(tr(&"HUD_TAUNT_NO_ONE"), WAIT_COLOR)
	set_process(true)


func _on_hero_taunted(_world_position: Vector2, _radius: float, seconds: float, cooldown: float) -> void:
	_refused = 0.0
	_active = seconds
	_cooldown = cooldown
	_shown_seconds = -1
	_show_line(tr(&"HUD_TAUNTING"), ACTIVE_COLOR)
	set_process(true)


func _on_mission_launched(_mission_id: String, _modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	_cooldown = 0.0
	_refused = 0.0
	_show_ready()
