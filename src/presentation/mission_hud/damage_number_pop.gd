class_name DamageNumberPop
extends RefCounted

## Floating damage number with a pop-and-bounce (Impact pass, slice 2).
##
## A number springs in from small, overshoots past its resting size, settles,
## then rises and fades. Its colour is the damage type; size, "!" and a burst of
## rays behind it mark a crit, so a crit still shows its type and reads without
## telling colours apart. Burn, poison and bleed ticks are small; the hero's bonus
## damage on an elite or a boss carries a silver diamond or a gold crown.
##
## Quick hits of one kind on one monster add up in one number, and a new number takes
## the nearest spot where no other will come to rest. Where a crowd leaves no room, the
## hits of one kind add up across its monsters. ReduceMotion drops the overshoot and the burst: the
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
const TICK_FONT_SIZE: int = 15
const TICK_OUTLINE_SIZE: int = 3
## This many numbers within this many pixels: no room for one per monster.
const CROWD: int = 6
const CROWD_REACH: float = 80.0
## Hits of one kind on one monster within this time of the first add up. Short enough
## that the sum can still be read before it fades.
const MERGE_SECONDS: float = 0.35
## Where a number may go when its own place is taken, in its own widths and heights,
## nearest first.
const SPOTS: Array[Vector2] = [
	Vector2(0, 0), Vector2(1, 0), Vector2(-1, 0), Vector2(0, -1), Vector2(1, -1), Vector2(-1, -1),
	Vector2(0, -2), Vector2(1, -2), Vector2(-1, -2), Vector2(2, 0), Vector2(-2, 0), Vector2(2, -1), Vector2(-2, -1),
]
## A label is taller than its digits; numbers may sit this much closer.
const LINE_SLACK: float = 6.0
const OUTLINE_COLOR := Color(0.08, 0.05, 0.04, 0.9)
## Physical and untyped hits.
const NORMAL_COLOR := Color(1.0, 1.0, 1.0)
## Lighter than the projectile colours, so thin digits stay readable on the map.
const TYPE_COLORS: Dictionary[StringName, Color] = {
	&"fire": Color(1.0, 0.55, 0.18),
	&"burn": Color(1.0, 0.55, 0.18),  # fire over time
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
	return (Colourblind.DAMAGE if Colourblind.enabled() else TYPE_COLORS).get(damage_type, NORMAL_COLOR)


## Text shown for a hit ("42", or "99!" for a crit).
static func text_for(amount: int, is_crit: bool) -> String:
	return str(amount) + ("!" if is_crit else "")


## Adds a popping damage number to [param host] at [param screen_pos] and
## starts its animation. Returns the label (it frees itself when done).
static func spawn(host: Control, screen_pos: Vector2, amount: int, is_crit: bool,
		damage_type: StringName = &"") -> Label:
	return _spawn_label(host, screen_pos, text_for(amount, is_crit), color_for(damage_type), is_crit)


## Shows a hit: added to the number this monster already has for hits of this kind, or
## as a new one.
## Example: `DamageNumberPop.show_hit(host, pos, DamageNumberEvent.create(7, world, 42, false, &"fire"))`
static func show_hit(host: Control, screen_pos: Vector2, hit: DamageNumberEvent) -> void:
	var kind: Array = [hit.damage_type, hit.is_crit, hit.hero_bonus_tier, hit.over_time]
	var near: int = 0
	var own: Number = null
	var neighbour: Number = null
	for child: Node in host.get_children():
		var shown := child as Number
		if shown == null:
			continue
		var close: bool = shown.rest.get_center().distance_to(screen_pos) < CROWD_REACH
		near += int(close)
		if shown.kind == kind and shown.age() < MERGE_SECONDS:
			if shown.entity_id == hit.entity_id:
				own = shown
				break
			if close:
				neighbour = shown
	var sum: Number = own if own != null else (neighbour if near >= CROWD else null)
	if sum != null:
		sum.amount += hit.amount
		sum.text = text_for(sum.amount, hit.is_crit)
		return
	var number: Number = _spawn_label(host, screen_pos, text_for(hit.amount, hit.is_crit),
			color_for(hit.damage_type), hit.is_crit, TICK_FONT_SIZE if hit.over_time else FONT_SIZE,
			BonusMark.SIZE * 2.0 if hit.hero_bonus_tier > 0 else 0.0)
	if hit.over_time:
		number.add_theme_constant_override("outline_size", TICK_OUTLINE_SIZE)
	number.kind = kind
	number.entity_id = hit.entity_id
	number.amount = hit.amount
	if hit.hero_bonus_tier > 0:
		var mark := BonusMark.new()
		mark.boss = hit.hero_bonus_tier >= 2
		mark.position = Vector2(-BonusMark.SIZE, number.size.y * 0.5)
		# The number's tint would colour the mark.
		var tint: Color = number.modulate.clamp(Color(0.05, 0.05, 0.05), Color.WHITE)
		mark.modulate = Color(1.0 / tint.r, 1.0 / tint.g, 1.0 / tint.b)
		number.add_child(mark)


## Adds a popping word (e.g. "Warded!") in [param color] with the normal
## (non-crit) bounce. Returns the label (it frees itself when done).
## Example: `DamageNumberPop.spawn_text(host, pos, tr("HUD_WARD_BLOCKED"), WARD_COLOR)`
static func spawn_text(host: Control, screen_pos: Vector2, text: String, color: Color) -> Label:
	return _spawn_label(host, screen_pos, text, color, false)


static func _spawn_label(host: Control, screen_pos: Vector2, text: String, color: Color, is_crit: bool,
		font_size: int = FONT_SIZE, mark_width: float = 0.0) -> Number:
	var number := Number.new()
	number.text = text
	number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	number.modulate = color
	# The theme's parchment font colour would dull the tint.
	number.add_theme_color_override("font_color", Color.WHITE)
	number.add_theme_font_size_override("font_size", CRIT_FONT_SIZE if is_crit else font_size)
	number.add_theme_constant_override("outline_size", CRIT_OUTLINE_SIZE if is_crit else OUTLINE_SIZE)
	number.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
	var jitter: float = randf_range(-JITTER_X, JITTER_X)
	host.add_child(number)
	number.size = number.get_minimum_size()
	var drift_sign: float = signf(jitter) if jitter != 0.0 else 1.0
	number.position = screen_pos + Vector2(jitter - number.size.x * 0.5, SPAWN_OFFSET_Y)
	var travel := Vector2(0.0 if ReduceMotion.enabled() else DRIFT * drift_sign, -(CRIT_RISE if is_crit else RISE))
	number.rest = Rect2(number.position + travel, number.size - Vector2(0.0, LINE_SLACK)).grow_individual(mark_width, 0.0, 0.0, 0.0)
	var shift: Vector2 = _free_shift(host, number)
	number.position += shift
	number.rest.position += shift
	number.pivot_offset = number.size * 0.5
	if is_crit and not ReduceMotion.enabled():
		var burst := CritBurst.new()
		burst.position = number.pivot_offset
		number.add_child(burst)
	number.hold_to_map()
	_animate(number, travel, is_crit)
	return number


## How far to move `number` so it comes to rest clear of the others; where a crowd
## leaves no room, the spot that covers them least.
static func _free_shift(host: Control, number: Number) -> Vector2:
	var step: Vector2 = number.rest.size + Vector2(4.0, 0.0)
	var reach: Rect2 = number.rest.grow_individual(step.x * 2.0, step.y * 2.0, step.x * 2.0, 0.0)
	var taken: Array[Rect2] = []
	for child: Node in host.get_children():
		var other := child as Number
		if other != null and other != number and other.rest.intersects(reach):
			taken.append(other.rest)
	var best := Vector2.ZERO
	var least: float = INF
	for spot: Vector2 in SPOTS:
		var at := Rect2(number.rest.position + spot * step, number.rest.size)
		var covered: float = 0.0
		for rect: Rect2 in taken:
			covered += at.intersection(rect).get_area()
		if covered < least:
			least = covered
			best = spot * step
		if covered == 0.0:
			break
	return best


static func _animate(number: Number, travel: Vector2, is_crit: bool) -> void:
	var reduce: bool = ReduceMotion.enabled()
	number.scale = Vector2.ONE * (1.0 if reduce else START_SCALE)

	var tween: Tween = number.create_tween()
	number.tween = tween
	tween.set_parallel(true)
	if not reduce:
		var peak: float = peak_scale(is_crit)
		tween.tween_property(number, "scale", Vector2.ONE * peak, POP_IN_DURATION) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(number, "scale", Vector2.ONE, SETTLE_DURATION) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT).set_delay(POP_IN_DURATION)
		tween.tween_property(number, "travelled:x", travel.x, LIFETIME) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(number, "travelled:y", travel.y, LIFETIME) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(number, "modulate:a", 0.0, FADE_DURATION) \
			.set_delay(LIFETIME - FADE_DURATION)
	tween.chain().tween_callback(number.queue_free)


## One number on the screen.
class Number extends Label:
	## Damage type, crit, hero bonus and over-time flag; empty for words.
	var kind: Array = []
	var entity_id: int = -1
	var amount: int = 0
	## Where it comes to rest, in the host's space.
	var rest: Rect2
	var tween: Tween
	## How far it has risen and drifted from `_start`.
	var travelled: Vector2 = Vector2.ZERO:
		set(value):
			travelled = value
			position = _start + value
	var _start: Vector2
	## The spot of the map it belongs to, and where that was on the screen last.
	var _on_map: Vector2
	var _seen_at: Vector2

	## Call once it stands where it appears: from then on it moves with the map
	## when the camera does.
	func hold_to_map() -> void:
		_start = position
		_seen_at = _start
		_on_map = get_viewport().get_canvas_transform().affine_inverse() * _start

	func _process(_delta: float) -> void:
		var at: Vector2 = get_viewport().get_canvas_transform() * _on_map
		if at == _seen_at:
			return
		_start += at - _seen_at
		rest.position += at - _seen_at
		_seen_at = at
		position = _start + travelled

	## Seconds since it appeared, in game time.
	func age() -> float:
		return tween.get_total_elapsed_time()


## Left of the number when the hero's bonus counted: a silver diamond for an elite, a
## bigger gold crown for a boss, as on the monsters themselves.
class BonusMark extends Node2D:
	const SIZE: float = 9.0
	const DIAMOND: Array[Vector2] = [Vector2(0, -6), Vector2(5, 0), Vector2(0, 6), Vector2(-5, 0)]
	const CROWN: Array[Vector2] = [Vector2(-9, 6), Vector2(-9, -5), Vector2(-4, 0), Vector2(0, -8),
			Vector2(4, 0), Vector2(9, -5), Vector2(9, 6)]
	var boss: bool = false

	func _draw() -> void:
		var batch := ShapeBatch.new()
		var color: Color = MonsterInstance.BOSS_BADGE_COLOR if boss else MonsterInstance.ELITE_BADGE_COLOR
		batch.polygon(PackedVector2Array(CROWN if boss else DIAMOND), color, 2.0, OUTLINE_COLOR)
		batch.flush(self)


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
