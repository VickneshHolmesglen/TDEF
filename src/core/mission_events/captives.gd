class_name Captives
extends Node

## Captives (design/quick-specs/captives-2027-01-03.md): every second wave or so one
## monster drags a roped villager along the lane. Kill it and the villager is free:
## they run to the nearest tower nobody mans yet and stay there for the rest of the
## mission, making it fire faster. So where the captor falls decides which tower
## gains. If the captor reaches the gate, the villager is lost.
##
## A villager whose tower is sold or destroyed runs to the next one; with no tower
## free they wait where they stand for one to be built.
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
## Who gets caught, in turn: the town's grown-ups (TownVillagers.VILLAGERS).
const VILLAGERS: Array[StringName] = [
	&"villager_farmer", &"villager_goodwife", &"villager_smith",
	&"villager_farmer_b", &"villager_goodwife_b", &"villager_elder",
]

enum State { ROPED, RUNNING, CREW }


## One villager on the map.
class Captive:
	var villager: StringName = &""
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


func _physics_process(delta: float) -> void:
	tick(delta)


func _drag(captive: Captive) -> void:
	var trail: PackedVector2Array = monster_manager.get_monster_trail(
			captive.captor_id, numbers.rope_cells * MonsterManager.CELL_SIZE)
	if not trail.is_empty():
		captive.position = trail[-1]


func _run(captive: Captive, delta: float) -> void:
	if tower_system.get_tower_position(captive.tower_id) == Vector2.INF:
		captive.tower_id = tower_system.nearest_crewable_tower(captive.position, _manned_towers())
		if captive.tower_id == NO_TOWER:
			return
	var spot: Vector2 = tower_system.get_crew_spot(captive.tower_id)
	captive.position = captive.position.move_toward(spot, numbers.run_speed_cells * MonsterManager.CELL_SIZE * delta)
	if captive.position == spot:
		captive.state = State.CREW
		tower_system.crew_tower(captive.tower_id, numbers.crew_haste)
		GEventBus.captive_manned_tower.emit(captive.tower_id, spot, numbers.crew_haste)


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
	captive.villager = VILLAGERS[_taken % VILLAGERS.size()]
	captive.captor_id = entity.entity_id
	captive.position = entity.global_position
	_taken += 1
	_captives.append(captive)
	GEventBus.captive_taken.emit(entity.entity_id)


func _on_monster_died(payload: MonsterDiedEvent) -> void:
	var captive: Captive = _roped_to(payload.entity_id)
	if captive != null:
		captive.state = State.RUNNING
		GEventBus.captive_freed.emit(captive.position)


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
	events_enabled = MissionEntry.events_enabled_for(GGameDataRegistry.get_mission_entry(mission_id))


func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	if new_phase in END_PHASES:
		_captives.clear()
