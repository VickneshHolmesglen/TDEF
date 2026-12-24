class_name AmbushGroups
extends Node

## Mission events, slice 2 (2026-12-08): ambush groups. From wave FIRST_WAVE
## on, a wave start may roll an ambush. ANNOUNCE_DELAY s into the wave the
## ambush is announced (toast + a warning marker at an entry on the map edge
## with an arrow to where it meets the lane), WARNING_SECONDS later a small
## pack charges in from that edge, cuts straight across open ground to the
## lane and follows it to the gate. The pack is made of the wave's own
## regular ground monster, so it fits every map's roster.
##
## Entry rule (plan_entry): the map-edge cell nearest (over open, flat, dry,
## tower-free ground, at least MIN_APPROACH_CELLS steps) to a lane cell
## 30-60 % of the way to the gate, and at least MIN_GAP_FROM_LANE_ENDS
## cells from the spawn and the gate. None reachable (a fully built-up map)
## means no ambush this wave.
##
## Drop rule: CHANCE per eligible wave, guaranteed after PITY_MISSES misses.
## Pack kills pay PACK_REWARD_MULT of a normal kill's XP and drops (no affix
## roll), like a boss's summoned adds: the pack is pressure, not a bonus wave.
##
## Mission-scoped: MissionScene creates one. Nothing is saved.
##
## Usage:
## [codeblock]
## var ambush := AmbushGroups.new()
## add_child(ambush)  # wires itself to the EventBus, MonsterManager and GGrid
## [/codeblock]

const GROUP_NAME: StringName = &"ambush_groups"
const END_PHASES: Array[String] = ["MISSION_COMPLETE", "DEFEAT", "SANCTUARY"]
## First wave that can roll an ambush.
const FIRST_WAVE: int = 3
const CHANCE: float = 0.3
## Misses in a row after which the next eligible wave always rolls one.
const PITY_MISSES: int = 3
## Seconds into the wave before the ambush is announced.
const ANNOUNCE_DELAY: float = 4.0
## Seconds between the announcement and the pack breaking out.
const WARNING_SECONDS: float = 5.0
## Seconds between pack members stepping out.
const SPAWN_INTERVAL: float = 0.45
## Pack size = PACK_BASE + (wave - FIRST_WAVE) / PACK_WAVES_PER_EXTRA, capped.
const PACK_BASE: int = 3
const PACK_WAVES_PER_EXTRA: int = 4
const PACK_MAX: int = 5
## Share of a normal kill's XP and drops a pack kill pays (see
## MonsterManager.PHASE_SUMMON_REWARD_MULT). Balance 2026-12-08: about 2.4
## ambushes x 3 runners per 8-wave mission at half pay is ~+10 % standard-kill
## rewards on The Gap (34 standard kills), checked with progression_sim.
const PACK_REWARD_MULT: float = 0.5
## Fewest steps from the lane to the map-edge entry (shorter runs are skipped).
const MIN_APPROACH_CELLS: int = 2
## The entry keeps at least this many cells (Chebyshev) from the lane's spawn
## and gate ends, so it reads as a flank and not as a second gate or spawn.
const MIN_GAP_FROM_LANE_ENDS: int = 4
## Share of the lane (by cells) where the pack may join it.
const JOIN_FROM: float = 0.3
const JOIN_TO: float = 0.6

enum State { IDLE, PENDING, WARNING, SPAWNING }

const _DIRECTIONS: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]

## The grid entries are planned on; defaults to the GGrid autoload.
var grid: Grid = null
## Returns the lane (Array[Vector2i], spawn cell first) the pack joins.
## Default: a random spawn cell's route from GPathfindingSystem.
var lane_source: Callable
## Called as (monster_id, route, wave_index, difficulty_tier, reward_scalar)
## for each pack member. Default: MonsterManager.spawn_on_route.
var spawn_sink: Callable

## False on maps whose MissionEntry turns mission events off (the_gap):
## roll never starts an ambush. Set on mission_launched.
var events_enabled: bool = true

var _state: State = State.IDLE
var _timer: float = 0.0
var _misses: int = 0
var _wave: int = 0
var _pack_size: int = 0
var _spawned: int = 0
var _route: Array[Vector2i] = []
var _pack_monster_id: StringName = &""
var _difficulty_tier: int = 0
var _reward_scalar: float = 1.0
var _rng := RandomNumberGenerator.new()


## The mission's AmbushGroups, or null outside a mission.
static func find(tree: SceneTree) -> AmbushGroups:
	return tree.get_first_node_in_group(GROUP_NAME) as AmbushGroups if tree != null else null


## Pack size for an ambush in `wave_number`.
## Example: AmbushGroups.pack_size_for_wave(7) == 4
static func pack_size_for_wave(wave_number: int) -> int:
	return mini(PACK_MAX, PACK_BASE + maxi(wave_number - FIRST_WAVE, 0) / PACK_WAVES_PER_EXTRA)


## Plans where an ambush joins `lane` (spawn cell first, gate last) on `on_grid`.
## A breadth-first search over open ground (build cells, flat, dry, no tower)
## from every lane cell in the JOIN_FROM..JOIN_TO band finds the nearest map
## edge cell at least MIN_APPROACH_CELLS steps out (an open cell on the grid
## boundary or next to the map's BLOCKED outer ring; the pack then steps out
## of that ring cell). Returns {"approach": Array[Vector2i] (map-edge entry
## first, the lane cell last), "join_index":
## int (index of that lane cell)}, or {} when no such edge cell is reachable.
## Ties between equally near edge cells are broken with `rng`.
static func plan_entry(on_grid: Grid, lane: Array[Vector2i], rng: RandomNumberGenerator) -> Dictionary:
	var n: int = lane.size()
	if n < 4:
		return {}
	var parent: Dictionary[Vector2i, Vector2i] = {}
	var dist: Dictionary[Vector2i, int] = {}
	var source_index: Dictionary[Vector2i, int] = {}
	var frontier: Array[Vector2i] = []
	for i: int in range(floori(JOIN_FROM * n), mini(floori(JOIN_TO * n), n - 2) + 1):
		if not dist.has(lane[i]):
			dist[lane[i]] = 0
			source_index[lane[i]] = i
			frontier.append(lane[i])
	var found: Array[Vector2i] = []
	var depth: int = 0
	while not frontier.is_empty() and found.is_empty():
		depth += 1
		var next: Array[Vector2i] = []
		for cell: Vector2i in frontier:
			for dir: Vector2i in _DIRECTIONS:
				var step: Vector2i = cell + dir
				if dist.has(step) or not _is_open_ground(on_grid, step):
					continue
				dist[step] = depth
				parent[step] = cell
				next.append(step)
				if depth >= MIN_APPROACH_CELLS and _edge_exit(on_grid, step) != Vector2i(-1, -1) 						and _cells_apart(step, lane[0]) >= MIN_GAP_FROM_LANE_ENDS 						and _cells_apart(step, lane[n - 1]) >= MIN_GAP_FROM_LANE_ENDS:
					found.append(step)
		frontier = next
	if found.is_empty():
		return {}
	var cell: Vector2i = found[rng.randi_range(0, found.size() - 1)]
	var approach: Array[Vector2i] = [cell]
	var exit: Vector2i = _edge_exit(on_grid, cell)
	if exit != cell:
		approach.push_front(exit)
	while parent.has(cell):
		cell = parent[cell]
		approach.append(cell)
	return {"approach": approach, "join_index": source_index[cell]}


## Open ground a pack can cross: a build cell, flat, dry, without a tower or rubble.
static func _is_open_ground(on_grid: Grid, cell: Vector2i) -> bool:
	return on_grid.is_in_bounds(cell) 			and on_grid.get_cell_type(cell) == Grid.CellType.PLACEABLE 			and on_grid.get_occupant(cell) == -1 			and on_grid.get_height_level(cell) == 0 			and not on_grid.is_water(cell) and not on_grid.is_rubble(cell)


## The map-edge cell a pack steps out of next to open cell `cell`: a BLOCKED
## cell on the map's outer ring (shipped maps are framed by one), or `cell`
## itself when it sits on the grid boundary. Vector2i(-1, -1) when neither.
static func _edge_exit(on_grid: Grid, cell: Vector2i) -> Vector2i:
	for dir: Vector2i in _DIRECTIONS:
		var out: Vector2i = cell + dir
		if not on_grid.is_in_bounds(out):
			return cell
		if _on_outer_ring(on_grid, out) and on_grid.get_cell_type(out) == Grid.CellType.BLOCKED:
			return out
	return Vector2i(-1, -1)


static func _cells_apart(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


static func _on_outer_ring(on_grid: Grid, cell: Vector2i) -> bool:
	return cell.x == 0 or cell.y == 0 			or cell.x == on_grid.get_grid_cols() - 1 or cell.y == on_grid.get_grid_rows() - 1


func _ready() -> void:
	add_to_group(GROUP_NAME)
	_rng.randomize()
	if grid == null:
		grid = GGrid
	if not lane_source.is_valid():
		lane_source = _default_lane
	if not spawn_sink.is_valid():
		spawn_sink = _default_spawn
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.wave_started.connect(_on_wave_started)
	GEventBus.wave_completed.connect(_on_wave_completed)
	GEventBus.monster_spawn_requested.connect(_on_monster_spawn_requested)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)
	GEventBus.lane_switched.connect(_on_lane_switched)


func _exit_tree() -> void:
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.wave_started.disconnect(_on_wave_started)
	GEventBus.wave_completed.disconnect(_on_wave_completed)
	GEventBus.monster_spawn_requested.disconnect(_on_monster_spawn_requested)
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)
	GEventBus.lane_switched.disconnect(_on_lane_switched)


## Seeds the roll and the entry pick (tests; a mission seeds randomly).
func set_seed(seed_value: int) -> void:
	_rng.seed = seed_value


## Sets the monster the pack is made of and its spawn scaling (normally
## learned from the wave's own spawn requests).
func set_pack_monster(monster_id: StringName, difficulty_tier: int = 0, reward_scalar: float = 1.0) -> void:
	_pack_monster_id = monster_id
	_difficulty_tier = difficulty_tier
	_reward_scalar = reward_scalar


## Current step of the ambush (IDLE when none is under way).
func get_state() -> State:
	return _state


## The planned route (map-edge entry first) of the ambush under way, or [].
func get_route() -> Array[Vector2i]:
	return _route.duplicate()


## Rolls the ambush for the start of `wave_number`. Returns true when one is
## now pending (announced ANNOUNCE_DELAY s later). Never on a map whose
## MissionEntry turns mission events off.
func roll(wave_number: int) -> bool:
	if not events_enabled or wave_number < FIRST_WAVE or _state != State.IDLE:
		return false
	if _misses < PITY_MISSES and _rng.randf() >= CHANCE:
		_misses += 1
		return false
	_misses = 0
	start(wave_number)
	return true


## Starts an ambush for `wave_number` now (skips the roll; QA and tests).
func start(wave_number: int) -> void:
	_wave = wave_number
	_state = State.PENDING
	_timer = ANNOUNCE_DELAY


## Stops the ambush under way; a shown warning is withdrawn (ambush_cancelled).
func cancel() -> void:
	var was_warning: bool = _state == State.WARNING
	_state = State.IDLE
	_route.clear()
	if was_warning:
		GEventBus.ambush_cancelled.emit()


## Advances the ambush by `delta` s. Runs from _process; tests call it directly.
func tick(delta: float) -> void:
	if _state == State.IDLE:
		return
	_timer -= delta
	while _state != State.IDLE and _timer <= 0.0:
		match _state:
			State.PENDING:
				if not _announce():
					return
			State.WARNING:
				_state = State.SPAWNING
				_spawned = 0
				_timer = 0.0
				GEventBus.ambush_sprung.emit(grid.cell_to_world(_route[0]), _pack_size)
			State.SPAWNING:
				spawn_sink.call(_pack_monster_id, _route.duplicate(), _wave, _difficulty_tier, _reward_scalar * PACK_REWARD_MULT)
				_spawned += 1
				_timer += SPAWN_INTERVAL
				if _spawned >= _pack_size:
					_state = State.IDLE
					_route.clear()


func _process(delta: float) -> void:
	tick(delta)


## PENDING -> WARNING. Waits (a second at a time) while the wave hasn't named
## a pack monster yet; drops the ambush when the map has no clear entry.
func _announce() -> bool:
	if _pack_monster_id == &"":
		_timer = 1.0
		return false
	var lane: Array[Vector2i] = lane_source.call()
	var plan: Dictionary = plan_entry(grid, lane, _rng)
	if plan.is_empty():
		_state = State.IDLE
		return false
	var approach: Array[Vector2i] = plan["approach"]
	_route = approach.duplicate()
	_route.append_array(lane.slice(int(plan["join_index"]) + 1))
	_pack_size = pack_size_for_wave(_wave)
	_state = State.WARNING
	_timer += WARNING_SECONDS
	var points := PackedVector2Array()
	for cell: Vector2i in approach:
		points.append(grid.cell_to_world(cell))
	GEventBus.ambush_announced.emit(points, WARNING_SECONDS, _pack_size)
	return true


## A pack still to come follows the lane that is open now.
func _on_lane_switched(fork: Vector2i, _open_lane: int) -> void:
	_route = GPathfindingSystem.rerouted(_route, 0, fork)


func _default_lane() -> Array[Vector2i]:
	var lane: Array[Vector2i] = []
	var spawns: Array[Vector2i] = grid.get_spawn_cells()
	if spawns.is_empty() or not GPathfindingSystem.is_templates_ready():
		return lane
	var spawn: Vector2i = spawns[_rng.randi_range(0, spawns.size() - 1)]
	lane.append(spawn)
	lane.append_array(GPathfindingSystem.find_path(spawn, 0))
	return lane


func _default_spawn(monster_id: StringName, route: Array[Vector2i], wave_index: int,
		difficulty_tier: int, reward_scalar: float) -> void:
	var manager := get_tree().get_first_node_in_group(MonsterManager.GROUP_NAME) as MonsterManager
	if manager != null:
		manager.spawn_on_route(monster_id, route, wave_index, difficulty_tier, reward_scalar)


func _on_mission_launched(mission_id: String, _modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	cancel()
	_misses = 0
	events_enabled = MissionEntry.events_enabled_for(GGameDataRegistry.get_mission_entry(mission_id))
	_pack_monster_id = &""


func _on_wave_started(wave_number: int, _total_waves: int, _wave_difficulty: float) -> void:
	roll(wave_number)


func _on_wave_completed(_wave_number: int, _enemies_remaining: int, _was_boss_breached: bool) -> void:
	cancel()


## Learns the pack monster from the wave's regular ground spawns.
func _on_monster_spawn_requested(payload: MonsterSpawnRequest) -> void:
	var res: MonsterResource = GGameDataRegistry.get_monster_resource(payload.monster_id)
	if res == null or res.tier != 0 or res.is_flying():
		return
	set_pack_monster(payload.monster_id, payload.difficulty_tier, payload.wave_reward_scalar)


func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	if new_phase in END_PHASES:
		cancel()
