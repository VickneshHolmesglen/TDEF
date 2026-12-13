class_name TowerOverchargeGlow
extends Node2D

## Overcharge (backlog 2026-12-12): the glowing crown of a tower that fires
## at double rate. Added by TowerInstance.play_overcharge() at the crown.
##   - A hot gold halo pulses around the crown (additive, so it glows over
##     the 3D model and the painted ground alike).
##   - Sparks orbit the crown and short lightning crackles flick out of it.
##   - A ring around the halo empties as the overcharge runs out, so the
##     player sees how long the boost has left.
##   - It pops in with an overshoot and fades out over its last moments, then
##     frees itself.
## Reduce Motion: no pop, pulse, orbit or crackle; a steady halo and the
## timer ring only.
## spawn_note() puts a short rising note over a tower ("Ready in 12s").

const HALO_COLOR: Color = Color(1.0, 0.78, 0.3)
const CORE_COLOR: Color = Color(1.0, 0.97, 0.82)
const RING_COLOR: Color = Color(1.0, 0.86, 0.42, 0.95)
const RING_BACK_COLOR: Color = Color(0.25, 0.16, 0.05, 0.45)
const HALO_RADIUS: float = 24.0
const HALO_LAYERS: int = 5
const PULSE_HZ: float = 4.0
const PULSE_DEPTH: float = 0.14
const RING_RADIUS: float = 31.0
const RING_WIDTH: float = 3.5
const SPARK_COUNT: int = 5
const SPARK_ORBIT: float = 20.0
const SPARK_SPEED: float = 4.2  ## radians per second
const SPARK_RADIUS: float = 2.6
const CRACKLE_EVERY: float = 0.14
const CRACKLE_LENGTH: float = 30.0
const CRACKLE_WIDTH: float = 1.8
const POP_SECONDS: float = 0.26
const POP_PEAK: float = 1.25
const FADE_SECONDS: float = 0.45
## Rising note: rise in px and life in seconds.
const NOTE_RISE: float = 26.0
const NOTE_SECONDS: float = 1.1
const NOTE_FONT_SIZE: int = 17

## Seconds the overcharge lasts (set by setup()).
var duration: float = 5.0
var _age: float = 0.0
var _motion: bool = true
var _crackle: PackedVector2Array = PackedVector2Array()
var _crackle_timer: float = 0.0
var _rng := RandomNumberGenerator.new()


## Sets how long the glow lasts. Call before add_child().
## Example: glow.setup(5.0)
func setup(seconds: float) -> void:
	duration = maxf(seconds, 0.01)
	_motion = not ReduceMotion.enabled()
	_rng.seed = hash(get_instance_id())
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = additive


## Share of the overcharge still left (1 at the start, 0 at the end).
func remaining_fraction() -> float:
	return clampf(1.0 - _age / duration, 0.0, 1.0)


## Glow strength at the current age: pops in, holds, fades over the end.
func strength() -> float:
	return clampf((duration - _age) / FADE_SECONDS, 0.0, 1.0)


## Scale of the glow during the pop (1 after it, or always with Reduce Motion).
static func pop_scale(age: float, motion: bool) -> float:
	if not motion or age >= POP_SECONDS:
		return 1.0
	var t: float = age / POP_SECONDS
	if t < 0.6:
		return lerpf(0.4, POP_PEAK, t / 0.6)
	return lerpf(POP_PEAK, 1.0, (t - 0.6) / 0.4)


func _process(delta: float) -> void:
	_age += delta
	if _age >= duration:
		queue_free()
		return
	if _motion:
		_crackle_timer -= delta
		if _crackle_timer <= 0.0:
			_crackle_timer = CRACKLE_EVERY
			_crackle = _make_crackle()
	queue_redraw()


func _make_crackle() -> PackedVector2Array:
	var points := PackedVector2Array()
	var angle: float = _rng.randf() * TAU
	var steps: int = 4
	for i: int in steps + 1:
		var r: float = lerpf(HALO_RADIUS * 0.3, CRACKLE_LENGTH, float(i) / steps)
		var jitter: float = _rng.randf_range(-0.35, 0.35) if i > 0 else 0.0
		points.append(Vector2.from_angle(angle + jitter) * r)
	return points


func _draw() -> void:
	var s: float = strength()
	var k: float = pop_scale(_age, _motion)
	var pulse: float = 1.0 + (sin(_age * TAU * PULSE_HZ) * PULSE_DEPTH if _motion else 0.0)
	# Halo: soft stacked discs, faint and wide outside, hot in the middle.
	for i: int in HALO_LAYERS:
		var f: float = 1.0 - float(i) / HALO_LAYERS
		var c: Color = HALO_COLOR
		c.a = 0.12 * s
		draw_circle(Vector2.ZERO, HALO_RADIUS * f * pulse * k, c)
	var core: Color = CORE_COLOR
	core.a = 0.55 * s
	draw_circle(Vector2.ZERO, HALO_RADIUS * 0.28 * pulse * k, core)
	# Timer ring: dim full circle, bright arc for the time left (from 12 o'clock).
	var back: Color = RING_BACK_COLOR
	back.a *= s
	draw_arc(Vector2.ZERO, RING_RADIUS * k, 0.0, TAU, 40, back, RING_WIDTH, true)
	var ring: Color = RING_COLOR
	ring.a *= s
	var sweep: float = TAU * remaining_fraction()
	if sweep > 0.01:
		draw_arc(Vector2.ZERO, RING_RADIUS * k, -PI * 0.5, -PI * 0.5 + sweep, 40, ring, RING_WIDTH, true)
	if not _motion:
		return
	# Orbiting sparks with a two-dot trail.
	for i: int in SPARK_COUNT:
		var base_angle: float = TAU * i / SPARK_COUNT + _age * SPARK_SPEED
		for t: int in 3:
			var a: float = base_angle - t * 0.22
			var spark: Color = CORE_COLOR
			spark.a = s * (0.9 - t * 0.3)
			draw_circle(Vector2.from_angle(a) * SPARK_ORBIT * k, SPARK_RADIUS * (1.0 - t * 0.25), spark)
	if _crackle.size() >= 2:
		var bolt: Color = CORE_COLOR
		bolt.a = 0.85 * s * clampf(_crackle_timer / CRACKLE_EVERY, 0.0, 1.0)
		draw_polyline(_crackle, bolt, CRACKLE_WIDTH, true)


## Puts a short note (e.g. "Ready in 12s") over `host` at `at` (host-local);
## it rises and fades, then frees itself. Returns the label.
## Example: TowerOverchargeGlow.spawn_note(tower_vis, Vector2(0, -70), "Need 4g")
static func spawn_note(host: Node2D, at: Vector2, text: String, color: Color = Color(1.0, 0.9, 0.7)) -> Label:
	var note := Label.new()
	note.name = "OverchargeNote"
	note.text = text
	note.add_theme_font_size_override("font_size", NOTE_FONT_SIZE)
	note.add_theme_color_override("font_color", color)
	note.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.02, 0.95))
	note.add_theme_constant_override("outline_size", 5)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.z_index = 4
	host.add_child(note)
	note.size = note.get_minimum_size()
	note.position = at - Vector2(note.size.x * 0.5, note.size.y)
	var tween: Tween = note.create_tween().set_parallel(true)
	tween.tween_property(note, "position:y", note.position.y - NOTE_RISE, NOTE_SECONDS) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(note, "modulate:a", 0.0, NOTE_SECONDS * 0.4).set_delay(NOTE_SECONDS * 0.6)
	tween.chain().tween_callback(note.queue_free)
	return note
