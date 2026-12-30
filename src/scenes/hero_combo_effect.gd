class_name HeroComboEffect
extends Node2D

## The hero's basic attack reaching its target (three-hit combo, 2026-12-23):
## the two sweeps throw a hammer-wind crescent, mirrored between them, that
## flies to the target and bursts; the slam splits the ground all the way there
## and lifts a shock ring as wide as its splash. Placed by MissionScene on
## GEventBus.hero_combo_struck, with its origin at the target's feet. The damage
## has already landed: this only shows it. Frees itself. Reduce Motion: the
## crescents and the crack appear in place and fade.

const FLIGHT_SECONDS: float = 0.1
const FADE_SECONDS: float = 0.2
const SLAM_CRACK_SECONDS: float = 0.09
const SLAM_FADE_SECONDS: float = 0.5
const CRESCENT_RADIUS: float = 24.0
const CRESCENT_THICKNESS: float = 9.0
const CRESCENT_SEGMENTS: int = 12
## Height above the feet that the sweeps fly at.
const CHEST_PX: float = 22.0
## Ground ellipse: the camera looks down at the lane at an angle.
const GROUND_SQUASH: float = 0.6
const WAVE_COLOR: Color = Color(1.0, 0.96, 0.82)
const WAVE_EDGE_COLOR: Color = Color(0.95, 0.66, 0.22)
const CRACK_COLOR: Color = Color(0.2, 0.13, 0.08)
const CRACK_SEGMENTS: int = 7
const CHIP_COUNT: int = 9
const PAINTED_SLASH_PX: float = 36.0

var _step: int = 0
var _from: Vector2 = Vector2.ZERO
var _splash_radius: float = 64.0
var _time: float = 0.0
var _painted: bool = false
var _crack: PackedVector2Array = PackedVector2Array()
var _chips: Array[Vector2] = []


## step: 0-2. from: the hero's feet, relative to this node. splash_radius: how
## far the slam's shockwave reaches (px).
## Example: fx.setup(2, hero_feet - target_feet, 64.0)
func setup(step: int, from: Vector2, splash_radius: float) -> void:
	_step = step
	_from = from
	_splash_radius = splash_radius
	z_index = 2
	if _is_slam():
		var side: Vector2 = from.orthogonal().normalized()
		for i: int in CRACK_SEGMENTS + 1:
			var jag: float = 0.0 if i == 0 or i == CRACK_SEGMENTS else randf_range(-6.0, 6.0)
			_crack.append(from.lerp(Vector2.ZERO, 0.12 + 0.88 * float(i) / CRACK_SEGMENTS) + side * jag)
		for i: int in CHIP_COUNT:
			_chips.append(Vector2.from_angle(TAU * (float(i) + randf_range(-0.3, 0.3)) / CHIP_COUNT)
					* randf_range(0.55, 1.0))


## Seconds until it frees itself.
func lifetime() -> float:
	return SLAM_CRACK_SECONDS + SLAM_FADE_SECONDS if _is_slam() else FLIGHT_SECONDS + FADE_SECONDS


func _is_slam() -> bool:
	return _step == 2


func _process(delta: float) -> void:
	var arrival: float = SLAM_CRACK_SECONDS if _is_slam() else FLIGHT_SECONDS
	var arrives: bool = _time < arrival and _time + delta >= arrival
	_time += delta
	if arrives and _is_slam():
		_painted = PaintedVfx.play(get_parent(), &"Ground_Slam", position, _splash_radius, Color.WHITE, 0.0, z_index) != null
	elif arrives:
		_painted = PaintedVfx.play(get_parent(), &"Slash", position - Vector2(0.0, CHEST_PX), PAINTED_SLASH_PX, WAVE_COLOR,
				(-_from).angle() + PI * 0.5 + (0.45 if _step == 0 else -0.45), z_index) != null
	if _time >= lifetime():
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if _is_slam():
		_draw_slam()
	else:
		_draw_sweep()


func _draw_sweep() -> void:
	if _painted:
		return
	var up := Vector2(0.0, -CHEST_PX)
	var flight: float = 1.0 if ReduceMotion.enabled() else clampf(_time / FLIGHT_SECONDS, 0.0, 1.0)
	var fade: float = 1.0 - clampf((_time - FLIGHT_SECONDS) / FADE_SECONDS, 0.0, 1.0)
	var heading: float = (-_from).angle()
	# The two sweeps mirror each other: one leads with its left tip, one with its right.
	var tilt: float = 0.45 if _step == 0 else -0.45
	var at: Vector2 = _from.lerp(Vector2.ZERO, 0.15 + 0.85 * flight) + up
	var size: float = 0.7 + 0.5 * flight + 0.25 * (1.0 - fade)
	_draw_crescent(at, heading + tilt, size * 1.12, 1.5, Color(WAVE_EDGE_COLOR, 0.85 * fade))
	_draw_crescent(at, heading + tilt, size, 0.0, Color(WAVE_COLOR, 0.95 * fade))
	if flight >= 1.0:
		var burst: float = 1.0 - fade
		for i: int in 5:
			var ray := Vector2.from_angle(heading + tilt + (float(i) - 2.0) * 0.5)
			draw_line(up + ray * (8.0 + 18.0 * burst), up + ray * (16.0 + 26.0 * burst),
					Color(WAVE_COLOR, fade), 3.0 * fade + 0.5, true)


## A crescent moon bulging along `heading`; grow widens it (the outline pass).
func _draw_crescent(at: Vector2, heading: float, size: float, grow: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i: int in CRESCENT_SEGMENTS + 1:
		var angle: float = lerpf(-1.25, 1.25, float(i) / CRESCENT_SEGMENTS)
		points.append(at + Vector2.from_angle(heading + angle) * (CRESCENT_RADIUS * size + grow))
	for i: int in range(CRESCENT_SEGMENTS - 1, 0, -1):
		var share: float = float(i) / CRESCENT_SEGMENTS
		var angle: float = lerpf(-1.25, 1.25, share)
		var inner: float = CRESCENT_RADIUS * size - CRESCENT_THICKNESS * size * sin(PI * share) - grow
		points.append(at + Vector2.from_angle(heading + angle) * inner)
	draw_colored_polygon(points, color)


func _draw_slam() -> void:
	var run: float = 1.0 if ReduceMotion.enabled() else clampf(_time / SLAM_CRACK_SECONDS, 0.0, 1.0)
	var after: float = clampf((_time - SLAM_CRACK_SECONDS) / SLAM_FADE_SECONDS, 0.0, 1.0)
	var fade: float = 1.0 - after * after
	var reached: int = maxi(1, ceili(run * CRACK_SEGMENTS))
	for i: int in reached:
		var width: float = lerpf(2.0, 5.5, float(i) / CRACK_SEGMENTS)
		draw_line(_crack[i], _crack[i + 1], Color(WAVE_EDGE_COLOR, 0.8 * fade * (1.0 - after)), width + 3.0, true)
		draw_line(_crack[i], _crack[i + 1], Color(CRACK_COLOR, 0.9 * fade), width, true)
	if run < 1.0:
		return
	var grown: float = 1.0 if ReduceMotion.enabled() else 1.0 - pow(1.0 - after, 3.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, GROUND_SQUASH))
	var radius: float = _splash_radius * lerpf(0.25, 1.0, grown)
	if not _painted:
		draw_circle(Vector2.ZERO, radius, Color(WAVE_EDGE_COLOR, 0.28 * (1.0 - after)))
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 40, Color(WAVE_EDGE_COLOR, 0.9 * fade), 7.0 * (1.0 - after) + 2.0, true)
	draw_arc(Vector2.ZERO, radius - 2.0, 0.0, TAU, 40, Color(WAVE_COLOR, 0.9 * fade), 3.0 * (1.0 - after) + 1.0, true)
	draw_set_transform(Vector2.ZERO)
	if _painted:
		return
	for chip: Vector2 in _chips:
		var reach: Vector2 = chip * Vector2(1.0, GROUND_SQUASH) * _splash_radius * grown
		var hop: float = sin(PI * minf(after * 1.6, 1.0)) * 26.0 * chip.length()
		draw_circle(reach - Vector2(0.0, hop), 3.5 * chip.length() * fade + 0.5, Color(CRACK_COLOR.lightened(0.25), fade))
