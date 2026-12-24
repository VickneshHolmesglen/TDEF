class_name LaneSwitch
extends Node

## Forked lanes (lane-switch spec 2026-12-25): on some maps the lane splits in
## two and meets again, and only one of the two is open. The player flips the
## switch at any time; during a wave it then needs a while to be ready again.
## Monsters short of the fork take the open lane, the others walk on.
##
## A lane that stayed closed for a whole wave is overgrown with brambles, which
## slow ground monsters. They last to the end of the first wave the lane is
## open in, so resting the lanes in turn pays off. The side lane starts overgrown.
##
## Grid holds which lane is open and where brambles grow; this class holds the
## rules. Mission-scoped: MissionScene creates one in _ready(). Nothing is saved.
##
## Usage:
## [codeblock]
## var lanes := LaneSwitch.new()
## add_child(lanes)
## lanes.try_switch()
## [/codeblock]

const NUMBERS_PATH: String = "res://assets/data/mission_events/lane_switch.tres"
const WAVE_PHASE: String = "WAVE_ACTIVE"

## The switch's numbers; defaults to NUMBERS_PATH.
var numbers: LaneSwitchResource = null
## The grid the lanes lie on; defaults to the GGrid autoload.
var grid: Grid = null
## Who plans the routes; defaults to the GPathfindingSystem autoload.
var pathfinding: PathfindingSystem = null
## Optional: returns true while the switch may not be flipped (the caravan of an
## escort mission stands in the fork).
var blocked_source: Callable = Callable()

var _cooldown_left: float = 0.0
var _wave_running: bool = false
## Per lane: brambles grow on it / it was open at some point of this wave.
var _overgrown: Array[bool] = [false, false]
var _used: Array[bool] = [false, false]


func _ready() -> void:
	if numbers == null:
		numbers = load(NUMBERS_PATH) as LaneSwitchResource
	if grid == null:
		grid = GGrid
	if pathfinding == null:
		pathfinding = GPathfindingSystem
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)


func _exit_tree() -> void:
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)


## Sets the switch for a new mission: main lane open, side lane overgrown.
func reset() -> void:
	_cooldown_left = 0.0
	_wave_running = false
	_used = [false, false]
	_overgrown = [false, true]
	GEventBus.lane_fork_placed.emit(grid.get_fork_cell())
	_grow()


## True on a map whose lane forks.
func has_fork() -> bool:
	return grid.get_fork_cell() != GridConfig.NO_FORK


## Seconds until the switch works again; 0 when it is ready.
func get_cooldown_left() -> float:
	return _cooldown_left


## True if a click at `point` (world units, on the ground) means the signpost.
## Example: if lanes.is_signpost_at(get_global_mouse_position()): lanes.try_switch()
func is_signpost_at(point: Vector2) -> bool:
	return has_fork() and grid.cell_to_world(grid.get_fork_cell()).distance_to(point) \
			<= numbers.click_reach_cells * grid.get_cell_size()


## Opens the closed lane and closes the open one. Returns false on a map
## without a fork, before the routes stand, while the switch is not ready and
## while blocked_source says so.
func try_switch() -> bool:
	if not has_fork() or not pathfinding.is_templates_ready():
		return false
	if _cooldown_left > 0.0:
		GEventBus.lane_switch_denied.emit(_cooldown_left)
		return false
	if blocked_source.is_valid() and blocked_source.call():
		GEventBus.lane_switch_denied.emit(0.0)
		return false
	var opened: int = 1 - grid.get_open_lane()
	grid.open_lane(opened)
	var changed: Array[Vector2i] = grid.get_fork_lane(0)
	changed.append_array(grid.get_fork_lane(1))
	pathfinding.rebuild_routes(changed)
	if _wave_running:
		_used[opened] = true
		_cooldown_left = numbers.cooldown_s
	GEventBus.lane_switched.emit(grid.get_fork_cell(), opened)
	return true


## Advances the wait by `delta` s. Runs from _process; tests call it directly.
func tick(delta: float) -> void:
	_cooldown_left = maxf(0.0, _cooldown_left - delta)


func _process(delta: float) -> void:
	tick(delta)


func _grow() -> void:
	var cells: Array[Vector2i] = []
	for lane: int in 2:
		if _overgrown[lane]:
			cells.append_array(grid.get_fork_lane(lane))
	grid.set_overgrown_cells(cells)
	GEventBus.lane_brambles_changed.emit(cells)


func _on_mission_launched(_mission_id: String, _modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	reset()


func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	if not has_fork() or (new_phase == WAVE_PHASE) == _wave_running:
		return
	_wave_running = new_phase == WAVE_PHASE
	if _wave_running:
		_used = [false, false]
		_used[grid.get_open_lane()] = true
		return
	_cooldown_left = 0.0
	# The lane that rested the whole wave is overgrown now, the used one trodden.
	_overgrown = [not _used[0], not _used[1]]
	_grow()
