class_name SiegeSlamEffect
extends Node2D

## Siege breakers (2026-12-18): the impact when a monster's maul hits a tower.
## Jagged cracks snap out across the ground from the tower's foot and fade,
## a heavy TowerBuildDust ring rolls out, and stone chips knocked off the
## tower arc away from the blow (away from source_offset). Draws at its own
## origin: MissionScene adds it to the dynamic visuals at the tower's foot,
## so it outlives a tower the slam destroys. Frees itself when done.
## Example: var fx := SiegeSlamEffect.new(); root.add_child(fx); fx.position = foot; fx.setup(monster_pos - foot)

const LIFETIME: float = 0.9
const CRACKS: int = 6
const CRACK_LENGTH: float = 30.0
const CRACK_SEGMENTS: int = 3
const CRACK_SNAP_SECONDS: float = 0.08
const CHIPS: int = 7
const CHIP_SPEED: float = 150.0
const CHIP_UP: float = 170.0
const CHIP_GRAVITY: float = 620.0
## Ground squash, matching TowerBuildDust's ground plane.
const GROUND_SQUASH: float = 0.42
## Strength of the TowerBuildDust ring kicked up by the blow.
const DUST_STRENGTH: float = 1.25
const CRACK_COLOR: Color = Color(0.16, 0.12, 0.1)
const CRACK_EDGE: Color = Color(0.62, 0.55, 0.45)
const CHIP_COLOR: Color = Color(0.58, 0.55, 0.5)
const CHIP_SHADE: Color = Color(0.3, 0.27, 0.25)

## Painted reach: the cracks plus the dust they throw.
const PAINTED_REACH: float = 46.0

var _age: float = 0.0
var _painted: bool = false
## Each crack: polyline points in ground space (unsquashed, pixels).
var _cracks: Array[PackedVector2Array] = []
## Each chip: x, y = horizontal velocity; z = up speed scale.
var _chips: Array[Vector3] = []


## source_offset: where the blow came from, relative to this node (chips fly
## away from it). rng_seed varies the crack layout.
func setup(source_offset: Vector2, rng_seed: int = 0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed if rng_seed != 0 else randi()
	_cracks.clear()
	for i: int in CRACKS:
		var angle: float = TAU * float(i) / CRACKS + rng.randf_range(-0.35, 0.35)
		var points := PackedVector2Array([Vector2.ZERO])
		var length: float = CRACK_LENGTH * rng.randf_range(0.6, 1.0)
		for s: int in CRACK_SEGMENTS:
			var u: float = float(s + 1) / CRACK_SEGMENTS
			var bend: float = angle + rng.randf_range(-0.45, 0.45)
			points.append(points[s] + Vector2(cos(bend), sin(bend)) * length / CRACK_SEGMENTS * (1.2 - 0.4 * u))
		_cracks.append(points)
	_chips.clear()
	var away: Vector2 = -source_offset.normalized() if source_offset != Vector2.ZERO else Vector2.RIGHT
	for i: int in CHIPS:
		var dir: Vector2 = away.rotated(rng.randf_range(-1.1, 1.1))
		var speed: float = CHIP_SPEED * rng.randf_range(0.5, 1.0)
		_chips.append(Vector3(dir.x * speed, dir.y * speed * GROUND_SQUASH, rng.randf_range(0.6, 1.0)))
	_painted = PaintedVfx.play(self, &"Ground_Slam", Vector2.ZERO, PAINTED_REACH) != null
	if not _painted:
		var dust := TowerBuildDust.new()
		dust.name = "SlamDust"
		add_child(dust)
		dust.setup(DUST_STRENGTH, rng.randi())
	z_index = 1
	queue_redraw()


## 0..1 progress through the effect's life.
func progress() -> float:
	return clampf(_age / LIFETIME, 0.0, 1.0)


## Number of ground cracks drawn (for tests).
func crack_count() -> int:
	return _cracks.size()


## Number of stone chips thrown (for tests).
func chip_count() -> int:
	return _chips.size()


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if _painted:
		return
	var t: float = progress()
	var alpha: float = 1.0 - t * t
	var snap: float = clampf(_age / CRACK_SNAP_SECONDS, 0.0, 1.0)
	for crack: PackedVector2Array in _cracks:
		var shown: int = 1 + int(ceil(snap * (crack.size() - 1)))
		for i: int in shown - 1:
			var a := Vector2(crack[i].x, crack[i].y * GROUND_SQUASH)
			var b := Vector2(crack[i + 1].x, crack[i + 1].y * GROUND_SQUASH)
			var width: float = 3.2 * (1.0 - float(i) / crack.size())
			draw_line(a + Vector2(0.0, 1.0), b + Vector2(0.0, 1.0), Color(CRACK_EDGE, 0.5 * alpha), width + 1.5)
			draw_line(a, b, Color(CRACK_COLOR, 0.9 * alpha), width)
	for chip: Vector3 in _chips:
		var height: float = maxf(0.0, CHIP_UP * chip.z * _age - 0.5 * CHIP_GRAVITY * _age * _age)
		var p := Vector2(chip.x * _age, chip.y * _age - height)
		var size: float = 2.5 + 2.0 * chip.z
		draw_rect(Rect2(p - Vector2(size, size) * 0.5 + Vector2(0.8, 0.8), Vector2(size, size)), Color(CHIP_SHADE, alpha))
		draw_rect(Rect2(p - Vector2(size, size) * 0.5, Vector2(size, size)), Color(CHIP_COLOR, alpha))
