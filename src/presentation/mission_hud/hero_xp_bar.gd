class_name HeroXpBar
extends ProgressBar

## The hero's level and XP toward the next one, in the mission HUD's hero card
## (2026-12-23, GDD hero.md Rule 32a). Self-subscribing: driven only by
## GEventBus.hero_xp_progress_changed. A gain slides the fill; a level-up fills
## it to the end, flashes, then starts the next level from empty.

const FILL_COLOR: Color = Color(0.62, 0.42, 0.1)
const FLASH_COLOR: Color = Color(1.0, 0.86, 0.42)
const SLIDE_SECONDS: float = 0.35
const FLASH_SECONDS: float = 0.8

var _level: int = 0
var _fill: StyleBoxFlat = null
var _level_label: Label = null
var _xp_label: Label = null
var _slide: Tween = null
var _flash: Tween = null


func _ready() -> void:
	name = "HeroXpBar"
	show_percentage = false
	max_value = 1.0
	step = 0.0
	custom_minimum_size = Vector2(0, 18)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill = StyleBoxFlat.new()
	_fill.bg_color = FILL_COLOR
	_fill.set_corner_radius_all(2)
	add_theme_stylebox_override("fill", _fill)
	_level_label = _make_label(HORIZONTAL_ALIGNMENT_LEFT)
	_level_label.name = "LevelLabel"
	_xp_label = _make_label(HORIZONTAL_ALIGNMENT_RIGHT)
	_xp_label.name = "XpLabel"
	GEventBus.hero_xp_progress_changed.connect(_on_progress_changed)


func _exit_tree() -> void:
	if GEventBus.hero_xp_progress_changed.is_connected(_on_progress_changed):
		GEventBus.hero_xp_progress_changed.disconnect(_on_progress_changed)


func _make_label(alignment: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", ShellChromeStyle.UI_PARCHMENT)
	label.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.02))
	label.add_theme_constant_override("outline_size", 4)
	add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.offset_left = 6.0
	label.offset_right = -6.0
	return label


func _on_progress_changed(level: int, xp: int, xp_needed: int) -> void:
	var share: float = 1.0 if xp_needed <= 0 else clampf(float(xp) / float(xp_needed), 0.0, 1.0)
	_level_label.text = tr("HUD_HERO_LEVEL") % level
	_xp_label.text = tr("HUD_HERO_XP_MAX") if xp_needed <= 0 else tr("HUD_HERO_XP") % [xp, xp_needed]
	if _slide != null and _slide.is_valid():
		_slide.kill()
	var first: bool = _level == 0
	var leveled: bool = not first and level > _level
	_level = level
	if first or not is_inside_tree():
		value = share
		return
	_slide = create_tween()
	if leveled:
		_play_flash()
		_slide.tween_property(self, "value", 1.0, SLIDE_SECONDS * 0.6)
		if xp_needed > 0:
			_slide.tween_callback(func() -> void: value = 0.0)
	_slide.tween_property(self, "value", share, SLIDE_SECONDS)


func _play_flash() -> void:
	if _flash != null and _flash.is_valid():
		_flash.kill()
	_fill.bg_color = FLASH_COLOR
	_flash = create_tween()
	_flash.tween_property(_fill, "bg_color", FILL_COLOR, FLASH_SECONDS)
