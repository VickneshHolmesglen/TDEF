class_name StrengthLine
extends VBoxContainer

## A mission panel line for something that has to hold: a text with its strength
## and a bar that flashes when it is struck, and beats with GateHeartbeat while
## it is close to breaking.
##
## Example:
##   line.show_strength(tr("HUD_ENDLESS_GATE") % [7, 25], 7, 25)
##   line.flash()

const STRONG_COLOR: Color = Color(0.55, 0.78, 0.95)
const WEAK_COLOR: Color = Color(1.0, 0.36, 0.26)
## At or below this share of its strength it reads as failing.
const WEAK_SHARE: float = 0.3
const FLASH_SECONDS: float = 0.5
const PULSE_SECONDS: float = 0.5
const PULSE_COLOR: Color = Color(1.9, 1.7, 1.7)
## How much taller the bar gets on a beat.
const PULSE_STRETCH: float = 1.6

var _label: Label
var _bar: ProgressBar
var _fill: StyleBoxTexture
var _flash: Tween = null
var _pulse: Tween = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 2)
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0, 8)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill = StyleBoxTexture.new()
	_fill.texture = load(ShellChromeStyle.SKIN_DIR + "bar_fill.png") as Texture2D
	_fill.set_texture_margin_all(4)
	_bar.add_theme_stylebox_override("fill", _fill)
	add_child(_bar)


func _enter_tree() -> void:
	GEventBus.gate_heartbeat.connect(_on_gate_heartbeat)


func _exit_tree() -> void:
	GEventBus.gate_heartbeat.disconnect(_on_gate_heartbeat)


## True when it is close to breaking.
## Example: is_weak(7, 25) == true
static func is_weak(strength: int, max_strength: int) -> bool:
	return float(strength) <= float(max_strength) * WEAK_SHARE


## Test/live-check accessor.
func get_text() -> String:
	return _label.text


func show_strength(text: String, strength: int, max_strength: int) -> void:
	var color: Color = Colourblind.pick(WEAK_COLOR, Colourblind.BAD) if is_weak(strength, max_strength) \
			else Colourblind.pick(STRONG_COLOR, Colourblind.GOOD)
	_label.text = text
	_label.add_theme_color_override("font_color", color)
	_fill.modulate_color = color
	_bar.max_value = max_strength
	_bar.value = strength


## Lights up for a moment: it was struck.
func flash() -> void:
	if _flash != null and _flash.is_valid():
		_flash.kill()
	modulate = Color(2.0, 1.2, 1.2)
	_flash = create_tween()
	_flash.tween_property(self, "modulate", Color.WHITE, FLASH_SECONDS)


## One beat of the bar, if it is this one that is failing. Reduce Motion keeps it still.
func _on_gate_heartbeat() -> void:
	if not is_weak(int(_bar.value), int(_bar.max_value)) or ReduceMotion.enabled():
		return
	if _pulse != null and _pulse.is_valid():
		_pulse.kill()
	_bar.pivot_offset = _bar.size / 2.0
	_bar.modulate = PULSE_COLOR
	_bar.scale.y = PULSE_STRETCH
	_pulse = create_tween().set_parallel().set_ignore_time_scale(true)
	_pulse.tween_property(_bar, "modulate", Color.WHITE, PULSE_SECONDS)
	_pulse.tween_property(_bar, "scale:y", 1.0, PULSE_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
