class_name ChainLightningVfx
extends Node2D

## Chain lightning (backlog 2026-12-13): the crackling arcs a chaining shot
## draws from its first target to each monster it jumps to. Placed by
## MissionScene on tower_chain_arced, at the world origin of the dynamic
## visuals root, with the struck monsters' world positions. Each arc is a
## jagged bolt (wide soft glow under a bright white core) with twigs forking off
## it, re-jagged a few times a second, plus a spark flash on every struck monster; the whole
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
## Twigs: one per this many px of bolt, each this share of the bolt long.
const FORK_EVERY: float = 42.0
const FORK_MIN: float = 0.16
const FORK_MAX: float = 0.34
const FORK_MAX_PX: float = 62.0

var _points: PackedVector2Array = PackedVector2Array()
## One polyline per arc (between consecutive struck monsters), rebuilt on re-jag.
var _bolts: Array[PackedVector2Array] = []
var _forks: Array[PackedVector2Array] = []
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


## A jagged line from `a` to `b`: ends pinned, middles pushed sideways by up to
## `jitter` px (tapering to the ends so arcs meet cleanly).
## Example: ChainLightningVfx.jagged(Vector2.ZERO, Vector2(120, 0), 9.0)
static func jagged(a: Vector2, b: Vector2, jitter: float) -> PackedVector2Array:
	var steps: int = maxi(2, ceili(a.distance_to(b) / SEGMENT_LENGTH))
	var side: Vector2 = (b - a).normalized().orthogonal()
	var bolt := PackedVector2Array()
	for s: int in steps + 1:
		var t: float = float(s) / float(steps)
		bolt.append(a.lerp(b, t) + side * randf_range(-jitter, jitter) * sin(t * PI))
	return bolt


## The twigs forking off `bolt`: each starts on it, leans onward to one side and
## ends in the air; some split once more.
static func forks(bolt: PackedVector2Array) -> Array[PackedVector2Array]:
	var twigs: Array[PackedVector2Array] = []
	if bolt.size() < 3:
		return twigs
	var line: Vector2 = bolt[-1] - bolt[0]
	var count: int = maxi(1, roundi(line.length() / FORK_EVERY))
	for i: int in count:
		var root: Vector2 = bolt[clampi(roundi((float(i) + randf_range(0.2, 0.8)) / count * (bolt.size() - 1)), 1, bolt.size() - 2)]
		var turn: float = randf_range(0.45, 1.05) * (1.0 if (i + randi_range(0, 3)) % 2 == 0 else -1.0)
		var reach: Vector2 = (line * randf_range(FORK_MIN, FORK_MAX)).limit_length(FORK_MAX_PX).rotated(turn)
		var twig: PackedVector2Array = jagged(root, root + reach, JITTER * 0.6)
		twigs.append(twig)
		if randf() < 0.5:
			var knee: Vector2 = twig[twig.size() / 2]
			twigs.append(jagged(knee, knee + reach.rotated(-turn * 1.3) * 0.5, JITTER * 0.4))
	return twigs


## Draws twigs thinner than the bolt they leave, glow under core.
static func draw_forks(batch: ShapeBatch, twigs: Array[PackedVector2Array], glow: Color, core: Color) -> void:
	for twig: PackedVector2Array in twigs:
		batch.polyline(twig, glow, GLOW_WIDTH * 0.5)
		batch.polyline(twig, core, CORE_WIDTH * 0.55)


func _rejag() -> void:
	_bolts.clear()
	_forks.clear()
	for i: int in range(_points.size() - 1):
		var bolt: PackedVector2Array = jagged(_points[i], _points[i + 1], JITTER)
		_bolts.append(bolt)
		_forks.append_array(forks(bolt))


func _draw() -> void:
	var fade: float = 1.0 - clampf(_time / LIFETIME, 0.0, 1.0)
	var glow: Color = Color(_color, 0.45 * fade)
	var core: Color = Color(CORE_COLOR, fade)
	var batch := ShapeBatch.new()
	draw_forks(batch, _forks, glow, core)
	for bolt: PackedVector2Array in _bolts:
		batch.polyline(bolt, glow, GLOW_WIDTH)
		batch.polyline(bolt, core, CORE_WIDTH)
	if _painted:
		batch.flush(self)
		return
	# A spark flash on each monster the chain jumped to (not the first target:
	# its own impact burst already plays).
	var spark: float = SPARK_RADIUS * (0.6 + 0.4 * fade)
	for i: int in range(1, _points.size()):
		batch.circle(_points[i], spark, Color(_color, 0.5 * fade))
		batch.circle(_points[i], spark * 0.45, core)
	batch.flush(self)
