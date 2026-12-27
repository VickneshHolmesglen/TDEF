class_name CreatureCareView
extends Control

## What feeding and petting look like on the Menagerie's 3D figure
## (design/quick-specs/creature-care-2026-12-28.md): the treat flies to the
## creature's mouth and goes in three bites, hearts rise, a glove strokes its
## back, and it answers in its species' own way (CreatureMotions). Stroking the
## figure with the mouse button held pets it too.
##
## Sits over the figure's SubViewportContainer; only shows things. The owner
## decides what a stroke or a treat is worth. TownCreatureCareView shows the
## same over a creature walking in the town, through _model(), _point(), _face().
##
## Example:
##     var care := CreatureCareView.new()
##     figure_holder.add_child(care)
##     care.view = unit_viewport
##     care.stroked.connect(_on_pet_pressed)
##     care.play_feed(&"duskfang_fox", &"berries", true)

## The player stroked the figure long enough for one petting.
signal stroked

## Seconds a treat needs to reach the mouth; creature_fed.wav waits as long.
const FLIGHT_S: float = 0.45
const TREAT_PX: float = 34.0
## Pixels of stroking per petting, and per small heart on the way.
const STROKE_PX: float = 260.0
const STROKE_HEART_PX: float = 65.0
const HAND_S: float = 1.1
const JOY_HEARTS: int = 9
## The figure turns this far off straight on, so its face and flank both show.
const FACE_YAW_DEG: float = 32.0
const FACE_S: float = 2.6
const RANK_UP_S: float = 2.2
## The new rank shows once the treat has arrived or the hand is on the back;
## creature_bond_rank_up.wav waits as long.
const RANK_UP_DELAY_S: float = 0.5
## Mouth and back, as shares of the figure's box (UnitViewport3D.figure_point).
const MOUTH: Dictionary[StringName, Vector2] = {
	&"glimmer_hare": Vector2(0.92, 0.45),
	&"mossback_toad": Vector2(0.95, 0.45),
	&"duskfang_fox": Vector2(0.97, 0.6),
	&"emberwing_moth": Vector2(0.85, 0.5),
	&"aurora_stag": Vector2(0.97, 0.55),
}
const MOUTH_DEFAULT: Vector2 = Vector2(0.92, 0.55)
## Height of the back in the same box, below any ears, antlers or wing tips.
const BACK: Dictionary[StringName, float] = {
	&"glimmer_hare": 0.52,
	&"mossback_toad": 0.92,
	&"duskfang_fox": 0.72,
	&"emberwing_moth": 0.62,
	&"aurora_stag": 0.55,
}
const BACK_DEFAULT: float = 0.8
const GLOVE: Color = Color(0.55, 0.35, 0.2)
const CUFF: Color = Color(0.83, 0.68, 0.38)

## The figure's viewport; must be the same size as this control.
var view: UnitViewport3D = null
## Size of the hearts and words, and of the glove; the town's creatures are smaller.
var mark_scale: float = 1.0
var glove_scale: float = 1.0
## How far above the back the glove strokes, in pixels.
var glove_lift: float = 0.0

var _species: StringName = &""
var _treat: StringName = &""
var _treat_t: float = -1.0
var _loved: bool = false
var _bites: int = 0
var _hand_t: float = -1.0
var _stroke: float = 0.0
var _heart_stroke: float = 0.0
var _rank_text: String = ""
var _rank_t: float = 0.0
## Hearts and crumbs: {at, speed, age, life, px, color (crumbs only)}.
var _bits: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = "CreatureCareView"
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	set_anchors_preset(Control.PRESET_FULL_RECT)
	set_process(false)


## Throws `treat` to the creature. `loved`: its favourite, so it celebrates.
func play_feed(species: StringName, treat: StringName, loved: bool) -> void:
	_species = species
	_treat = treat
	_treat_t = 0.0
	_loved = loved
	_bites = 0
	_start(FACE_S)


## A glove strokes the creature's back once, and it leans into it. `missed`: it
## was waiting for this, so it celebrates too.
func play_pet(species: StringName, missed: bool = false) -> void:
	_species = species
	_hand_t = 0.0
	_start(FACE_S)
	var beats: Array[Dictionary] = CreatureMotions.nuzzle()
	if missed:
		beats.append_array(CreatureMotions.joy(species))
	_model_motion(beats)


## The creature thanks the player for a stroke of the mouse (no glove).
func play_stroke_thanks(species: StringName) -> void:
	_species = species
	_start(FACE_S)
	_model_motion(CreatureMotions.nuzzle())
	_hearts(_back(0.5), 4)


## Celebrates a new bond rank: `text` rises over the creature in hearts.
func play_rank_up(species: StringName, text: String) -> void:
	_species = species
	_rank_text = text
	_rank_t = -RANK_UP_DELAY_S
	_start(FACE_S)


## Stops everything at once (another creature is shown).
func clear() -> void:
	_treat_t = -1.0
	_hand_t = -1.0
	_rank_text = ""
	_bits.clear()
	set_process(false)
	queue_redraw()


## True while something is being shown.
func is_playing() -> bool:
	return is_processing()


func _gui_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion == null or not (motion.button_mask & MOUSE_BUTTON_MASK_LEFT):
		return
	var moved: float = motion.relative.length()
	_stroke += moved
	_heart_stroke += moved
	_face(FACE_S)
	if _heart_stroke >= STROKE_HEART_PX:
		_heart_stroke = 0.0
		_hearts(motion.position, 1)
		_start(FACE_S)
	if _stroke >= STROKE_PX:
		_stroke = 0.0
		stroked.emit()
	accept_event()


func _start(face_s: float) -> void:
	_face(face_s)
	set_process(true)


func _process(delta: float) -> void:
	if _treat_t >= 0.0:
		_tick_treat(delta)
	if _hand_t >= 0.0:
		var before: float = _hand_t
		_hand_t += delta / HAND_S
		if before < 0.5 and _hand_t >= 0.5:
			_hearts(_back(0.5), 4)
		if _hand_t >= 1.0:
			_hand_t = -1.0
	if _rank_text != "":
		if _rank_t < 0.0 and _rank_t + delta >= 0.0:
			_hearts(size * Vector2(0.5, 0.45), JOY_HEARTS)
		_rank_t += delta
		if _rank_t >= RANK_UP_S:
			_rank_text = ""
	for i: int in range(_bits.size() - 1, -1, -1):
		var bit: Dictionary = _bits[i]
		bit.age += delta
		bit.at += bit.speed * delta
		if bit.has("color"):
			bit.speed.y += 420.0 * delta
		if bit.age >= bit.life:
			_bits.remove_at(i)
	if _treat_t < 0.0 and _hand_t < 0.0 and _rank_text == "" and _bits.is_empty():
		set_process(false)
	queue_redraw()


func _tick_treat(delta: float) -> void:
	var before: float = _treat_t
	_treat_t += delta
	if before < FLIGHT_S and _treat_t >= FLIGHT_S:
		_model_motion(CreatureMotions.nibble())
	while _bites < CreatureMotions.BITES and _treat_t >= FLIGHT_S + CreatureMotions.BITE_S * (_bites + 0.3):
		_bites += 1
		for i: int in 5:
			_bits.append({"at": _mouth(), "speed": Vector2(_rng.randf_range(-70.0, 70.0), _rng.randf_range(-90.0, -10.0)),
					"age": 0.0, "life": 0.5, "px": _rng.randf_range(1.5, 3.5),
					"color": TreatIcon.CRUMBS.get(_treat, Color.WHITE)})
	if _treat_t >= FLIGHT_S + CreatureMotions.BITE_S * CreatureMotions.BITES:
		_treat_t = -1.0
		if _loved:
			_model_motion(CreatureMotions.joy(_species))
			_hearts(size * Vector2(0.5, 0.45), JOY_HEARTS)
		else:
			_hearts(_back(0.7), 1)


func _model_motion(beats: Array[Dictionary]) -> void:
	var model: UnitModel3D = _model()
	if model != null:
		model.play_motion(beats)


## The creature's model, or null.
func _model() -> UnitModel3D:
	return view.model if view != null else null


## Turns the creature to the player for `seconds`.
func _face(seconds: float) -> void:
	if view != null:
		view.face_viewer(FACE_YAW_DEG, seconds)


## Where a spot on the creature shows in this control (UnitViewport3D.figure_point).
func _point(share: Vector2) -> Vector2:
	return view.figure_point(share) if view != null else size / 2.0


func _hearts(at: Vector2, count: int) -> void:
	var spread: float = 0.0 if count == 1 else size.y * 0.32
	for i: int in count:
		var side: float = 0.0 if count == 1 else lerpf(-1.0, 1.0, float(i) / float(count - 1))
		_bits.append({
			"at": at + Vector2(side * spread, _rng.randf_range(-0.2, 0.2) * spread),
			"speed": Vector2(side * 16.0, _rng.randf_range(-62.0, -38.0)),
			"age": -0.05 * (i % 4), "life": _rng.randf_range(0.9, 1.3), "px": _rng.randf_range(11.0, 19.0) * mark_scale,
		})


func _mouth() -> Vector2:
	return _point(MOUTH.get(_species, MOUTH_DEFAULT))


## A spot along the back, 0 at the neck to 1 at the tail.
func _back(along: float) -> Vector2:
	return _point(Vector2(lerpf(0.7, 0.2, along), BACK.get(_species, BACK_DEFAULT)))


func _draw() -> void:
	if _treat_t >= 0.0:
		var flown: float = clampf(_treat_t / FLIGHT_S, 0.0, 1.0)
		var at: Vector2 = Vector2(size.x * 0.5, size.y).lerp(_mouth(), flown)
		at.y -= sin(PI * flown) * size.y * 0.25
		TreatIcon.paint(self, _treat, at, TREAT_PX * (1.0 - 0.3 * _bites))
	for bit: Dictionary in _bits:
		if bit.age < 0.0:
			continue
		var fade: float = 1.0 - smoothstep(0.6, 1.0, bit.age / bit.life)
		if bit.has("color"):
			draw_circle(bit.at, bit.px, Color(bit.color, fade))
		else:
			var grown: float = bit.px * smoothstep(0.0, 0.15, bit.age)
			if grown > 1.0:
				BondHearts.paint(self, bit.at, grown, fade)
	if _hand_t >= 0.0:
		_draw_glove(_back(smoothstep(0.1, 0.9, _hand_t)) + Vector2.UP * glove_lift, 1.0 - smoothstep(0.85, 1.0, _hand_t))
	if _rank_text != "" and _rank_t >= 0.0:
		_draw_rank_text()


## The hero's leather glove, palm down, fingers pointing left.
func _draw_glove(centre: Vector2, alpha: float) -> void:
	draw_set_transform(centre, 0.0, Vector2.ONE * glove_scale)
	var at := Vector2.ZERO
	for pass_ink: bool in [true, false]:
		var grow: float = 2.0 if pass_ink else 0.0
		var leather: Color = Color(TreatIcon.INK if pass_ink else GLOVE, alpha)
		for i: int in 4:
			var tip: Vector2 = at + Vector2(-21.0 + absf(i - 1.3) * 2.6, -6.0 + 4.6 * i)
			_capsule(tip, at + Vector2(0.0, -5.0 + 3.6 * i), 3.6 + grow, leather)
		_capsule(at + Vector2(-9.0, -14.0), at + Vector2(3.0, -4.0), 3.8 + grow, leather)
		draw_circle(at + Vector2(3.0, 0.0), 10.0 + grow, leather, true, -1.0, true)
		_capsule(at + Vector2(13.0, -7.0), at + Vector2(13.0, 7.0), 4.5 + grow,
				leather if pass_ink else Color(CUFF, alpha))
	draw_set_transform(Vector2.ZERO)


func _capsule(a: Vector2, b: Vector2, radius: float, color: Color) -> void:
	draw_line(a, b, color, radius * 2.0, true)
	draw_circle(a, radius, color, true, -1.0, true)
	draw_circle(b, radius, color, true, -1.0, true)


func _draw_rank_text() -> void:
	var font: Font = get_theme_default_font()
	var font_px: int = roundi(22.0 * mark_scale)
	var t: float = _rank_t / RANK_UP_S
	var alpha: float = 1.0 - smoothstep(0.75, 1.0, t)
	var y: float = lerpf(size.y * 0.32, size.y * 0.16, smoothstep(0.0, 0.3, t))
	draw_string_outline(font, Vector2(0.0, y), _rank_text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_px, 7, Color(TreatIcon.INK, alpha))
	draw_string(font, Vector2(0.0, y), _rank_text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_px, Color(1.0, 0.86, 0.55, alpha))
