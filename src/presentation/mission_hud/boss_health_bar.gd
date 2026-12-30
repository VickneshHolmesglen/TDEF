class_name BossHealthBar
extends Control

## Wide boss health bar pinned to the top centre of the mission screen, with a
## gold notch at each phase threshold (MonsterResource.phase2_hp_fraction).
## Before this the only boss HP readout was a small "BOSS name: hp/max" line in
## the side status card.
##
## Pure presentation, driven by MissionHud (which already owns the tracked boss
## and its stale-event guards): show_boss() on a BOSS spawn, set_hp() on every
## boss_hp_changed, hide_bar() on death, reset or the mission's end. Never takes
## input. Damage leaves a pale "chip" segment that drains after a short delay,
## so each big hit reads; crossing a phase notch flashes the bar and recolours
## the fill. ReduceMotion: no slide-in and the chip snaps instead of draining.
##
## Usage: `var bar := BossHealthBar.new(); hud.add_child(bar); bar.show_boss("Warlord", 500.0, [0.5])`

const BAR_WIDTH: float = 560.0
const BAR_HEIGHT: float = 22.0
const TOP_MARGIN: float = 14.0
const NAME_FONT_SIZE: int = 22
const HP_FONT_SIZE: int = 14
const NAME_ROW_HEIGHT: float = 30.0
const FRAME_PAD: float = 3.0
const NOTCH_WIDTH: float = 4.0
const SLIDE_IN_SECONDS: float = 0.35
const SLIDE_PX: float = 40.0
## The chip waits this long after a hit, then drains to the real HP.
const CHIP_DELAY_SECONDS: float = 0.35
const CHIP_DRAIN_SECONDS: float = 0.45
const PHASE_FLASH_SECONDS: float = 0.5

## Boss Wrath: the break gauge under the bar and how long "broken" stays up.
const WRATH_ROW_HEIGHT: float = 30.0
const WRATH_GAUGE_HEIGHT: float = 9.0
## Lowest edge the bar uses, wrath gauge and label included. Other top-centre UI goes below.
const BOTTOM: float = TOP_MARGIN + NAME_ROW_HEIGHT + BAR_HEIGHT + FRAME_PAD * 2.0 \
		+ WRATH_GAUGE_HEIGHT + 6.0 + WRATH_ROW_HEIGHT
const WRATH_BROKEN_SECONDS: float = 2.5
const WRATH_FONT_SIZE: int = 22
const COLOR_WRATH: Color = Color(1.0, 0.72, 0.3)
const COLOR_WRATH_BROKEN: Color = Color(0.75, 0.95, 1.0)

const COLOR_FRAME: Color = Color(0.05, 0.05, 0.08, 0.88)
const COLOR_TRACK: Color = Color(0.16, 0.08, 0.08, 1.0)
const COLOR_FILL: Color = Color(0.86, 0.22, 0.14)
## Phase 2 onward: a deeper, angrier red.
const COLOR_FILL_ENRAGED: Color = Color(0.62, 0.05, 0.12)
const COLOR_FILL_SHINE: Color = Color(1.0, 1.0, 1.0, 0.16)
const COLOR_CHIP: Color = Color(1.0, 0.86, 0.62)
const COLOR_NOTCH: Color = Color(1.0, 0.82, 0.3)
const COLOR_NOTCH_PASSED: Color = Color(0.45, 0.4, 0.32, 0.8)

var _boss_name: String = ""
var _max_hp: float = 1.0
var _hp: float = 0.0
## Fraction of max HP the pale chip segment still covers (>= the HP fraction).
var _chip_fraction: float = 1.0
## Phase thresholds as fractions of max HP, highest first.
var _phase_marks: Array[float] = []
var _phases_passed: int = 0
var _flash: float = 0.0

## Wrath gauge: HP when it started, damage needed (0 = no gauge shown), and
## whether the player already broke it.
var _wrath_start_hp: float = 0.0
var _wrath_break_damage: float = 0.0
var _wrath_broken: bool = false
var _wrath_tween: Tween = null

var _wrath_label: Label
var _name_label: Label
var _phase_label: Label
var _hp_label: Label
var _chip_tween: Tween = null
var _slide_tween: Tween = null
var _flash_tween: Tween = null


func _ready() -> void:
	name = &"BossHealthBar"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	size = Vector2(BAR_WIDTH, NAME_ROW_HEIGHT + BAR_HEIGHT + FRAME_PAD * 2.0)
	position = Vector2(0.0, TOP_MARGIN)
	_build()
	visible = false
	get_viewport().size_changed.connect(_center)
	_center()


func _exit_tree() -> void:
	if get_viewport().size_changed.is_connected(_center):
		get_viewport().size_changed.disconnect(_center)


## Keeps the bar horizontally centred on the visible screen (the parent is a
## CanvasLayer, so Control anchors have no parent rect to follow).
func _center() -> void:
	position.x = roundf((get_viewport_rect().size.x - BAR_WIDTH) * 0.5)


## Mounts the bar for a newly spawned boss at full HP. `phase_marks` are HP
## fractions (0..1) where the boss changes phase; 0 or out-of-range entries
## are dropped.
func show_boss(boss_name: String, max_hp: float, phase_marks: Array[float]) -> void:
	_boss_name = boss_name
	_max_hp = maxf(max_hp, 1.0)
	_hp = _max_hp
	_chip_fraction = 1.0
	_phase_marks.clear()
	for mark: float in phase_marks:
		if mark > 0.0 and mark < 1.0:
			_phase_marks.append(mark)
	_phase_marks.sort()
	_phase_marks.reverse()
	_phases_passed = 0
	_flash = 0.0
	_kill_tweens()
	_clear_wrath()
	_name_label.text = boss_name
	_refresh_labels()
	visible = true
	if ReduceMotion.enabled():
		position.y = TOP_MARGIN
		modulate.a = 1.0
	else:
		position.y = TOP_MARGIN - SLIDE_PX
		modulate.a = 0.0
		_slide_tween = create_tween().set_parallel(true)
		_slide_tween.tween_property(self, "position:y", TOP_MARGIN, SLIDE_IN_SECONDS) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_slide_tween.tween_property(self, "modulate:a", 1.0, SLIDE_IN_SECONDS * 0.6)
	queue_redraw()


## Updates the tracked boss's HP. A drop leaves the chip behind to drain; a
## heal pulls the chip up with it. Crossing a phase notch flashes the bar.
func set_hp(current_hp: float, max_hp: float) -> void:
	if not visible:
		return
	_max_hp = maxf(max_hp, 1.0)
	_hp = clampf(current_hp, 0.0, _max_hp)
	var fraction: float = get_hp_fraction()
	var passed: int = 0
	for mark: float in _phase_marks:
		if fraction <= mark:
			passed += 1
	if passed > _phases_passed:
		_phases_passed = passed
		_play_phase_flash()
	if fraction >= _chip_fraction:
		_chip_fraction = fraction
		if _chip_tween != null and _chip_tween.is_valid():
			_chip_tween.kill()
	elif ReduceMotion.enabled():
		_chip_fraction = fraction
	else:
		if _chip_tween != null and _chip_tween.is_valid():
			_chip_tween.kill()
		_chip_tween = create_tween()
		_chip_tween.tween_interval(CHIP_DELAY_SECONDS)
		_chip_tween.tween_method(_set_chip_fraction, _chip_fraction, fraction, CHIP_DRAIN_SECONDS) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_refresh_labels()
	queue_redraw()


## Dismounts the bar (boss died, mission reset or ended).
func hide_bar() -> void:
	_kill_tweens()
	_clear_wrath()
	visible = false


## Boss Wrath: shows a gauge under the bar that fills as `break_damage` HP
## comes off the boss, with the instruction next to it.
## Example: `bar.start_wrath(120.0)`
func start_wrath(break_damage: float) -> void:
	if not visible or break_damage <= 0.0:
		return
	_clear_wrath()
	_wrath_start_hp = _hp
	_wrath_break_damage = break_damage
	_wrath_label.text = tr("HUD_WRATH_BREAK")
	_wrath_label.add_theme_color_override("font_color", COLOR_WRATH)
	_wrath_label.visible = true
	queue_redraw()


## Ends the gauge: gone at once when the slam landed, or full with a "broken"
## note for WRATH_BROKEN_SECONDS (as long as the boss staggers).
func end_wrath(broken: bool) -> void:
	if _wrath_break_damage <= 0.0:
		return
	if not broken:
		_clear_wrath()
		return
	_wrath_broken = true
	_wrath_label.text = tr("HUD_WRATH_BROKEN")
	_wrath_label.add_theme_color_override("font_color", COLOR_WRATH_BROKEN)
	_wrath_tween = create_tween()
	_wrath_tween.tween_interval(WRATH_BROKEN_SECONDS)
	_wrath_tween.tween_callback(_clear_wrath)
	queue_redraw()


## How full the break gauge is (0..1), or -1 when none is shown.
func get_wrath_fraction() -> float:
	if _wrath_break_damage <= 0.0:
		return -1.0
	return 1.0 if _wrath_broken else clampf((_wrath_start_hp - _hp) / _wrath_break_damage, 0.0, 1.0)


func _clear_wrath() -> void:
	if _wrath_tween != null and _wrath_tween.is_valid():
		_wrath_tween.kill()
	_wrath_tween = null
	_wrath_break_damage = 0.0
	_wrath_broken = false
	_wrath_label.visible = false
	queue_redraw()


## Current HP as a fraction of max (0..1).
func get_hp_fraction() -> float:
	return clampf(_hp / _max_hp, 0.0, 1.0)


## Fraction the pale damage chip still covers (drains towards get_hp_fraction()).
func get_chip_fraction() -> float:
	return _chip_fraction


## How many phase notches the boss's HP has dropped through.
func get_phases_passed() -> int:
	return _phases_passed


## The phase notches (HP fractions, highest first).
func get_phase_marks() -> Array[float]:
	return _phase_marks.duplicate()


## Test/inspection accessors for the text rows.
func get_name_text() -> String:
	return _name_label.text


func get_phase_text() -> String:
	return _phase_label.text if _phase_label.visible else ""


func get_hp_text() -> String:
	return _hp_label.text


func _build() -> void:
	_name_label = _make_label(&"BossName", NAME_FONT_SIZE, HORIZONTAL_ALIGNMENT_LEFT)
	_name_label.theme_type_variation = &"HeaderLabel"
	_name_label.add_theme_color_override("font_color", ShellChromeStyle.UI_PARCHMENT)
	_name_label.position = Vector2(4.0, 0.0)
	_name_label.size = Vector2(BAR_WIDTH * 0.7, NAME_ROW_HEIGHT)

	_phase_label = _make_label(&"BossPhase", HP_FONT_SIZE, HORIZONTAL_ALIGNMENT_RIGHT)
	_phase_label.add_theme_color_override("font_color", COLOR_NOTCH)
	_phase_label.position = Vector2(BAR_WIDTH * 0.5, 0.0)
	_phase_label.size = Vector2(BAR_WIDTH * 0.5 - 4.0, NAME_ROW_HEIGHT)

	# Right end of the bar, clear of the phase notches (the Warlord's sits mid-bar).
	_hp_label = _make_label(&"BossHp", HP_FONT_SIZE, HORIZONTAL_ALIGNMENT_RIGHT)
	_hp_label.add_theme_color_override("font_color", ShellChromeStyle.UI_PARCHMENT)
	_hp_label.position = Vector2(0.0, NAME_ROW_HEIGHT)
	_hp_label.size = Vector2(BAR_WIDTH - 10.0, BAR_HEIGHT + FRAME_PAD * 2.0)

	_wrath_label = _make_label(&"BossWrath", WRATH_FONT_SIZE, HORIZONTAL_ALIGNMENT_CENTER)
	_wrath_label.add_theme_constant_override("outline_size", 5)
	_wrath_label.add_theme_color_override("font_outline_color", Color(0.08, 0.02, 0.02, 0.95))
	_wrath_label.position = Vector2(0.0, size.y + WRATH_GAUGE_HEIGHT + 6.0)
	_wrath_label.size = Vector2(BAR_WIDTH, WRATH_ROW_HEIGHT)
	_wrath_label.visible = false


func _make_label(label_name: StringName, font_size: int, align: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.name = label_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 2)
	add_child(label)
	return label


func _refresh_labels() -> void:
	_hp_label.text = tr("HUD_BOSS_BAR_HP") % [ceili(_hp), roundi(_max_hp)]
	_phase_label.visible = not _phase_marks.is_empty()
	_phase_label.text = tr("HUD_BOSS_BAR_PHASE") % [_phases_passed + 1, _phase_marks.size() + 1]


func _draw() -> void:
	var frame := Rect2(0.0, NAME_ROW_HEIGHT, BAR_WIDTH, BAR_HEIGHT + FRAME_PAD * 2.0)
	draw_rect(frame, COLOR_FRAME)
	var track := frame.grow(-FRAME_PAD)
	draw_rect(track, COLOR_TRACK)
	var chip_w: float = track.size.x * _chip_fraction
	if chip_w > 0.0:
		draw_rect(Rect2(track.position, Vector2(chip_w, track.size.y)), COLOR_CHIP)
	var fill_w: float = track.size.x * get_hp_fraction()
	if fill_w > 0.0:
		var fill_color: Color = COLOR_FILL_ENRAGED if _phases_passed > 0 else COLOR_FILL
		fill_color = fill_color.lerp(Color.WHITE, _flash * 0.7)
		draw_rect(Rect2(track.position, Vector2(fill_w, track.size.y)), fill_color)
		draw_rect(Rect2(track.position, Vector2(fill_w, track.size.y * 0.35)), COLOR_FILL_SHINE)
	for i: int in _phase_marks.size():
		var x: float = track.position.x + track.size.x * _phase_marks[i]
		var color: Color = COLOR_NOTCH_PASSED if i < _phases_passed else COLOR_NOTCH
		draw_rect(Rect2(x - NOTCH_WIDTH * 0.5, frame.position.y - 3.0, NOTCH_WIDTH, frame.size.y + 6.0), color)
	var wrath: float = get_wrath_fraction()
	if wrath >= 0.0:
		var gauge := Rect2(BAR_WIDTH * 0.15, frame.end.y + 4.0, BAR_WIDTH * 0.7, WRATH_GAUGE_HEIGHT)
		draw_rect(gauge.grow(2.0), COLOR_FRAME)
		draw_rect(Rect2(gauge.position, Vector2(gauge.size.x * wrath, gauge.size.y)),
				COLOR_WRATH_BROKEN if _wrath_broken else COLOR_WRATH)
	if _flash > 0.0:
		draw_rect(frame.grow(2.0), Color(COLOR_NOTCH, _flash), false, 2.0)


func _set_chip_fraction(value: float) -> void:
	_chip_fraction = value
	queue_redraw()


func _set_flash(value: float) -> void:
	_flash = value
	queue_redraw()


## Not motion, so ReduceMotion keeps it (a brief brightening, no movement).
func _play_phase_flash() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash = 1.0
	_flash_tween = create_tween()
	_flash_tween.tween_method(_set_flash, 1.0, 0.0, PHASE_FLASH_SECONDS)


func _kill_tweens() -> void:
	for tween: Tween in [_chip_tween, _slide_tween, _flash_tween]:
		if tween != null and tween.is_valid():
			tween.kill()
	_chip_tween = null
	_slide_tween = null
	_flash_tween = null
	_flash = 0.0
