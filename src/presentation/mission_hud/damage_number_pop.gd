class_name DamageNumberPop
extends RefCounted

## Floating damage number with a pop-and-bounce (Impact pass, slice 2).
##
## A number springs in from small, overshoots past its resting size, settles,
## then rises and fades. Crits pop bigger, rest bigger and rise higher, so they
## read at a glance in a busy fight. ReduceMotion drops the overshoot: the
## number appears at its resting size and only rises and fades.
##
## The tween is owned by the label itself, so freeing the host (or the label)
## mid-animation never leaves a tween stepping a freed node.

## Scale the number starts at before it springs in.
const START_SCALE: float = 0.3
## Peak and resting scale for a normal hit.
const PEAK_SCALE: float = 1.35
const REST_SCALE: float = 1.0
## Peak and resting scale for a crit.
const CRIT_PEAK_SCALE: float = 2.1
const CRIT_REST_SCALE: float = 1.5
## Seconds for the spring-in and the settle.
const POP_IN_DURATION: float = 0.12
const SETTLE_DURATION: float = 0.14
## Rise in pixels over the number's life (crits rise further).
const RISE: float = 26.0
const CRIT_RISE: float = 38.0
## Sideways drift in pixels, in the direction of the spawn jitter.
const DRIFT: float = 10.0
## Total life and the fade at its end.
const LIFETIME: float = 0.8
const FADE_DURATION: float = 0.3
const FONT_SIZE: int = 18
const OUTLINE_SIZE: int = 4
const OUTLINE_COLOR := Color(0.08, 0.05, 0.04, 0.9)
const NORMAL_COLOR := Color(1.0, 1.0, 1.0)
const CRIT_COLOR := Color(1.0, 0.3, 0.3)
## Spawn offset above the hit point, and the random x jitter so a burst of
## numbers doesn't fully overlap.
const SPAWN_OFFSET_Y: float = -16.0
const JITTER_X: float = 8.0


## Peak scale of the pop for a hit.
static func peak_scale(is_crit: bool) -> float:
	return CRIT_PEAK_SCALE if is_crit else PEAK_SCALE


## Scale the number settles at after the pop.
static func rest_scale(is_crit: bool) -> float:
	return CRIT_REST_SCALE if is_crit else REST_SCALE


## Text shown for a hit ("42", or "99!" for a crit).
static func text_for(amount: int, is_crit: bool) -> String:
	return str(amount) + ("!" if is_crit else "")


## Adds a popping damage number to [param host] at [param screen_pos] and
## starts its animation. Returns the label (it frees itself when done).
static func spawn(host: Control, screen_pos: Vector2, amount: int, is_crit: bool) -> Label:
	return _spawn_label(host, screen_pos, text_for(amount, is_crit), CRIT_COLOR if is_crit else NORMAL_COLOR, is_crit)


## Adds a popping word (e.g. "Warded!") in [param color] with the normal
## (non-crit) bounce. Returns the label (it frees itself when done).
## Example: `DamageNumberPop.spawn_text(host, pos, tr("HUD_WARD_BLOCKED"), WARD_COLOR)`
static func spawn_text(host: Control, screen_pos: Vector2, text: String, color: Color) -> Label:
	return _spawn_label(host, screen_pos, text, color, false)


static func _spawn_label(host: Control, screen_pos: Vector2, text: String, color: Color, is_crit: bool) -> Label:
	var number := Label.new()
	number.text = text
	number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	number.modulate = color
	number.add_theme_font_size_override("font_size", FONT_SIZE)
	number.add_theme_constant_override("outline_size", OUTLINE_SIZE)
	number.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
	var jitter: float = randf_range(-JITTER_X, JITTER_X)
	number.position = screen_pos + Vector2(jitter, SPAWN_OFFSET_Y)
	host.add_child(number)
	number.size = number.get_minimum_size()
	number.pivot_offset = number.size * 0.5
	_animate(number, is_crit, signf(jitter) if jitter != 0.0 else 1.0)
	return number


static func _animate(number: Label, is_crit: bool, drift_sign: float) -> void:
	var rest: float = rest_scale(is_crit)
	var reduce: bool = ReduceMotion.enabled()
	number.scale = Vector2.ONE * (rest if reduce else START_SCALE)

	var tween: Tween = number.create_tween()
	tween.set_parallel(true)
	if not reduce:
		var peak: float = peak_scale(is_crit)
		tween.tween_property(number, "scale", Vector2.ONE * peak, POP_IN_DURATION) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(number, "scale", Vector2.ONE * rest, SETTLE_DURATION) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT).set_delay(POP_IN_DURATION)
		tween.tween_property(number, "position:x", number.position.x + DRIFT * drift_sign, LIFETIME) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var rise: float = CRIT_RISE if is_crit else RISE
	tween.tween_property(number, "position:y", number.position.y - rise, LIFETIME) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(number, "modulate:a", 0.0, FADE_DURATION) \
			.set_delay(LIFETIME - FADE_DURATION)
	tween.chain().tween_callback(number.queue_free)
