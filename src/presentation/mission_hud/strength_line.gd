class_name StrengthLine
extends VBoxContainer

## A mission panel line for something that has to hold: a text with its strength
## and a bar that flashes when it is struck.
##
## Example:
##   line.show_strength(tr("HUD_ENDLESS_GATE") % [7, 25], 7, 25)
##   line.flash()

const STRONG_COLOR: Color = Color(0.55, 0.78, 0.95)
const WEAK_COLOR: Color = Color(1.0, 0.36, 0.26)
## At or below this share of its strength it reads as failing.
const WEAK_SHARE: float = 0.3
const FLASH_SECONDS: float = 0.5

var _label: Label
var _bar: ProgressBar
var _fill: StyleBoxTexture
var _flash: Tween = null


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


## True when it is close to breaking.
## Example: is_weak(7, 25) == true
static func is_weak(strength: int, max_strength: int) -> bool:
	return float(strength) <= float(max_strength) * WEAK_SHARE


## Test/live-check accessor.
func get_text() -> String:
	return _label.text


func show_strength(text: String, strength: int, max_strength: int) -> void:
	var color: Color = WEAK_COLOR if is_weak(strength, max_strength) else STRONG_COLOR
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
