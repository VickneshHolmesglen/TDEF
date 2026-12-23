class_name HeroRepair
extends Node

## Repairing towers by hand (2026-12-24, GDD hero.md Rule 26d): during a wave,
## holding the repair key next to a damaged tower makes the hero hammer it back
## into shape, a share of its max HP per blow. The price is the hero: standing
## still, no basic attacks, and any damage taken interrupts the work.
##
## Mission-scoped: MissionScene creates one in _ready() and injects the hero and
## the tower system. Nothing is saved. Numbers live in HeroTuning (repair_*).
##
## Usage:
## [codeblock]
## var repair := HeroRepair.new()
## repair.hero = hero
## repair.tower_system = tower_system
## add_child(repair)
## [/codeblock]

var hero: Hero = null
var tower_system: TowerSystem = null

var _tuning: HeroTuning = HeroTuning.load_default()
## The damaged tower in reach that the key repairs, -1 when there is none.
var _target_id: int = -1
var _working: bool = false
## Seconds until the next hammer blow lands, and whether it is being swung.
var _blow_remaining: float = 0.0
var _swinging: bool = false
var _interrupted_remaining: float = 0.0


func _ready() -> void:
	GEventBus.hero_damage_taken.connect(_on_hero_damage_taken)


func _exit_tree() -> void:
	GEventBus.hero_damage_taken.disconnect(_on_hero_damage_taken)


func _physics_process(delta: float) -> void:
	tick(delta, Input.is_action_pressed(&"repair"))


## The damaged tower the hero could repair right now, or -1.
## Example: repair.get_target()
func get_target() -> int:
	return _target_id


## True while the hero is hammering away at get_target().
func is_working() -> bool:
	return _working


## Advances the work by `delta` s; `held` is the repair key. Runs from
## _physics_process; tests call it.
func tick(delta: float, held: bool) -> void:
	_interrupted_remaining = maxf(0.0, _interrupted_remaining - delta)
	var previous: int = _target_id
	_set_target(_find_target())
	var works: bool = held and _target_id != -1 and _interrupted_remaining <= 0.0 and hero.can_repair()
	if works and (not _working or previous != _target_id):
		_start_blow(_tuning.repair_blow_s)
	_working = works
	hero.set_repairing(works)
	if not works:
		return
	_blow_remaining -= delta
	if not _swinging and _blow_remaining <= HeroSwing.windup_seconds(HeroSwing.HAMMER):
		_swinging = true
		hero.play_repair_blow(tower_system.get_tower_position(_target_id), maxf(_blow_remaining, 0.0))
	if _blow_remaining <= 0.0:
		_start_blow(_blow_remaining + _tuning.repair_blow_s)
		tower_system.repair_tower(_target_id, _tuning.repair_share_per_blow)


func _start_blow(seconds: float) -> void:
	_blow_remaining = seconds
	_swinging = false


## Keeps the tower being worked on while it is damaged and in reach, so two
## damaged neighbours don't trade the hammer; otherwise the nearest one.
func _find_target() -> int:
	if not tower_system.is_wave_active() or hero.get_current_hp() <= 0.0:
		return -1
	if _working and tower_system.is_repairable_from(_target_id, hero.global_position, _tuning.repair_range_cells):
		return _target_id
	return tower_system.nearest_damaged_tower(hero.global_position, _tuning.repair_range_cells)


func _set_target(tower_id: int) -> void:
	if tower_id == _target_id:
		return
	_target_id = tower_id
	GEventBus.hero_repair_target_changed.emit(tower_id)


func _on_hero_damage_taken(amount: int, _source_type: int) -> void:
	if amount > 0 and _working:
		_interrupted_remaining = _tuning.repair_interrupt_s
