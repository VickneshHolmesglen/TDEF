class_name HeroSprintDust
extends Node2D

## Sprint (2026-12-24): small dust clouds kicked up behind the sprinting hero,
## one per stretch of ground covered. Placed by MissionScene when a sprint
## starts; stop() ends it and it frees itself once the last cloud has faded.
## No clouds from water (WadingRipples shows rings there). Reduce Motion: clouds
## don't drift.

const PUFF_SPACING_PX: float = 30.0
const PUFF_LIFE_SECONDS: float = 0.5
const PUFF_RADIUS: float = 7.0
const PUFF_DRIFT_PX: float = 14.0
## The feet land this far left and right of the line of travel.
const STEP_OFFSET_PX: float = 4.0

var _feet: Callable = Callable()
var _in_water: Callable = Callable()
var _last_drop: Vector2 = Vector2.ZERO
var _stopped: bool = false
var _steps: int = 0
var _time: float = 0.0
## Each puff: {pos: Vector2, born: float, drift: Vector2}, oldest first.
var _puffs: Array[Dictionary] = []


## Starts the trail. feet: () -> Vector2, where the hero's feet are drawn now.
## in_water: () -> bool, whether he wades.
## Example: fx.setup(_hero_feet_on_screen, _is_hero_wading)
func setup(feet: Callable, in_water: Callable) -> void:
	_feet = feet
	_in_water = in_water
	_last_drop = _feet.call() as Vector2
	z_index = 2


## The sprint ended: no more clouds; frees itself when the last one is gone.
func stop() -> void:
	_stopped = true


## Clouds still showing.
func get_puff_count() -> int:
	return _puffs.size()


func _process(delta: float) -> void:
	_time += delta
	while not _puffs.is_empty() and _time - (_puffs[0]["born"] as float) >= PUFF_LIFE_SECONDS:
		_puffs.pop_front()
	if not _stopped and _feet.is_valid():
		_follow(_feet.call() as Vector2)
	elif _puffs.is_empty():
		queue_free()
	queue_redraw()


func _follow(at: Vector2) -> void:
	var moved: Vector2 = at - _last_drop
	if moved.length() < PUFF_SPACING_PX:
		return
	_last_drop = at
	if _in_water.call():
		return
	_steps += 1
	var direction: Vector2 = moved.normalized()
	var side: Vector2 = direction.orthogonal() * (1.0 if _steps % 2 == 0 else -1.0)
	var drift: Vector2 = Vector2.ZERO if ReduceMotion.enabled() \
			else (-direction * 0.8 + side * 0.4 + Vector2(0.0, -0.5)) * PUFF_DRIFT_PX
	_puffs.append({"pos": at + side * STEP_OFFSET_PX, "born": _time, "drift": drift})


func _draw() -> void:
	for puff: Dictionary in _puffs:
		var t: float = (_time - (puff["born"] as float)) / PUFF_LIFE_SECONDS
		var at: Vector2 = to_local((puff["pos"] as Vector2) + (puff["drift"] as Vector2) * sqrt(t))
		HeroRollDust.draw_cloud(self, at, PUFF_RADIUS * (0.6 + 0.8 * sqrt(t)), 1.0 - t * t)
