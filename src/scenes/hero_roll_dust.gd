class_name HeroRollDust
extends Node2D

## Dodge roll (2026-12-23): dust puffs kicked up at the hero's feet along a
## roll. Placed by MissionScene on GEventBus.hero_rolled; reads the hero's live
## position, so a roll stopped by a tower leaves its dust where it stopped.
## Frees itself when the last puff has faded. No puffs from water (WadingRipples
## shows rings there). Reduce Motion: puffs don't drift.

const PUFF_COUNT: int = 7
const PUFF_LIFE_SECONDS: float = 0.45
const PUFF_RADIUS: float = 10.0
const PUFF_DRIFT_PX: float = 16.0
const DUST_COLOR: Color = Color(1.0, 0.97, 0.89)
## Three lobes make one cloud (offsets in puff radii).
const LOBES: Array[Vector2] = [Vector2(-0.75, 0.1), Vector2(0.7, 0.2), Vector2(0.0, -0.5)]
const DUST_EDGE_COLOR: Color = Color(0.55, 0.42, 0.28)

var _direction: Vector2 = Vector2.RIGHT
var _duration: float = 0.35
var _feet: Callable = Callable()
var _in_water: Callable = Callable()
var _time: float = 0.0
## Each puff: {pos: Vector2, born: float, drift: Vector2, size: float (0 in water)}.
var _puffs: Array[Dictionary] = []


## Starts the dust. feet: () -> Vector2, where the hero's feet are drawn now.
## in_water: () -> bool, whether he wades.
## Example: fx.setup(Vector2.RIGHT, 0.35, _hero_feet_on_screen, _is_hero_wading)
func setup(direction: Vector2, duration: float, feet: Callable, in_water: Callable) -> void:
	_direction = direction
	_duration = duration
	_feet = feet
	_in_water = in_water
	z_index = 2
	_drop_puff()


## Puffs dropped so far, counting those that fell in water.
func get_puff_count() -> int:
	return _puffs.size()


func _process(delta: float) -> void:
	_time += delta
	while _puffs.size() < PUFF_COUNT and _time >= _duration * float(_puffs.size()) / float(PUFF_COUNT - 1):
		_drop_puff()
	if _time >= _duration + PUFF_LIFE_SECONDS:
		queue_free()
		return
	queue_redraw()


func _drop_puff() -> void:
	if not _feet.is_valid():
		return
	var index: int = _puffs.size()
	var side: float = 1.0 if index % 2 == 0 else -1.0
	var drift: Vector2 = -_direction * 0.7 + _direction.orthogonal() * side * 0.6 + Vector2(0.0, -0.4)
	# The kick-off and the landing throw up more dust than the middle.
	var size: float = 1.35 if index == 0 or index == PUFF_COUNT - 1 else 0.85
	if _in_water.call():
		size = 0.0
	_puffs.append({"pos": _feet.call() as Vector2, "born": _time, "size": size,
			"drift": Vector2.ZERO if ReduceMotion.enabled() else drift * PUFF_DRIFT_PX})


func _draw() -> void:
	for puff: Dictionary in _puffs:
		var t: float = (_time - (puff["born"] as float)) / PUFF_LIFE_SECONDS
		if t >= 1.0 or puff["size"] <= 0.0:
			continue
		var at: Vector2 = to_local((puff["pos"] as Vector2) + (puff["drift"] as Vector2) * sqrt(t))
		var radius: float = PUFF_RADIUS * (puff["size"] as float) * (0.5 + 0.8 * sqrt(t))
		# Holds, then thins out; every edge is drawn first so the lobes merge.
		var fade: float = 1.0 - t * t
		draw_cloud(self, at, radius, fade)


## Paints one dust cloud on `canvas` (from its _draw); shared with HeroSprintDust.
## Example: HeroRollDust.draw_cloud(self, Vector2.ZERO, 8.0, 1.0)
static func draw_cloud(canvas: CanvasItem, at: Vector2, radius: float, fade: float) -> void:
	for lobe: Vector2 in LOBES:
		canvas.draw_circle(at + lobe * radius, radius * 0.75 + 1.5, Color(DUST_EDGE_COLOR, 0.55 * fade))
	for lobe: Vector2 in LOBES:
		canvas.draw_circle(at + lobe * radius, radius * 0.75, Color(DUST_COLOR, 0.9 * fade))
