class_name TowerRepairSparks
extends Node2D

## One hammer blow on a tower under repair (GDD hero.md Rule 26d): a white-hot
## star where it lands, sparks that arc out toward the hero, and a green glint
## rising up the tower. The blow that finishes the job adds a ring.
## Reduce Motion: the star and the ring only, holding still. Frees itself.
##
## Example: var fx := TowerRepairSparks.new(); root.add_child(fx); fx.setup(hero_pos - tower_pos, false)

const LIFETIME: float = 0.5
const STAR_SECONDS: float = 0.12
const SPARKS: int = 9
const SPARK_SPEED: float = 130.0
const SPARK_UP: float = 120.0
const GRAVITY: float = 520.0
## Where the hammer meets the tower: this far toward the hero, and up.
const HIT_REACH: float = 20.0
const HIT_HEIGHT: float = 22.0
const GLINT_RISE: float = 46.0
const SPARK_COLOR: Color = Color(1.0, 0.8, 0.35)
const HOT_COLOR: Color = Color(1.0, 0.97, 0.85)
const MEND_COLOR: Color = Color(0.55, 1.0, 0.5)

var _age: float = 0.0
var _hit: Vector2 = Vector2.ZERO
var _finished: bool = false
var _motion: bool = true
var _sparks: Array[Vector2] = []


## `toward_hero` points from the tower to the hero; `finished` marks the blow
## that made the tower whole.
func setup(toward_hero: Vector2, finished: bool) -> void:
	_finished = finished
	_motion = not ReduceMotion.enabled()
	z_index = 5
	var side: Vector2 = toward_hero.normalized() if toward_hero != Vector2.ZERO else Vector2.DOWN
	_hit = side * HIT_REACH + Vector2(0.0, -HIT_HEIGHT)
	for i: int in SPARKS:
		var direction: Vector2 = side.rotated(randf_range(-1.2, 1.2))
		_sparks.append(direction * SPARK_SPEED * randf_range(0.4, 1.0) + Vector2(0.0, -SPARK_UP * randf_range(0.5, 1.0)))
	queue_redraw()


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t: float = clampf(_age / LIFETIME, 0.0, 1.0)
	if _age < STAR_SECONDS:
		var size: float = 15.0 * (1.0 - 0.5 * _age / STAR_SECONDS) if _motion else 11.0
		for i: int in 4:
			var ray: Vector2 = Vector2.from_angle(PI * 0.25 * i + 0.2) * size * (1.0 if i % 2 == 0 else 0.6)
			draw_line(_hit - ray, _hit + ray, HOT_COLOR, 3.0, true)
	if _finished:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
		draw_arc(Vector2.ZERO, 26.0 + (30.0 * t if _motion else 8.0), 0.0, TAU, 40, Color(MEND_COLOR, 1.0 - t), 4.0, true)
		draw_set_transform(Vector2.ZERO)
	if not _motion:
		return
	for velocity: Vector2 in _sparks:
		var at: Vector2 = _hit + velocity * _age + Vector2(0.0, 0.5 * GRAVITY * _age * _age)
		var trail: Vector2 = (velocity + Vector2(0.0, GRAVITY * _age)) * 0.035
		draw_line(at - trail, at, Color(SPARK_COLOR, 1.0 - t), 2.2, true)
	for i: int in 3:
		var at := Vector2(-13.0 + 13.0 * i, -8.0 - GLINT_RISE * t - 9.0 * (i % 2))
		var arm: float = 4.5 * (1.0 - t)
		draw_line(at - Vector2(arm, 0.0), at + Vector2(arm, 0.0), Color(MEND_COLOR, 1.0 - t), 2.6, true)
		draw_line(at - Vector2(0.0, arm), at + Vector2(0.0, arm), Color(MEND_COLOR, 1.0 - t), 2.6, true)
