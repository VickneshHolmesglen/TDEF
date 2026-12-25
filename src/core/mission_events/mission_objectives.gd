class_name MissionObjectives
extends Node

## The bonus objective of a mission (mission-objectives spec 2026-12-26): follows
## the one Mission Select offers for this map (win with few towers, call waves
## early, ...) and pays Sanctuary gold when the mission is won with it met.
## Missing it costs nothing. None in Endless, which has no victory.
##
## Tower limits are judged when a wave starts, so a tower too many can still be
## sold or undone while building.
##
## Mission-scoped: MissionScene creates one. Progress is not saved; how many
## objectives each map has seen met is (MissionSelect).
##
## Usage:
## [codeblock]
## add_child(MissionObjectives.new())  # wires itself to the EventBus
## [/codeblock]

const NUMBERS_PATH: String = "res://assets/data/mission_objectives/mission_objectives.tres"
const GOLD_SOURCE: StringName = &"mission_objective"

const HERO_KILLS: StringName = &"hero_kills"        ## Defeat N monsters with the hero.
const NO_TOWER_LOST: StringName = &"no_tower_lost"  ## No tower is destroyed.
const EARLY_CALLS: StringName = &"early_calls"      ## Call N waves early.
const FEW_TOWERS: StringName = &"few_towers"        ## Never fight with more than N towers.
const HERO_HEALTHY: StringName = &"hero_healthy"    ## The hero never drops below N % health.
const MIXED_TOWERS: StringName = &"mixed_towers"    ## Never fight with more than N of one tower.

## OPEN: can still be met. AT_RISK: over a tower limit while building, lost if the
## wave starts like this. MET: safe already, or paid. FAILED: out of reach.
enum Status { OPEN, AT_RISK, MET, FAILED }

## Defaults to the GMissionSelect and GSanctuaryGold autoloads.
var mission_select: MissionSelect = null
var sanctuary_gold: SanctuaryGold = null

var _kind: StringName = &""
var _target: int = 0
var _status: Status = Status.OPEN
var _progress: int = 0
var _mission_id: String = ""
var _tier: int = 1
var _wave_running: bool = false
## Standing towers: id -> name (towers of one name count as the same).
var _towers: Dictionary[int, String] = {}


func _ready() -> void:
	if mission_select == null:
		mission_select = GMissionSelect
	if sanctuary_gold == null:
		sanctuary_gold = GSanctuaryGold
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)
	GEventBus.wave_started.connect(_on_wave_started)
	GEventBus.wave_completed.connect(_on_wave_completed)
	GEventBus.wave_called_early.connect(_on_wave_called_early)
	GEventBus.monster_died.connect(_on_monster_died)
	GEventBus.monsters_died_batch.connect(_on_monsters_died_batch)
	GEventBus.hero_health_changed.connect(_on_hero_health_changed)
	GEventBus.tower_placed.connect(_on_tower_placed)
	GEventBus.tower_removed.connect(_on_tower_removed)
	GEventBus.tower_destroyed.connect(_on_tower_destroyed)


func _exit_tree() -> void:
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)
	GEventBus.wave_started.disconnect(_on_wave_started)
	GEventBus.wave_completed.disconnect(_on_wave_completed)
	GEventBus.wave_called_early.disconnect(_on_wave_called_early)
	GEventBus.monster_died.disconnect(_on_monster_died)
	GEventBus.monsters_died_batch.disconnect(_on_monsters_died_batch)
	GEventBus.hero_health_changed.disconnect(_on_hero_health_changed)
	GEventBus.tower_placed.disconnect(_on_tower_placed)
	GEventBus.tower_removed.disconnect(_on_tower_removed)
	GEventBus.tower_destroyed.disconnect(_on_tower_destroyed)


## What an objective asks for, in the player's language.
## Example: MissionObjectives.describe(&"few_towers", 5) -> "Win with at most 5 towers standing"
static func describe(kind: StringName, target: int) -> String:
	var text: String = TranslationServer.translate("OBJECTIVE_" + String(kind).to_upper())
	return text % target if text.contains("%d") else text


## True for objectives reached by counting up to the target, false for the ones
## that hold until they are broken.
static func is_goal(kind: StringName) -> bool:
	return kind == HERO_KILLS or kind == EARLY_CALLS


func get_status() -> Status:
	return _status


func get_progress() -> int:
	return _progress


func _on_mission_launched(mission_id: String, modifiers: PackedStringArray, tier: int) -> void:
	_mission_id = mission_id
	_tier = tier
	_towers.clear()
	_wave_running = false
	_status = Status.OPEN
	_kind = &"" if modifiers.has(EndlessWaves.MODIFIER_ID) else mission_select.get_objective(mission_id)
	_target = mission_select.get_objective_numbers().target_for(_kind)
	_progress = 100 if _kind == HERO_HEALTHY else 0
	_announce()


func _announce() -> void:
	GEventBus.mission_objective_changed.emit(_kind, _progress, _target, _status)


func _is_open() -> bool:
	return not _kind.is_empty() and (_status == Status.OPEN or _status == Status.AT_RISK)


func _set_state(progress: int, status: Status) -> void:
	if progress == _progress and status == _status:
		return
	_progress = progress
	_status = status
	_announce()


## Counts one more toward a goal; other objectives ignore it.
func _count(kind: StringName) -> void:
	if _kind == kind and _is_open():
		var progress: int = _progress + 1
		_set_state(progress, Status.MET if progress >= _target else Status.OPEN)


func _on_wave_called_early(_wave: int, _seconds_skipped: float, _scalar: float) -> void:
	_count(EARLY_CALLS)


func _on_monster_died(payload: MonsterDiedEvent) -> void:
	if payload.kill_source == "hero":
		_count(HERO_KILLS)


## More than a handful of deaths in one frame come only this way.
func _on_monsters_died_batch(payloads: Array[MonsterDiedEvent]) -> void:
	for payload: MonsterDiedEvent in payloads:
		_on_monster_died(payload)


func _on_hero_health_changed(current: float, full: float) -> void:
	if _kind != HERO_HEALTHY or not _is_open() or not _wave_running or full <= 0.0:
		return
	var percent: int = ceili(100.0 * current / full)
	if percent < _progress:
		_set_state(percent, Status.FAILED if percent < _target else Status.OPEN)


func _on_wave_started(_wave: int, _total: int, _difficulty: float) -> void:
	_wave_running = true
	if _status == Status.AT_RISK:
		_set_state(_progress, Status.FAILED)


func _on_wave_completed(_wave: int, _remaining: int, _boss_breached: bool) -> void:
	_wave_running = false


func _on_tower_placed(payload: TowerPlacedEvent) -> void:
	_towers[payload.tower_id] = payload.display_name if not payload.display_name.is_empty() else payload.archetype
	_refresh_towers()


func _on_tower_removed(tower_id: int, _cell: Vector2i, _archetype: String, _tag: String) -> void:
	_towers.erase(tower_id)
	_refresh_towers()


func _on_tower_destroyed(tower_id: int, _cell: Vector2i, _archetype: String, _footprint: Array, _tag: String) -> void:
	_towers.erase(tower_id)
	if _kind == NO_TOWER_LOST and _is_open():
		_set_state(_progress + 1, Status.FAILED)
	_refresh_towers()


## Tower limits: over the target is only a warning until the next wave starts.
func _refresh_towers() -> void:
	if not _is_open():
		return
	var count: int = _towers.size()
	if _kind == MIXED_TOWERS:
		count = 0
		for tower_name: String in _towers.values():
			count = maxi(count, _towers.values().count(tower_name))
	elif _kind != FEW_TOWERS:
		return
	_set_state(count, Status.AT_RISK if count > _target else Status.OPEN)


## Judged once the frame's events are through: the final kill can win the mission
## before this node hears of it.
func _on_mission_phase_changed(_previous: String, new_phase: String, _timestamp: float) -> void:
	if new_phase == "MISSION_COMPLETE":
		_judge_victory.call_deferred()


func _judge_victory() -> void:
	if _kind.is_empty() or _status == Status.FAILED:
		return
	if is_goal(_kind) and _status != Status.MET:
		_set_state(_progress, Status.FAILED)
		return
	_set_state(_progress, Status.MET)
	var gold: int = mission_select.get_objective_numbers().reward_for(_tier)
	_kind = &""  # paid once
	mission_select.record_objective(_mission_id)
	sanctuary_gold.add(gold, GOLD_SOURCE)
	GEventBus.mission_objective_paid.emit(gold)
