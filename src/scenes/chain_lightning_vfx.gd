class_name ChainLightningVfx
extends Node2D

## Chain lightning (backlog 2026-12-13): the crackling arcs a chaining shot
## draws from its first target to each monster it jumps to. Placed by
## MissionScene on tower_chain_arced, at the world origin of the dynamic
## visuals root, with the struck monsters' world positions. Each arc is a
## jagged bolt (wide soft glow under a bright white core) that re-jags a few
## times a second, plus a spark flash on every struck monster; the whole
## effect fades out and frees itself after LIFETIME.
## Reduce Motion: the bolt is jagged once and never flickers.
##
## [codeblock]
## var fx := ChainLightningVfx.new()
## root.add_child(fx)
## fx.setup(PackedVector2Array([a, b, c]), Color(0.95, 0.9, 0.35))
## [/codeblock]

const LIFETIME: float = 0.32          ## seconds the arcs stay on screen
const SEGMENT_LENGTH: float = 14.0    ## world px between jag points along an arc
const JITTER: float = 9.0             ## world px, max sideways offset of a jag point
const REJAG_INTERVAL: float = 0.05    ## seconds between re-jags (the flicker)
const GLOW_WIDTH: float = 12.0
const CORE_WIDTH: float = 3.4
const SPARK_RADIUS: float = 13.0
const CORE_COLOR: Color = Color(1.0, 1.0, 0.94)

var _points: PackedVector2Array = PackedVector2Array()
## One polyline per arc (between consecutive struck monsters), rebuilt on re-jag.
var _bolts: Array[PackedVector2Array] = []
var _color: Color = Color(0.95, 0.9, 0.35)
var _time: float = 0.0
var _since_jag: float = 0.0
var _still: bool = false
var _painted: bool = false


## Starts the effect. points: world positions of the struck monsters in hit
## order (at least two for any arc to show). color: the weapon's element tint.
func setup(points: PackedVector2Array, color: Color) -> void:
	_points = points
	_color = color
	_still = ReduceMotion.enabled()
	z_index = 5
	for i: int in range(1, _points.size()):
		_painted = PaintedVfx.play(get_parent(), &"Lightning_Impact", _points[i] + position, SPARK_RADIUS * 2.5,
				Color.WHITE, 0.0, z_index) != null
	_rejag()


## Number of arcs drawn (one per jump).
func get_arc_count() -> int:
	return _bolts.size()


## The jagged polyline of arc `index` (its first and last points are the two
## monsters it links).
func get_bolt(index: int) -> PackedVector2Array:
	return _bolts[index]


func _process(delta: float) -> void:
	_time += delta
	if _time >= LIFETIME:
		queue_free()
		return
	_since_jag += delta
	if not _still and _since_jag >= REJAG_INTERVAL:
		_since_jag = 0.0
		_rejag()
	queue_redraw()


## Rebuilds every arc's jag points: ends pinned on the monsters, middles
## pushed sideways by up to JITTER (tapering to the ends so arcs meet cleanly).
func _rejag() -> void:
	_bolts.clear()
	for i: int in range(_points.size() - 1):
		var a: Vector2 = _points[i]
		var b: Vector2 = _points[i + 1]
		var steps: int = maxi(2, ceili(a.distance_to(b) / SEGMENT_LENGTH))
		var side: Vector2 = (b - a).normalized().orthogonal()
		var bolt := PackedVector2Array()
		for s: int in steps + 1:
			var t: float = float(s) / float(steps)
			var taper: float = sin(t * PI)
			bolt.append(a.lerp(b, t) + side * randf_range(-JITTER, JITTER) * taper)
		_bolts.append(bolt)


func _draw() -> void:
	var fade: float = 1.0 - clampf(_time / LIFETIME, 0.0, 1.0)
	var glow: Color = Color(_color, 0.45 * fade)
	var core: Color = Color(CORE_COLOR, fade)
	for bolt: PackedVector2Array in _bolts:
		draw_polyline(bolt, glow, GLOW_WIDTH, true)
		draw_polyline(bolt, core, CORE_WIDTH, true)
	if _painted:
		return
	# A spark flash on each monster the chain jumped to (not the first target:
	# its own impact burst already plays).
	var spark: float = SPARK_RADIUS * (0.6 + 0.4 * fade)
	for i: int in range(1, _points.size()):
		draw_circle(_points[i], spark, Color(_color, 0.5 * fade))
		draw_circle(_points[i], spark * 0.45, core)
