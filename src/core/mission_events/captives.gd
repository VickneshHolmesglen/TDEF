class_name Captives
extends Node

## Captives (design/quick-specs/captives-2027-01-03.md): every second wave or so one
## monster drags a roped villager along the lane. Kill it and the villager is free:
## they run to the nearest tower nobody mans yet and stay there for the rest of the
## mission. What the tower gains is their trade: a farmhand makes it fire faster, the
## smith makes it hit harder and mends it, the elder sees further. So where the captor
## falls decides which tower gains. If the captor reaches the gate, the villager is lost.
##
## A villager whose tower is sold or destroyed runs to the next one; with no tower
## free they wait where they stand for one to be built. Between waves the player can send
## one to another tower (send_crew).
##
## Mission-scoped: MissionScene creates one. Nothing is saved.
##
## Usage:
## [codeblock]
## var captives := Captives.new()
## captives.monster_manager = monster_manager
## captives.tower_system = tower_system
## add_child(captives)  # wires itself to the EventBus and the monster manager
## [/codeblock]

const NUMBERS_PATH: String = "res://assets/data/mission_events/captives.tres"
const END_PHASES: Array[String] = ["MISSION_COMPLETE", "DEFEAT", "SANCTUARY"]
const NO_TOWER: int = -1
## Who gets caught, in turn, so three captives bring one of each.
const TRADE_HAND: StringName = &"hand"
const TRADE_SMITH: StringName = &"smith"
const TRADE_ELDER: StringName = &"elder"
const TRADES: Array[StringName] = [TRADE_HAND, TRADE_SMITH, TRADE_ELDER]
## The models (TownVillagers.VILLAGERS). The farmhands take turns from a random one.
const HANDS: Array[StringName] = [
	&"villager_farmer", &"villager_goodwife", &"villager_farmer_b", &"villager_goodwife_b",
]
const MASTERS: Dictionary[StringName, StringName] = {
	TRADE_SMITH: &"villager_smith", TRADE_ELDER: &"villager_elder",
}

enum State { ROPED, RUNNING, CREW }


## One villager on the map.
class Captive:
	var villager: StringName = &""
	## What they do for a tower (TRADES).
	var trade: StringName = TRADE_HAND
	## Seconds a smith has worked since the last blow (CREW).
	var mend_time: float = 0.0
	var state: State = State.ROPED
	## Where their feet are (world units).
	var position: Vector2 = Vector2.ZERO
	## The monster that drags them (ROPED).
	var captor_id: int = -1
	## The tower they run to or man, NO_TOWER while none is free.
	var tower_id: int = NO_TOWER


var monster_manager: MonsterManager = null
var tower_system: TowerSystem = null
## The captives' numbers; defaults to NUMBERS_PATH.
var numbers: CaptiveResource = null
## False on maps whose MissionEntry turns mission events off (the_gap).
var events_enabled: bool = true

var _captives: Array[Captive] = []
## The wave from which the next captive is due, and how many came so far.
var _next_wave: int = 0
var _taken: int = 0
var _first_hand: int = randi_range(0, HANDS.size() - 1)


func _ready() -> void:
	if numbers == null:
		numbers = load(NUMBERS_PATH) as CaptiveResource
	_next_wave = numbers.first_wave
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)
	monster_manager.captor_source = _on_monster_spawning
	GEventBus.monster_died.connect(_on_monster_died)
	GEventBus.monsters_died_batch.connect(_on_monsters_died_batch)
	GEventBus.monster_breached.connect(_on_monster_breached)
	GEventBus.monsters_cleared.connect(_on_monsters_cleared)


func _exit_tree() -> void:
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)
	GEventBus.monster_died.disconnect(_on_monster_died)
	GEventBus.monsters_died_batch.disconnect(_on_monsters_died_batch)
	GEventBus.monster_breached.disconnect(_on_monster_breached)
	GEventBus.monsters_cleared.disconnect(_on_monsters_cleared)


## Everybody on the map: roped, running and manning a tower.
func get_captives() -> Array[Captive]:
	return _captives


## Who mans the tower now, or null; somebody still running to it does not count.
## Example: captives.crew_at(tower_id)
func crew_at(tower_id: int) -> Captive:
	var captive: Captive = _bound_for(tower_id)
	return captive if captive != null and captive.state == State.CREW else null


## Between waves, the towers the villager manning `from` can be sent to. One with a villager
## of its own counts when that one is of use at `from`: the two change places.
## Example: captives.get_send_targets(tower_id)
func get_send_targets(from: int) -> Array[int]:
	var targets: Array[int] = []
	var captive: Captive = crew_at(from)
	if captive == null or tower_system.is_wave_active():
		return targets
	for id: int in tower_system.placed_towers:
		var other: Captive = _bound_for(id)
		if id != from and tower_system.can_crew(id, captive.trade == TRADE_ELDER) \
				and (other == null or tower_system.can_crew(from, other.trade == TRADE_ELDER)):
			targets.append(id)
	return targets


## Sends the villager manning `from` to the tower `to`; whoever is there comes back in their
## place. False, changing nothing, when `to` is none of get_send_targets().
## Example: captives.send_crew(from_id, to_id)
func send_crew(from: int, to: int) -> bool:
	if to not in get_send_targets(from):
		return false
	var captive: Captive = crew_at(from)
	var other: Captive = _bound_for(to)
	_walk_to(captive, to)
	if other != null:
		_walk_to(other, from)
	return true


func _walk_to(captive: Captive, tower_id: int) -> void:
	if captive.state == State.CREW:
		tower_system.dismiss_crew(captive.tower_id)
	captive.state = State.RUNNING
	captive.tower_id = tower_id


## Advances the villagers by `delta` s. Runs from _physics_process; tests call it.
func tick(delta: float) -> void:
	for captive: Captive in _captives:
		match captive.state:
			State.ROPED:
				_drag(captive)
			State.RUNNING:
				_run(captive, delta)
			State.CREW:
				if tower_system.get_tower_position(captive.tower_id) == Vector2.INF:
					captive.state = State.RUNNING  # it was sold or destroyed
					captive.tower_id = NO_TOWER
				elif captive.trade == TRADE_SMITH:
					_mend(captive, delta)


func _physics_process(delta: float) -> void:
	tick(delta)


func _drag(captive: Captive) -> void:
	var trail: PackedVector2Array = monster_manager.get_monster_trail(
			captive.captor_id, numbers.rope_cells * MonsterManager.CELL_SIZE)
	if not trail.is_empty():
		captive.position = trail[-1]


func _run(captive: Captive, delta: float) -> void:
	if tower_system.get_tower_position(captive.tower_id) == Vector2.INF:
		captive.tower_id = tower_system.nearest_crewable_tower(captive.position, _manned_towers(),
				captive.trade == TRADE_ELDER)
		if captive.tower_id == NO_TOWER:
			return
	var spot: Vector2 = tower_system.get_crew_spot(captive.tower_id)
	captive.position = captive.position.move_toward(spot, numbers.run_speed_cells * MonsterManager.CELL_SIZE * delta)
	if captive.position == spot:
		captive.state = State.CREW
		captive.mend_time = 0.0
		tower_system.crew_tower(captive.tower_id, captive.trade, numbers)
		GEventBus.captive_manned_tower.emit(captive.tower_id, spot, captive.trade)


## The smith's hammer: one blow every smith_mend_seconds on a damaged or jammed tower.
func _mend(captive: Captive, delta: float) -> void:
	captive.mend_time += delta
	if captive.mend_time >= numbers.smith_mend_seconds:
		captive.mend_time = 0.0
		tower_system.repair_tower(captive.tower_id, numbers.smith_mend_share, numbers.smith_jam_cut)


## Who mans the tower or is running to it, or null.
func _bound_for(tower_id: int) -> Captive:
	for captive: Captive in _captives:
		if captive.tower_id == tower_id and tower_id != NO_TOWER:
			return captive
	return null


## The towers somebody mans or is running to.
func _manned_towers() -> Array[int]:
	var ids: Array[int] = []
	for captive: Captive in _captives:
		if captive.tower_id != NO_TOWER:
			ids.append(captive.tower_id)
	return ids


func _roped_to(entity_id: int) -> Captive:
	for captive: Captive in _captives:
		if captive.state == State.ROPED and captive.captor_id == entity_id:
			return captive
	return null


## The first monster fit to drag somebody, once a captive is due, takes one.
func _on_monster_spawning(entity: MonsterEntity) -> void:
	if not events_enabled or entity.wave_index < _next_wave:
		return
	if not monster_manager.make_captor(entity, numbers.captor_hp_mult, numbers.captor_speed_mult):
		return
	_next_wave = entity.wave_index + numbers.wave_step
	var captive := Captive.new()
	captive.trade = TRADES[_taken % TRADES.size()]
	captive.villager = MASTERS.get(captive.trade,
			HANDS[(_first_hand + _taken / TRADES.size()) % HANDS.size()])
	captive.captor_id = entity.entity_id
	captive.position = entity.global_position
	_taken += 1
	_captives.append(captive)
	GEventBus.captive_taken.emit(entity.entity_id, captive.trade)


func _on_monster_died(payload: MonsterDiedEvent) -> void:
	var captive: Captive = _roped_to(payload.entity_id)
	if captive != null:
		captive.state = State.RUNNING
		GEventBus.captive_freed.emit(captive.position, captive.villager)


func _on_monsters_died_batch(payloads: Array[MonsterDiedEvent]) -> void:
	for payload: MonsterDiedEvent in payloads:
		_on_monster_died(payload)


func _on_monster_breached(entity_id: int, _monster_id: StringName, _tier: int) -> void:
	var captive: Captive = _roped_to(entity_id)
	if captive != null:
		_captives.erase(captive)
		GEventBus.captive_lost.emit(captive.position)


## Every monster is gone without a death: so is whoever was still roped to one.
func _on_monsters_cleared() -> void:
	_captives = _captives.filter(func(captive: Captive) -> bool: return captive.state != State.ROPED)


func _on_mission_launched(mission_id: String, _modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	_captives.clear()
	_next_wave = numbers.first_wave
	_taken = 0
	_first_hand = randi_range(0, HANDS.size() - 1)
	events_enabled = MissionEntry.events_enabled_for(GGameDataRegistry.get_mission_entry(mission_id))


func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	if new_phase in END_PHASES:
		_captives.clear()
