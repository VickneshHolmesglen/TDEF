class_name TowerBuildDust
extends Node2D

## Tower build animation (2026-12-10): the dust kicked up when a tower piece
## lands. A ring of soft puffs rolls outward along the ground (squashed to
## the ground plane), swells and fades, with a few grit specks hopping out.
## Draws at its own origin: TowerInstance adds it at the tower's foot.
## strength scales the ring (1.0 for the base, smaller for shaft and crown).
## Frees itself when done.
## Example: var dust := TowerBuildDust.new(); tower.add_child(dust); dust.setup(1.0)

const LIFETIME: float = 0.6
const PUFFS: int = 9
const START_RADIUS: float = 14.0
const END_RADIUS: float = 46.0
const PUFF_START: float = 9.0
const PUFF_END: float = 16.0
## Ground squash: the ring lies on the ground plane seen at the camera tilt.
const GROUND_SQUASH: float = 0.42
const GRIT: int = 6
const GRIT_UP: float = 110.0
const GRIT_GRAVITY: float = 520.0
const DUST_COLOR: Color = Color(0.8, 0.72, 0.6)
const DUST_SHADE: Color = Color(0.55, 0.47, 0.38)
const GRIT_COLOR: Color = Color(0.36, 0.3, 0.24)

var _strength: float = 1.0
var _age: float = 0.0
var _angles: PackedFloat32Array = PackedFloat32Array()
var _grit: Array[Vector2] = []  # x: angle, y: launch speed scale


## strength: 1.0 for the base landing, lower for lighter pieces.
## rng_seed varies the puff layout between landings.
func setup(strength: float, rng_seed: int = 0) -> void:
	_strength = clampf(strength, 0.2, 1.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	_angles.resize(PUFFS)
	for i: int in PUFFS:
		_angles[i] = TAU * float(i) / PUFFS + rng.randf_range(-0.25, 0.25)
	_grit.clear()
	for i: int in GRIT:
		_grit.append(Vector2(rng.randf_range(0.0, TAU), rng.randf_range(0.6, 1.0)))
	z_index = 1
	queue_redraw()


## 0..1 progress through the puff's life.
func progress() -> float:
	return clampf(_age / LIFETIME, 0.0, 1.0)


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t: float = progress()
	var ease_out: float = 1.0 - pow(1.0 - t, 3.0)
	var alpha: float = (1.0 - t) * (1.0 - t)
	var radius: float = lerpf(START_RADIUS, END_RADIUS, ease_out) * _strength
	var puff: float = lerpf(PUFF_START, PUFF_END, ease_out) * sqrt(_strength)
	# Back half first so the front puffs overlap it.
	for pass_front: bool in [false, true]:
		for a: float in _angles:
			var front: bool = sin(a) >= 0.0
			if front != pass_front:
				continue
			var c := Vector2(cos(a) * radius, sin(a) * radius * GROUND_SQUASH - puff * 0.3 * ease_out)
			draw_circle(c + Vector2(0.0, puff * 0.25), puff, Color(DUST_SHADE, 0.55 * alpha))
			draw_circle(c, puff * 0.9, Color(DUST_COLOR, 0.8 * alpha))
	var grit_t: float = _age
	for g: Vector2 in _grit:
		var speed: float = GRIT_UP * g.y * _strength
		var out: float = END_RADIUS * 0.9 * ease_out * g.y * _strength
		var height: float = maxf(0.0, speed * grit_t - 0.5 * GRIT_GRAVITY * grit_t * grit_t)
		var p := Vector2(cos(g.x) * out, sin(g.x) * out * GROUND_SQUASH - height)
		draw_rect(Rect2(p - Vector2(1.5, 1.5), Vector2(3.0, 3.0)), Color(GRIT_COLOR, alpha))
