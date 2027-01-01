class_name AttackGroundMark
extends RefCounted

## Red ground markings that warn of a boss attack (2026-12-23, Queue "Boss
## attack warnings"). Stateless drawing helpers called from
## MonsterInstance._draw(); every point is in that canvas item's local space.
##   - Slam zone: the whole reach circle tinted red, with a hotter disc growing
##     from the boss to the edge. When it touches the edge the blow lands.
##   - Tower mark: a flat target ring at the foot of the tower about to be hit,
##     filling up, with four arrows closing in. Red burst when the blow lands,
##     a grey broken ring when a stun stops it.
##   - Charge lane: the stretch of route a charging boss will cover, filling
##     toward an arrowhead at its end.
## Shape and fill carry the timing, so colour is never the only cue.
##
## Usage: AttackGroundMark.draw_tower_mark(self, offset, 0.5, 1.0)

const MARK_COLOR: Color = Color(0.93, 0.16, 0.1)
const HOT_COLOR: Color = Color(1.0, 0.45, 0.2)
const DARK_COLOR: Color = Color(0.2, 0.02, 0.01)
const BROKEN_COLOR: Color = Color(0.8, 0.8, 0.8)
const TOWER_MARK_RADIUS: float = 58.0
## Vertical squash so the tower mark lies flat, like TowerSelectionRing.
const TOWER_MARK_SQUASH: float = 0.55
const LANE_WIDTH: float = 44.0
## Ground cracks in a Wrath zone.
const WRATH_CRACKS: int = 9
## Where the cracks begin, as a share of the zone's radius (clear of the boss).
const WRATH_CRACK_START: float = 0.32


static func _mark() -> Color:
	return ColorblindColors.of(ColorblindColors.MARKS, &"danger", MARK_COLOR)


static func _hot() -> Color:
	return ColorblindColors.of(ColorblindColors.MARKS, &"danger_hot", HOT_COLOR)


## The reach circle of a boss's blow at the Hero, filling from its centre.
static func draw_slam_zone(canvas: CanvasItem, center: Vector2, radius: float, progress: float) -> void:
	canvas.draw_circle(center, radius, Color(_mark(), 0.14), true, -1.0, true)
	var grown: float = radius * clampf(progress, 0.0, 1.0)
	if grown > 1.0:
		canvas.draw_circle(center, grown, Color(_mark(), 0.2), true, -1.0, true)
		canvas.draw_arc(center, grown, 0.0, TAU, 64, Color(_hot(), 0.8), 3.0, true)


## Boss Wrath: a tinted circle with glowing cracks racing out from the boss to a
## heavy edge as the smash nears. `pulse` is 0..1. No hot disc and no cracks
## near the middle: this layer draws over the 3D boss standing there.
static func draw_wrath_zone(canvas: CanvasItem, radius: float, progress: float, pulse: float) -> void:
	var t: float = clampf(progress, 0.0, 1.0)
	var reach: float = radius * lerpf(WRATH_CRACK_START + 0.08, 1.0, t)
	canvas.draw_circle(Vector2.ZERO, radius, Color(_mark(), 0.13), true, -1.0, true)
	canvas.draw_arc(Vector2.ZERO, reach, 0.0, TAU, 96, Color(_hot(), 0.8), 3.0, true)
	_draw_wrath_cracks(canvas, radius, reach, 1.0, 0.7 + 0.3 * pulse)
	canvas.draw_arc(Vector2.ZERO, radius, 0.0, TAU, 96, Color(DARK_COLOR, 0.75), 11.0, true)
	canvas.draw_arc(Vector2.ZERO, radius, 0.0, TAU, 96, _mark().lerp(_hot(), pulse), 5.0, true)


## How the Wrath ended; `fade` runs 1 -> 0. Landed: the cracks stay lit while a
## shock ring leaves the circle. Broken: the edge falls apart in grey pieces.
static func draw_wrath_outcome(canvas: CanvasItem, radius: float, landed: bool, fade: float) -> void:
	if landed:
		canvas.draw_circle(Vector2.ZERO, radius, Color(_hot(), 0.4 * fade * fade), true, -1.0, true)
		_draw_wrath_cracks(canvas, radius, radius, fade, 1.0)
		canvas.draw_arc(Vector2.ZERO, radius * (0.55 + 0.7 * (1.0 - fade)), 0.0, TAU, 96,
				Color(1.0, 0.8, 0.5, fade), 18.0 * fade + 2.0, true)
		return
	for i: int in 8:
		var a: float = TAU * float(i) / 8.0
		var drift: Vector2 = Vector2.from_angle(a + TAU / 16.0) * 34.0 * (1.0 - fade)
		canvas.draw_arc(drift, radius, a + 0.08, a + TAU / 8.0 - 0.08, 14, Color(BROKEN_COLOR, fade), 7.0, true)


## Jagged ground cracks from the boss's feet out to `reach`: a dark gash with a
## molten core.
static func _draw_wrath_cracks(canvas: CanvasItem, radius: float, reach: float, alpha: float, heat: float) -> void:
	for i: int in WRATH_CRACKS:
		var line := PackedVector2Array()
		var angle: float = TAU * (float(i) + 0.25 * sin(float(i) * 2.3)) / float(WRATH_CRACKS)
		for s: int in 6:
			var bend: float = 0.13 * sin(float(i * 7 + s * 5)) if s > 0 else 0.0
			line.append(Vector2.from_angle(angle + bend) \
					* lerpf(radius * WRATH_CRACK_START, reach, float(s) / 5.0))
		canvas.draw_polyline(line, Color(DARK_COLOR, 0.85 * alpha), 10.0, true)
		canvas.draw_polyline(line, Color(1.0, 0.62, 0.2, heat * alpha), 3.5, true)


## The target ring at the foot of the threatened tower. `pulse` is 0..1.
static func draw_tower_mark(canvas: CanvasItem, foot: Vector2, progress: float, pulse: float) -> void:
	var t: float = clampf(progress, 0.0, 1.0)
	var r: float = TOWER_MARK_RADIUS
	canvas.draw_set_transform(foot, 0.0, Vector2(1.0, TOWER_MARK_SQUASH))
	canvas.draw_circle(Vector2.ZERO, r, Color(_mark(), 0.22 + 0.1 * pulse), true, -1.0, true)
	if t > 0.02:
		canvas.draw_circle(Vector2.ZERO, r * t, Color(_mark(), 0.35), true, -1.0, true)
	canvas.draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, Color(DARK_COLOR, 0.7), 8.0, true)
	canvas.draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, _mark().lerp(_hot(), pulse), 4.0, true)
	# Four arrows close in on the tower as the blow nears.
	var tip: float = lerpf(r * 1.45, r * 0.95, t)
	for i: int in 4:
		var dir: Vector2 = Vector2.from_angle(TAU * (float(i) + 0.5) / 4.0)
		var side: Vector2 = dir.orthogonal() * 13.0
		var arrow := PackedVector2Array([dir * tip, dir * (tip + 20.0) + side, dir * (tip + 20.0) - side])
		canvas.draw_colored_polygon(arrow, _hot())
		arrow.append(arrow[0])
		canvas.draw_polyline(arrow, Color(DARK_COLOR, 0.8), 2.0, true)
	canvas.draw_set_transform(Vector2.ZERO)


## How the blow ended; `fade` runs 1 -> 0.
static func draw_tower_mark_outcome(canvas: CanvasItem, foot: Vector2, landed: bool, fade: float) -> void:
	canvas.draw_set_transform(foot, 0.0, Vector2(1.0, TOWER_MARK_SQUASH))
	if landed:
		var r: float = TOWER_MARK_RADIUS * (1.0 + 0.35 * (1.0 - fade))
		canvas.draw_circle(Vector2.ZERO, r, Color(_hot(), 0.45 * fade), true, -1.0, true)
		canvas.draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, Color(_hot(), fade), 6.0 * fade + 1.0, true)
	else:
		# Four ring pieces drift apart: the slam was broken.
		for i: int in 4:
			var a: float = TAU * float(i) / 4.0
			var drift: Vector2 = Vector2.from_angle(a + TAU / 8.0) * 18.0 * (1.0 - fade)
			canvas.draw_arc(drift, TOWER_MARK_RADIUS, a + 0.15, a + TAU / 4.0 - 0.15, 12,
					Color(BROKEN_COLOR, fade), 5.0, true)
	canvas.draw_set_transform(Vector2.ZERO)


## The first `fraction` of a polyline by length.
## Example: partial_line([(0,0), (10,0)], 0.5) -> [(0,0), (5,0)]
static func partial_line(points: PackedVector2Array, fraction: float) -> PackedVector2Array:
	var total: float = 0.0
	for i: int in range(1, points.size()):
		total += points[i - 1].distance_to(points[i])
	var left: float = total * clampf(fraction, 0.0, 1.0)
	var result := PackedVector2Array()
	if points.is_empty():
		return result
	result.append(points[0])
	for i: int in range(1, points.size()):
		if left <= 0.0:
			break
		result.append(points[i - 1].move_toward(points[i], left))
		left -= points[i - 1].distance_to(points[i])
	return result


## A lane-wide strip along `points` as one outline, so corners don't double up.
static func _draw_strip(canvas: CanvasItem, points: PackedVector2Array, fill: Color, edge: Color) -> void:
	if points.size() < 2:
		return
	for strip: PackedVector2Array in Geometry2D.offset_polyline(
			points, LANE_WIDTH * 0.5, Geometry2D.JOIN_ROUND, Geometry2D.END_BUTT):
		if Geometry2D.triangulate_polygon(strip).is_empty():
			continue  # too short to have an area yet
		canvas.draw_colored_polygon(strip, fill)
		if edge.a > 0.0:
			strip.append(strip[0])
			canvas.draw_polyline(strip, edge, 2.0, true)


## The route a charging boss will cover, filling toward its end.
static func draw_charge_lane(canvas: CanvasItem, points: PackedVector2Array, progress: float) -> void:
	if points.size() < 2:
		return
	_draw_strip(canvas, points, Color(_mark(), 0.28), Color(_hot(), 0.9))
	_draw_strip(canvas, partial_line(points, progress), Color(_mark(), 0.4), Color.TRANSPARENT)
	var end: Vector2 = points[points.size() - 1]
	var dir: Vector2 = points[points.size() - 2].direction_to(end)
	var side: Vector2 = dir.orthogonal() * LANE_WIDTH * 0.75
	canvas.draw_colored_polygon(PackedVector2Array([end + side, end + dir * LANE_WIDTH * 0.7, end - side]),
			Color(_hot(), 0.45 + 0.45 * clampf(progress, 0.0, 1.0)))
