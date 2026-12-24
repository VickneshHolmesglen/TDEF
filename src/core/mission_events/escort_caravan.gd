class_name EscortCaravan
extends Node

## Escort missions (escort-mission spec 2026-12-25): a launch option that sends
## a caravan out of the gate and up the lane, against the monsters. Every wave
## it travels one leg and camps at the end of it, so the place to defend moves
## toward the portal while the waves grow.
##
## Ground monsters beside it strike it, and it stands still while they do. It is
## left alone by stunned, burrowed and taunted ones. The hero can hammer it back
## into shape (HeroRepair) and it mends a little after every wave. Losing it
## loses the mission (WaveManager listens to caravan_lost).
##
## On a forked map it takes the open lane. While it is inside the fork the
## switch is blocked (is_in_fork); before and after, it follows the switch.
##
## Mission-scoped: MissionScene creates one. Nothing is saved.
##
## Usage:
## [codeblock]
## var caravan := EscortCaravan.new()
## caravan.monster_manager = monster_manager
## add_child(caravan)  # wires itself to the EventBus, GGrid and pathfinding
## [/codeblock]

## The launch modifier of an escort mission (mission_launched payload).
const MODIFIER_ID: StringName = &"escort"
const NUMBERS_PATH: String = "res://assets/data/mission_events/escort_caravan.tres"
const WAVE_PHASE: String = "WAVE_ACTIVE"
const WON_PHASE: String = "MISSION_COMPLETE"

var monster_manager: MonsterManager = null
## The grid the lane lies on; defaults to the GGrid autoload.
var grid: Grid = null
## Returns the lane (Array[Vector2i], spawn cell first). Default: the first
## entrance's route from GPathfindingSystem, [] before the routes stand.
var lane_source: Callable
## The caravan's numbers; defaults to NUMBERS_PATH.
var numbers: EscortCaravanResource = null

var _escort: bool = false
var _lost: bool = false
## The lane from the gate to the portal (world units), its length, and how far
## along it the caravan is.
var _points: PackedVector2Array = PackedVector2Array()
var _length: float = 0.0
var _travelled: float = 0.0
var _strength: int = 0
## Legs begun so far, out of the mission's waves.
var _leg: int = 0
var _legs: int = 1
var _wave_running: bool = false
var _camped: bool = true
## Seconds until each monster that struck may strike again.
var _blow_waits: Dictionary[int, float] = {}
var _under_attack: bool = false


func _ready() -> void:
	if numbers == null:
		numbers = load(NUMBERS_PATH) as EscortCaravanResource
	if grid == null:
		grid = GGrid
	if not lane_source.is_valid():
		lane_source = _default_lane
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.templates_ready.connect(_on_templates_ready)
	GEventBus.lane_switched.connect(_on_lane_switched)
	GEventBus.wave_started.connect(_on_wave_started)
	GEventBus.wave_completed.connect(_on_wave_completed)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)


func _exit_tree() -> void:
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.templates_ready.disconnect(_on_templates_ready)
	GEventBus.lane_switched.disconnect(_on_lane_switched)
	GEventBus.wave_started.disconnect(_on_wave_started)
	GEventBus.wave_completed.disconnect(_on_wave_completed)
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)


## Reward factor of a launch: the escort bonus with the escort modifier, else 1.
## Example: EscortCaravan.reward_mult_for(PackedStringArray(["escort"])) == 1.25
static func reward_mult_for(modifiers: PackedStringArray) -> float:
	if not modifiers.has(MODIFIER_ID):
		return 1.0
	return (load(NUMBERS_PATH) as EscortCaravanResource).reward_mult


## True while a caravan is on the lane.
func is_active() -> bool:
	return _escort and not _lost and _length > 0.0


## Where the caravan stands (flat map, world units), or Vector2.INF without one.
## Example: night_lights.lantern_source = caravan.get_position
func get_position() -> Vector2:
	return _point_at(_travelled) if is_active() else Vector2.INF


## The lane `distance` world units ahead of the caravan (the draught animal, the wagon's heading).
## Example: caravan.get_point_ahead(54.0)
func get_point_ahead(distance: float) -> Vector2:
	return _point_at(_travelled + distance) if is_active() else Vector2.INF


## The lane from the caravan to the camp it makes for: this wave's while it
## travels, the next wave's while it rests. Empty when it has arrived.
func get_way_to_next_camp() -> PackedVector2Array:
	var way := PackedVector2Array()
	if not is_active():
		return way
	var goal: float = _camp_at(_leg + 1 if _camped and not _wave_running else _leg)
	if goal <= _travelled + 1.0:
		return way
	way.append(_point_at(_travelled))
	var along: float = 0.0
	for i: int in range(1, _points.size()):
		along += _points[i - 1].distance_to(_points[i])
		if along > _travelled and along < goal:
			way.append(_points[i])
	way.append(_point_at(goal))
	return way


func get_strength() -> int:
	return _strength


## True while the caravan stands on one of the fork's two lanes, where
## switching would leave it behind the barrier.
func is_in_fork() -> bool:
	if not is_active():
		return false
	var cell: Vector2i = grid.world_to_cell(get_position())
	return grid.get_fork_lane(0).has(cell) or grid.get_fork_lane(1).has(cell)


## True when it is damaged and the hero at `source` can reach it.
## Example: caravan.is_repairable_from(hero.global_position, 1.0)
func is_repairable_from(source: Vector2, reach_cells: float) -> bool:
	return is_active() and _strength < numbers.strength and WorldRange.within(source, get_position(), reach_cells)


## One hammer blow of the hero.
func repair_blow() -> void:
	_mend(numbers.hammer_points)


## Advances the caravan by `delta` s. Runs from _physics_process; tests call it.
func tick(delta: float) -> void:
	if not is_active():
		return
	if _wave_running:
		_take_blows(delta)
		if _lost or _under_attack:
			return
	var goal: float = _camp_at(_leg)
	if _travelled >= goal:
		_camped = true
		return
	_camped = false
	var speed: float = numbers.speed_cells if _wave_running else numbers.rest_speed_cells
	_travelled = move_toward(_travelled, goal, speed * grid.get_cell_size() * delta)
	if _travelled >= goal:
		_camped = true
		GEventBus.caravan_camped.emit(get_position())


func _physics_process(delta: float) -> void:
	tick(delta)


func _take_blows(delta: float) -> void:
	_under_attack = false
	if monster_manager == null:
		return
	for id: int in _blow_waits:
		_blow_waits[id] -= delta
	var at: Vector2 = get_position()
	var lost: int = 0
	for entity in monster_manager.active_monsters:  # untyped: a freed one must reach the check
		if not is_instance_valid(entity) or entity.lifecycle_state != MonsterEntity.State.ACTIVE \
				or entity.burrowed or entity.resource.is_flying() or entity.stun_remaining > 0.0 \
				or entity.taunt_remaining > 0.0 \
				or not WorldRange.within(at, entity.global_position, numbers.reach_cells):
			continue
		_under_attack = true
		if _blow_waits.get(entity.entity_id, 0.0) <= 0.0:
			_blow_waits[entity.entity_id] = numbers.blow_interval_s
			lost += numbers.blow_for_tier(entity.resource.tier)
	if lost == 0:
		return
	_strength = maxi(0, _strength - lost)
	GEventBus.caravan_strength_changed.emit(_strength, numbers.strength, -lost)
	if _strength == 0:
		_lost = true
		GEventBus.caravan_lost.emit(at)


func _mend(points: int) -> void:
	var before: int = _strength
	_strength = mini(numbers.strength, _strength + points)
	if _strength > before:
		GEventBus.caravan_strength_changed.emit(_strength, numbers.strength, _strength - before)


## How far along the lane the camp after `leg` waves lies.
func _camp_at(leg: int) -> float:
	var share: float = clampf(float(leg) / _legs, 0.0, 1.0)
	return _length * lerpf(numbers.start_share, numbers.end_share, share)


func _point_at(distance: float) -> Vector2:
	var left: float = distance
	for i: int in range(1, _points.size()):
		var step: float = _points[i - 1].distance_to(_points[i])
		if left <= step:
			return _points[i - 1].move_toward(_points[i], left)
		left -= step
	return _points[_points.size() - 1]


## Reads the lane; false while there is none.
func _read_lane() -> bool:
	var lane: Array[Vector2i] = lane_source.call()
	_points.clear()
	_length = 0.0
	for i: int in range(lane.size() - 1, -1, -1):
		_points.append(grid.cell_to_world(lane[i]))
		if _points.size() > 1:
			_length += _points[-1].distance_to(_points[-2])
	return _length > 0.0


func _default_lane() -> Array[Vector2i]:
	var lane: Array[Vector2i] = []
	var spawns: Array[Vector2i] = grid.get_spawn_cells()
	if spawns.is_empty() or not GPathfindingSystem.is_templates_ready():
		return lane
	lane.append(spawns[0])
	lane.append_array(GPathfindingSystem.find_path(spawns[0], 0))
	return lane


func _set_out() -> void:
	if _escort and _leg == 0 and _read_lane():
		_travelled = _camp_at(0)
		GEventBus.caravan_set_out.emit(get_position())


func _on_mission_launched(mission_id: String, modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	_escort = modifiers.has(MODIFIER_ID)
	_lost = false
	_length = 0.0
	_travelled = 0.0
	_strength = numbers.strength
	_leg = 0
	var entry: MissionEntry = GGameDataRegistry.get_mission_entry(mission_id)
	_legs = maxi(1, entry.base_wave_count) if entry != null else 1
	_wave_running = false
	_camped = true
	_under_attack = false
	_blow_waits.clear()
	_set_out()


## The routes stand only after the launch, or already do: both ways are covered.
func _on_templates_ready(_spawn_count: int, _build_duration_ms: float) -> void:
	_set_out()


## Outside the fork the caravan stays where it is, on the new route.
func _on_lane_switched(_fork: Vector2i, _open_lane: int) -> void:
	if not is_active():
		return
	var at: Vector2 = get_position()
	if not _read_lane():
		return
	var nearest: float = INF
	var along: float = 0.0
	for i: int in range(1, _points.size()):
		var on_step: Vector2 = Geometry2D.get_closest_point_to_segment(at, _points[i - 1], _points[i])
		if on_step.distance_to(at) < nearest:
			nearest = on_step.distance_to(at)
			_travelled = along + _points[i - 1].distance_to(on_step)
		along += _points[i - 1].distance_to(_points[i])


func _on_wave_started(wave_number: int, total_waves: int, _wave_difficulty: float) -> void:
	_leg = wave_number
	_legs = maxi(1, total_waves)
	_wave_running = true
	_blow_waits.clear()


func _on_wave_completed(_wave_number: int, _enemies_remaining: int, _was_boss_breached: bool) -> void:
	_wave_running = false
	_under_attack = false
	if is_active():
		_mend(ceili(numbers.strength * numbers.camp_repair_share))


func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	if new_phase != WAVE_PHASE:
		_wave_running = false
	if new_phase == WON_PHASE and is_active():
		GEventBus.caravan_delivered.emit(get_position())
