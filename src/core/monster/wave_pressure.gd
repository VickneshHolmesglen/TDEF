class_name WavePressure
extends Node

## How hard a wave presses the player right now, from 0 (calm) to 1.
## Every living monster counts by its tier, more the closer it is to the end of
## its route; a boss alone makes two thirds. Each wave starts a little higher
## than the one before, up to LAST_WAVE_START. Announced on
## GEventBus.wave_pressure_changed a few times a second while it changes.
## The battle music builds on it (MusicAmbientController).
## Example:
##   var pressure := WavePressure.new()
##   pressure.monster_manager = manager
##   add_child(pressure)

## Weight per monster tier (normal, elite, boss): the same steps a leak costs.
const TIER_WEIGHTS: Array[float] = [1.0, 3.0, 10.0]
## A monster counts this share of its weight far from the gate, all of it at the gate.
const FAR_SHARE: float = 0.4
## Ground left before the gate, in cells, from which a monster starts to count for more.
const NEAR_CELLS: float = 12.0
## Weight on the road that means full pressure. In driven missions the road held
## 3 to 6 at its fullest without towers, about 1 with a few (2026-12-30).
const FULL_WEIGHT: float = 6.0
## Pressure of the last wave (or any Endless one) before its first monster steps out.
const LAST_WAVE_START: float = 0.3
const SAMPLE_SECONDS: float = 0.25

var monster_manager: MonsterManager = null

var _until_sample: float = 0.0
var _last_sent: float = 0.0
var _wave_start: float = 0.0


func _ready() -> void:
	GEventBus.wave_started.connect(_on_wave_started)
	GEventBus.wave_completed.connect(_on_wave_completed)


func _process(delta: float) -> void:
	_until_sample -= delta
	if _until_sample > 0.0:
		return
	_until_sample = SAMPLE_SECONDS
	_send(measure())


## Leaving the mission takes the pressure off.
func _exit_tree() -> void:
	GEventBus.wave_started.disconnect(_on_wave_started)
	GEventBus.wave_completed.disconnect(_on_wave_completed)
	_send(0.0)


func _on_wave_started(wave_number: int, total_waves: int, _wave_difficulty: float) -> void:
	_wave_start = wave_start_pressure(wave_number, total_waves)


func _on_wave_completed(_wave_number: int, _enemies_remaining: int, _was_boss_breached: bool) -> void:
	_wave_start = 0.0


## The pressure of this wave and the monsters now on the road.
func measure() -> float:
	var weight: float = 0.0
	# Untyped: a freed monster still in the list would stop a typed loop.
	for entry: Variant in monster_manager.active_monsters:
		if not is_instance_valid(entry):
			continue
		var entity: MonsterEntity = entry
		if entity.lifecycle_state != MonsterEntity.State.ACTIVE or entity.resource == null:
			continue
		var cells_left: float = monster_manager.remaining_path_distance(entity) / MonsterManager.CELL_SIZE
		weight += monster_weight(entity.resource.tier, cells_left)
	return pressure_from(weight, _wave_start)


## What one monster of `tier` adds with `cells_left` to walk.
static func monster_weight(tier: int, cells_left: float) -> float:
	var nearness: float = 1.0 - clampf(cells_left / NEAR_CELLS, 0.0, 1.0)
	return TIER_WEIGHTS[clampi(tier, 0, TIER_WEIGHTS.size() - 1)] * lerpf(FAR_SHARE, 1.0, nearness)


## Pressure a wave starts from: 0 on the first, LAST_WAVE_START on the last.
## `total_waves` is 0 in Endless mode, which counts as the last.
static func wave_start_pressure(wave_number: int, total_waves: int) -> float:
	if total_waves <= 1:
		return LAST_WAVE_START
	return LAST_WAVE_START * clampf(float(wave_number - 1) / float(total_waves - 1), 0.0, 1.0)


## Pressure 0..1 for the summed weight on the road, on top of the wave's start.
static func pressure_from(weight: float, wave_start: float) -> float:
	return lerpf(wave_start, 1.0, clampf(weight / FULL_WEIGHT, 0.0, 1.0))


func _send(pressure: float) -> void:
	if is_equal_approx(pressure, _last_sent):
		return
	_last_sent = pressure
	GEventBus.wave_pressure_changed.emit(pressure)
