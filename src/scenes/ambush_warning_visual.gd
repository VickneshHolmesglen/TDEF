class_name AmbushWarningVisual
extends Node2D

## Mission events (2026-12-08): what the player sees of an announced ambush.
## Placed by MissionScene at the map-edge entry on GEventBus.ambush_announced;
## the rules live in AmbushGroups, this node only mirrors them.
##   1. Warning: a red ring pulses at the entry under a "!" badge, a countdown
##      arc runs down, and chevrons march along the run to the lane.
##   2. burst(): a red shock ring and dust as the pack breaks in, then free.
##   3. dismiss(): fades out (the ambush was called off), then free.
## Reduce Motion: no pulse or marching; the countdown and burst still play.

const BURST_SECONDS: float = 0.7
const DISMISS_SECONDS: float = 0.3
const CHEVRON_SPACING: float = 30.0
## Room the badge keeps from panels and the screen's edge (px).
const BADGE_ROOM: float = 34.0
const RED: Color = Color(0.92, 0.2, 0.16)
const EMBER: Color = Color(1.0, 0.55, 0.2)
const OUTLINE: Color = Color(0.12, 0.05, 0.04)

enum State { WARNING, BURST, DISMISSED }

var _state: State = State.WARNING
var _points: PackedVector2Array = PackedVector2Array()
var _warning_seconds: float = 5.0
var _time: float = 0.0
var _end_time: float = 0.0
var _still: bool = false
## HUD panels the badge must not hide under.
var _panels: Array[Control] = []


## Starts the warning. `local_points` is the run in this node's space (entry
## first at the origin, the lane cell last); `warning_seconds` matches
## AmbushGroups.WARNING_SECONDS.
## Example: fx.setup(points, 5.0)
func setup(local_points: PackedVector2Array, warning_seconds: float, panels: Array[Control] = []) -> void:
	_panels = panels
	_points = local_points
	_warning_seconds = maxf(warning_seconds, 0.1)
	_still = ReduceMotion.enabled()
	z_index = 5
	queue_redraw()


## Plays the break-in burst, then frees the node.
func burst() -> void:
	if _state != State.WARNING:
		return
	_state = State.BURST
	_end_time = 0.0


## Fades the warning out, then frees the node.
func dismiss() -> void:
	if _state != State.WARNING:
		return
	_state = State.DISMISSED
	_end_time = 0.0


## 0..1 share of the warning left (1 when announced).
func get_time_fraction() -> float:
	return clampf(1.0 - _time / _warning_seconds, 0.0, 1.0)


func _process(delta: float) -> void:
	_time += delta
	if _state != State.WARNING:
		_end_time += delta
		var span: float = BURST_SECONDS if _state == State.BURST else DISMISS_SECONDS
		if _end_time >= span:
			queue_free()
			return
	queue_redraw()


func _draw() -> void:
	var batch := ShapeBatch.new()
	match _state:
		State.WARNING:
			_draw_warning(batch, 1.0)
		State.DISMISSED:
			_draw_warning(batch, 1.0 - _end_time / DISMISS_SECONDS)
		State.BURST:
			_draw_burst(batch, _end_time / BURST_SECONDS)
	batch.flush(self)


func _draw_warning(batch: ShapeBatch, alpha: float) -> void:
	_draw_chevrons(batch, alpha)
	var pulse: float = 0.0 if _still else fmod(_time, 0.8) / 0.8
	batch.ellipse(Vector2.ZERO, Vector2(22.0, 22.0), Color(RED, 0.22 * alpha), 40)
	batch.arc(Vector2.ZERO, Vector2.ONE * (22.0 + 18.0 * pulse), 0.0, TAU, 40, Color(RED, 0.7 * (1.0 - pulse) * alpha), 3.0)
	batch.arc(Vector2.ZERO, Vector2(28.0, 28.0), -PI / 2.0, -PI / 2.0 + TAU * get_time_fraction(), 40, Color(EMBER, 0.95 * alpha), 4.0)
	var bob: float = 0.0 if _still else 3.0 * sin(_time * 6.0)
	var usual := Vector2(0.0, -52.0)
	var badge: Vector2 = _badge_spot(usual)
	if not badge.is_equal_approx(usual):  # the ring at the entry is hidden too
		batch.arc(badge + Vector2(0.0, bob), Vector2(19.0, 19.0), -PI / 2.0, -PI / 2.0 + TAU * get_time_fraction(), 40,
				Color(EMBER, 0.95 * alpha), 4.0)
	_draw_badge(batch, badge + Vector2(0.0, bob), alpha)


## Where the badge goes: at `usual`, or beside the HUD panel that would hide it.
func _badge_spot(usual: Vector2) -> Vector2:
	var on_screen: Transform2D = get_global_transform_with_canvas()
	var covers: Array[Rect2] = []
	for panel: Control in _panels:
		if is_instance_valid(panel) and panel.is_visible_in_tree():
			covers.append(panel.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, panel.size))
	var wanted: Vector2 = on_screen * usual
	var seen: Vector2 = clear_spot(wanted, covers, get_viewport_rect())
	return usual if seen == wanted else on_screen.affine_inverse() * seen


## `wanted` (screen px) moved inside `screen` and sideways out of `panels`, toward
## the middle of the screen.
## Example: clear_spot(Vector2(1200, 60), [Rect2(1128, 8, 144, 200)], Rect2(0, 0, 1280, 720)) == Vector2(1094, 60)
static func clear_spot(wanted: Vector2, panels: Array[Rect2], screen: Rect2) -> Vector2:
	var inside: Rect2 = screen.grow(-BADGE_ROOM)
	var spot: Vector2 = wanted.clamp(inside.position, inside.end)
	for panel: Rect2 in panels:
		var taken: Rect2 = panel.grow(BADGE_ROOM)
		if taken.has_point(spot):
			spot.x = taken.position.x if panel.get_center().x > screen.get_center().x else taken.end.x
	return spot


## Chevrons along the run, pointing at the lane, marching toward it.
func _draw_chevrons(batch: ShapeBatch, alpha: float) -> void:
	var march: float = 0.0 if _still else fmod(_time * 40.0, CHEVRON_SPACING)
	for i: int in range(_points.size() - 1):
		var a: Vector2 = _points[i]
		var b: Vector2 = _points[i + 1]
		var seg: float = a.distance_to(b)
		if seg <= 0.001:
			continue
		var dir: Vector2 = (b - a) / seg
		var side: Vector2 = dir.orthogonal()
		var d: float = march
		while d < seg:
			var tip: Vector2 = a + dir * d
			var pts := PackedVector2Array([tip - dir * 9.0 + side * 9.0, tip, tip - dir * 9.0 - side * 9.0])
			batch.polyline(pts, Color(OUTLINE, 0.6 * alpha), 6.0)
			batch.polyline(pts, Color(RED, 0.9 * alpha), 3.5)
			d += CHEVRON_SPACING


## A round red badge with a white "!".
func _draw_badge(batch: ShapeBatch, center: Vector2, alpha: float) -> void:
	batch.ellipse(center, Vector2(15.0, 15.0), Color(OUTLINE, alpha), 32)
	batch.ellipse(center, Vector2(13.0, 13.0), Color(RED, alpha), 32)
	batch.line(center + Vector2(0.0, -8.0), center + Vector2(0.0, 2.0), Color(1, 1, 1, alpha), 4.0)
	batch.circle(center + Vector2(0.0, 7.0), 2.4, Color(1, 1, 1, alpha))


func _draw_burst(batch: ShapeBatch, k: float) -> void:
	var fade: float = 1.0 - k
	batch.arc(Vector2.ZERO, Vector2.ONE * (20.0 + 60.0 * k), 0.0, TAU, 48, Color(RED, 0.9 * fade), 5.0 * fade + 1.0)
	batch.arc(Vector2.ZERO, Vector2.ONE * (12.0 + 36.0 * k), 0.0, TAU, 40, Color(0.85, 0.78, 0.62, 0.7 * fade), 3.0)
	for i: int in range(8):
		var dir: Vector2 = Vector2.from_angle(TAU * float(i) / 8.0)
		batch.line(dir * (18.0 + 30.0 * k), dir * (28.0 + 46.0 * k), Color(EMBER, fade), 3.0)
