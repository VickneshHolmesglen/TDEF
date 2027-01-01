class_name DamageNumberPop
extends RefCounted

## Floating damage number with a pop-and-bounce (Impact pass, slice 2).
##
## A number springs in from small, overshoots past its resting size, settles,
## then rises and fades. Its colour is the damage type; size, "!" and a burst of
## rays behind it mark a crit, so a crit still shows its type and reads without
## telling colours apart. ReduceMotion drops the overshoot and the burst: the
## number appears at its resting size and only rises and fades.
##
## The tween is owned by the label itself, so freeing the host (or the label)
## mid-animation never leaves a tween stepping a freed node.

## Scale the number starts at before it springs in.
const START_SCALE: float = 0.3
## Peak of the pop, relative to the resting size (1.0).
const PEAK_SCALE: float = 1.35
const CRIT_PEAK_SCALE: float = 1.75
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
## Crits use a larger font, not a larger scale, so they stay sharp at rest.
const CRIT_FONT_SIZE: int = 30
const CRIT_OUTLINE_SIZE: int = 8
const OUTLINE_COLOR := Color(0.08, 0.05, 0.04, 0.9)
## Physical and untyped hits.
const NORMAL_COLOR := Color(1.0, 1.0, 1.0)
## Lighter than the projectile colours, so thin digits stay readable on the map.
const TYPE_COLORS: Dictionary[StringName, Color] = {
	&"fire": Color(1.0, 0.55, 0.18),
	&"ice": Color(0.45, 0.8, 1.0),
	&"frost": Color(0.45, 0.8, 1.0),  # the towers' name for ice
	&"poison": Color(0.6, 0.95, 0.25),
	&"lightning": Color(1.0, 0.92, 0.3),
	&"arcane": Color(0.83, 0.58, 1.0),
	&"bleed": Color(1.0, 0.36, 0.4),
}
## Spawn offset above the hit point, and the random x jitter so a burst of
## numbers doesn't fully overlap.
const SPAWN_OFFSET_Y: float = -16.0
const JITTER_X: float = 8.0


## Peak scale of the pop for a hit.
static func peak_scale(is_crit: bool) -> float:
	return CRIT_PEAK_SCALE if is_crit else PEAK_SCALE


## Colour of a number for a damage type; white for physical, untyped and unknown.
## Example: `DamageNumberPop.color_for(&"fire")`
static func color_for(damage_type: StringName) -> Color:
	return ColorblindColors.of(ColorblindColors.NUMBERS, damage_type, TYPE_COLORS.get(damage_type, NORMAL_COLOR))


## Text shown for a hit ("42", or "99!" for a crit).
static func text_for(amount: int, is_crit: bool) -> String:
	return str(amount) + ("!" if is_crit else "")


## Adds a popping damage number to [param host] at [param screen_pos] and
## starts its animation. Returns the label (it frees itself when done).
static func spawn(host: Control, screen_pos: Vector2, amount: int, is_crit: bool,
		damage_type: StringName = &"") -> Label:
	return _spawn_label(host, screen_pos, text_for(amount, is_crit), color_for(damage_type), is_crit)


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
	# The theme's parchment font colour would dull the tint.
	number.add_theme_color_override("font_color", Color.WHITE)
	number.add_theme_font_size_override("font_size", CRIT_FONT_SIZE if is_crit else FONT_SIZE)
	number.add_theme_constant_override("outline_size", CRIT_OUTLINE_SIZE if is_crit else OUTLINE_SIZE)
	number.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
	var jitter: float = randf_range(-JITTER_X, JITTER_X)
	host.add_child(number)
	number.size = number.get_minimum_size()
	number.position = screen_pos + Vector2(jitter - number.size.x * 0.5, SPAWN_OFFSET_Y)
	number.pivot_offset = number.size * 0.5
	if is_crit and not ReduceMotion.enabled():
		var burst := CritBurst.new()
		burst.position = number.pivot_offset
		number.add_child(burst)
	_animate(number, is_crit, signf(jitter) if jitter != 0.0 else 1.0)
	return number


static func _animate(number: Label, is_crit: bool, drift_sign: float) -> void:
	var reduce: bool = ReduceMotion.enabled()
	number.scale = Vector2.ONE * (1.0 if reduce else START_SCALE)

	var tween: Tween = number.create_tween()
	tween.set_parallel(true)
	if not reduce:
		var peak: float = peak_scale(is_crit)
		tween.tween_property(number, "scale", Vector2.ONE * peak, POP_IN_DURATION) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(number, "scale", Vector2.ONE, SETTLE_DURATION) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT).set_delay(POP_IN_DURATION)
		tween.tween_property(number, "position:x", number.position.x + DRIFT * drift_sign, LIFETIME) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var rise: float = CRIT_RISE if is_crit else RISE
	tween.tween_property(number, "position:y", number.position.y - rise, LIFETIME) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(number, "modulate:a", 0.0, FADE_DURATION) \
			.set_delay(LIFETIME - FADE_DURATION)
	tween.chain().tween_callback(number.queue_free)


## Rays that shoot out behind a crit and fade. A child of the number, so it takes
## the number's colour, pop and position.
class CritBurst extends Node2D:
	const SECONDS: float = 0.32
	const RAYS: int = 10
	const INNER_RADIUS: float = 10.0
	const LONG_RAY: float = 46.0
	const SHORT_RAY: float = 30.0
	const RAY_HALF_WIDTH: float = 3.5
	const ALPHA: float = 0.8

	func _init() -> void:
		show_behind_parent = true

	func _ready() -> void:
		scale = Vector2.ONE * 0.4
		var tween: Tween = create_tween().set_parallel(true)
		tween.tween_property(self, "scale", Vector2.ONE, SECONDS) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(self, "modulate:a", 0.0, SECONDS).set_ease(Tween.EASE_IN)
		tween.chain().tween_callback(queue_free)

	func _draw() -> void:
		var batch := ShapeBatch.new()
		for i: int in RAYS:
			var out: Vector2 = Vector2.from_angle(TAU * (float(i) + 0.5) / float(RAYS))
			var side: Vector2 = out.orthogonal() * RAY_HALF_WIDTH
			var tip: Vector2 = out * (LONG_RAY if i % 2 == 0 else SHORT_RAY)
			batch.polygon(PackedVector2Array([out * INNER_RADIUS + side, tip, out * INNER_RADIUS - side]),
					Color(1.0, 1.0, 1.0, ALPHA))
		batch.flush(self)
