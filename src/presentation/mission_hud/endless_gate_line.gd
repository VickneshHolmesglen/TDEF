class_name EndlessGateLine
extends VBoxContainer

## Mission panel lines for Endless mode (design/quick-specs/endless-mode-2026-12-24.md):
## the gate's remaining strength as text and a bar that flashes when a monster
## gets through. In an escort mission (never both) the same lines show the
## caravan. Hidden in normal missions. Self-subscribing.
##
## Example: chrome.add_child(EndlessGateLine.new())

const STRONG_COLOR: Color = Color(0.55, 0.78, 0.95)
const WEAK_COLOR: Color = Color(1.0, 0.36, 0.26)
## At or below this share of its strength the gate reads as failing.
const WEAK_SHARE: float = 0.3
const FLASH_SECONDS: float = 0.5

var _label: Label
var _bar: ProgressBar
var _fill: StyleBoxTexture
var _flash: Tween = null
## What has to hold: the text of the line, with strength and full strength.
var _text_key: String = "HUD_ENDLESS_GATE"


func _ready() -> void:
	name = "EndlessGateLine"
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
	visible = false
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.endless_gate_changed.connect(_on_endless_gate_changed)
	GEventBus.caravan_strength_changed.connect(_on_caravan_strength_changed)


func _exit_tree() -> void:
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.endless_gate_changed.disconnect(_on_endless_gate_changed)
	GEventBus.caravan_strength_changed.disconnect(_on_caravan_strength_changed)


## True when the gate is close to breaking.
## Example: is_weak(7, 25) == true
static func is_weak(strength: int, max_strength: int) -> bool:
	return float(strength) <= float(max_strength) * WEAK_SHARE


## Test/live-check accessor.
func get_text() -> String:
	return _label.text


func _on_mission_launched(_mission_id: String, modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	var escort: bool = modifiers.has(EscortCaravan.MODIFIER_ID)
	visible = escort or modifiers.has(EndlessWaves.MODIFIER_ID)
	if visible:
		_text_key = "HUD_CARAVAN" if escort else "HUD_ENDLESS_GATE"
		var full: int = (load(EscortCaravan.NUMBERS_PATH) as EscortCaravanResource).strength if escort \
				else (load(EndlessTuning.PATH) as EndlessTuning).gate_strength
		_show_strength(full, full)


func _on_endless_gate_changed(strength: int, max_strength: int) -> void:
	_show_strength(strength, max_strength)
	if _flash != null and _flash.is_valid():
		_flash.kill()
	modulate = Color(2.0, 1.2, 1.2)
	_flash = create_tween()
	_flash.tween_property(self, "modulate", Color.WHITE, FLASH_SECONDS)


func _on_caravan_strength_changed(strength: int, max_strength: int, change: int) -> void:
	if change < 0:
		_on_endless_gate_changed(strength, max_strength)
	else:
		_show_strength(strength, max_strength)


func _show_strength(strength: int, max_strength: int) -> void:
	var color: Color = WEAK_COLOR if is_weak(strength, max_strength) else STRONG_COLOR
	_label.text = tr(_text_key) % [strength, max_strength]
	_label.add_theme_color_override("font_color", color)
	_fill.modulate_color = color
	_bar.max_value = max_strength
	_bar.value = strength
