## PathfindingSystem — Autoload #4.
##
## Single authority on navigable routes from monster SPAWN cells to GOAL cells.
## Maintains one RouteTemplate per SPAWN cell; monsters share templates and call
## get_path() for O(1) path slices during WAVE_ACTIVE.
##
## Architecture (ADR-0004, Accepted 2026-05-16):
##   - AStar2D (C++ backed), one instance per SPAWN cell — not NavigationServer2D
##   - route templates built at SCOUT phase start (not in _ready())
##   - deferred dirty rebuild on tower_placed / tower_removed, batched per frame
##   - would_block_all_paths() uses a temp copy — never mutates cached templates
##
## Point ID encoding (binding — row-major):
##   point_id = cell.y * grid_cols + cell.x
##   cell.x = point_id % grid_cols,  cell.y = point_id / grid_cols
##   super_goal_id = grid_cols * grid_rows  (one past the last valid cell ID)
##
## Cell costs (weight_scale in AStar2D):
##   PATH / SPAWN / GOAL          → 1.0
##   unoccupied PLACEABLE         → 10.0
##   closed lane of a fork        → 20.0 (lane-switch spec 2026-12-25)
##   occupied PLACEABLE (tower)   → absent from graph (disabled)
class_name PathfindingSystem
extends Node

const STANDARD_TIER: int = 0
const PLACEABLE_COST: float = 10.0
const PATH_COST: float = 1.0
## Dear enough that no route takes a closed lane, yet still walkable, so
## whoever is on it when it closes walks out.
const CLOSED_LANE_COST: float = 20.0

# Injected in production from global Autoloads; overridden in tests via _inject().
var _grid: Grid = null
var _event_bus: Node = null

# Per-SPAWN route templates and AStar2D instances.
var _templates: Dictionary[Vector2i, RouteTemplate] = {}
var _astar_instances: Dictionary[Vector2i, PathfindingAStar2D] = {}

# Maps every walkable cell to the SPAWN whose route is cheapest to reach by
# walking (Dial flood fill seeded with every template cell, path/placeable weights).
# Built after all templates at SCOUT start and rebuilt after dirty rebuilds.
var _spawn_assignment: Dictionary[Vector2i, Vector2i] = {}

# Maps with several GOALs: routes to one of them, by (from.x, from.y, goal.x, goal.y).
# Filled on demand, emptied by every rebuild.
var _gate_routes: Dictionary[Vector4i, Array] = {}

# Dirty-rebuild state.
var _dirty_templates: Dictionary[Vector2i, bool] = {}
var _rebuild_queued: bool = false
# Union of footprint cells from all batched tower events — becomes path_invalidated payload.
var _pending_affected_cells_set: Dictionary[Vector2i, bool] = {}

# Lifecycle flags.
var _templates_built: bool = false
var _current_phase: String = ""
var _tower_destroyed_during_wave: bool = false

# Footprint cache: tower_id → Array[Vector2i] of occupied cells.
# Needed because tower_removed signal does not carry footprint.
var _tower_footprint_cache: Dictionary[int, Array] = {}

# Per-frame fallback tracking (reset in _physics_process before monster callbacks).
## Public — tests assert this to verify fallback A* fired (reset to "" each physics frame).
var last_fallback_warning: String = ""
var _fallback_count_this_frame: int = 0

## Configurable fallback cap. Default 1 per frame budget analysis (GDD Tuning Knobs).
var pathfinding_max_fallbacks_per_frame: int = 1


func _ready() -> void:
	if _grid == null:
		_grid = GGrid
	if _event_bus == null:
		_event_bus = GEventBus
	_event_bus.mission_phase_changed.connect(_on_mission_phase_changed)
	_event_bus.tower_placed.connect(_on_tower_placed)
	_event_bus.tower_removed.connect(_on_tower_removed)
	_event_bus.tower_destroyed.connect(_on_tower_destroyed)


func _exit_tree() -> void:
	_event_bus.mission_phase_changed.disconnect(_on_mission_phase_changed)
	_event_bus.tower_placed.disconnect(_on_tower_placed)
	_event_bus.tower_removed.disconnect(_on_tower_removed)
	_event_bus.tower_destroyed.disconnect(_on_tower_destroyed)


func _physics_process(_delta: float) -> void:
	last_fallback_warning = ""
	_fallback_count_this_frame = 0


# ---------------------------------------------------------------------------
# Test injection seam
# ---------------------------------------------------------------------------

## Inject Grid and EventBus references before add_child() triggers _ready().
## Tests MUST call this before the node enters the scene tree.
func _inject(grid: Grid, event_bus: Node) -> void:
	_grid = grid
	_event_bus = event_bus


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

## Read-only readiness probe (Mission HUD Story 003, ADR-0020 Criterion A) —
## lets a caller check "are templates already built" without triggering
## find_path()'s own push_error()-and-empty-array behavior for the
## not-yet-ready case. Used by Mission HUD's boot-race fallback: if
## templates_ready fired before Mission HUD finished connecting its own
## subscription, polling this directly still lets the initial route render.
func is_templates_ready() -> bool:
	return _templates_built


var _warned_nonstandard_tier: bool = false


## Returns remaining path from from_cell to GOAL (from_cell excluded).
## Two-value contract: [] means GOAL arrival, unreachable, or fallback cap exhausted.
## Never returns null. O(1) template lookup + O(k) slice. Thread-unsafe — main thread only.
func find_path(from_cell: Vector2i, tier: int) -> Array[Vector2i]:
	if not _templates_built:
		push_error("PathfindingSystem.find_path: called before templates_ready — returning [].")
		return []

	# Warn once per session, not per spawn: every non-STANDARD monster hit this, so
	# a single wave flooded the log with full-backtrace warnings (2026-10-04 smoke check).
	if tier != STANDARD_TIER and not _warned_nonstandard_tier:
		_warned_nonstandard_tier = true
		push_warning("PathfindingSystem.find_path: tier parameter reserved for MVP. Proceeding with STANDARD routing.")

	# Template lookup via spawn assignment.
	if not _spawn_assignment.has(from_cell):
		push_error("PathfindingSystem.find_path: from_cell %s not in _spawn_assignment — possible initialization failure." % str(from_cell))
		return _fallback_get_path(from_cell)

	var spawn_key: Vector2i = _spawn_assignment[from_cell]
	if not _templates.has(spawn_key):
		push_error("PathfindingSystem.find_path: SPAWN %s has no template — partial initialization failure." % str(spawn_key))
		return _fallback_get_path(from_cell)

	var template: RouteTemplate = _templates[spawn_key]
	if template.cell_index_map.has(from_cell):
		# F3 slice — result.assign() preserves Array[Vector2i] type annotation.
		var idx: int = template.cell_index_map[from_cell]
		var result: Array[Vector2i] = []
		result.assign(template.path.slice(idx + 1))
		return result

	# from_cell not in template — monster drifted off-path; attempt fallback A*.
	return _fallback_get_path(from_cell)


## The route from `from_cell` (excluded) to `goal`, whichever GOAL is nearest.
## With a single GOAL, or for a `goal` that is none, this is find_path().
## Example: GPathfindingSystem.find_path_to(spawn_cell, second_gate)
func find_path_to(from_cell: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	var all_goals: Array[Vector2i] = _grid.get_goal_cells()
	if not _templates_built or all_goals.size() < 2 or not all_goals.has(goal):
		return find_path(from_cell, STANDARD_TIER)
	var key := Vector4i(from_cell.x, from_cell.y, goal.x, goal.y)
	if not _gate_routes.has(key):
		var grid_cols: int = _grid.get_grid_cols()
		var super_goal_id: int = grid_cols * _grid.get_grid_rows()
		var goals: Array[Vector2i] = [goal]
		var astar := PathfindingAStar2D.new()
		astar._super_goal_id = super_goal_id
		astar._grid_cols = grid_cols
		astar.goal_cells = goals
		_populate_astar(astar, _grid.get_walkable_cell_map(), goals, super_goal_id, grid_cols)
		var ids: PackedInt64Array = []
		var from_id: int = from_cell.y * grid_cols + from_cell.x
		if astar.has_point(from_id):
			ids = astar.get_id_path(from_id, super_goal_id)
		_gate_routes[key] = _ids_to_cells(ids, super_goal_id, grid_cols).slice(1)
	var route: Array[Vector2i] = []
	route.assign(_gate_routes[key])
	return route


## The routes of every SPAWN to every GOAL, SPAWN cells excluded.
## Example: for route: Array in GPathfindingSystem.get_all_routes(): draw(route)
func get_all_routes() -> Array:
	var routes: Array = []
	for spawn_cell: Vector2i in _grid.get_spawn_cells():
		for goal: Vector2i in _grid.get_goal_cells():
			routes.append(find_path_to(spawn_cell, goal))
	return routes


## One way from a random SPAWN (included) to a random GOAL, or [] before the
## routes stand. `rng` is only asked about the GOAL when there are several.
## Example: lane = GPathfindingSystem.random_lane(_rng)
func random_lane(rng: RandomNumberGenerator) -> Array[Vector2i]:
	var lane: Array[Vector2i] = []
	var spawns: Array[Vector2i] = _grid.get_spawn_cells()
	var goals: Array[Vector2i] = _grid.get_goal_cells()
	if spawns.is_empty() or goals.is_empty() or not _templates_built:
		return lane
	var spawn: Vector2i = spawns[rng.randi_range(0, spawns.size() - 1)]
	var goal: Vector2i = goals[0] if goals.size() == 1 else goals[rng.randi_range(0, goals.size() - 1)]
	lane.append(spawn)
	lane.append_array(find_path_to(spawn, goal))
	return lane


## Returns true if marking cells non-walkable would disconnect any SPAWN from all GOALs.
## When true, also emits tower_placement_blocked(cells, primary_blocking_cell) on EventBus.
## Does NOT mutate cached templates. grid.get_walkable_cell_map() is unchanged after this call.
func would_block_all_paths(cells: Array[Vector2i]) -> bool:
	var blocks: bool = _check_blocks_all_paths(cells)
	if blocks:
		var primary: Vector2i = _find_primary_blocking_cell(cells)
		_event_bus.tower_placement_blocked.emit(cells, primary)
	return blocks


## Internal speculative-block check (no signal emission). Used by would_block_all_paths()
## and by _find_primary_blocking_cell() to test individual cells.
func _check_blocks_all_paths(cells: Array[Vector2i]) -> bool:
	# Step 1: deep copy of live walkability map, excluding PLACEABLE cells so that
	# alternate routes through tower-slot cells cannot mask a true PATH disconnection.
	var full_map: Dictionary[Vector2i, bool] = _grid.get_walkable_cell_map()
	var walkable_copy: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in full_map:
		if _grid.get_cell_type(cell) != Grid.CellType.PLACEABLE:
			walkable_copy[cell] = true
	# Step 2: mark footprint cells non-walkable.
	for c: Vector2i in cells:
		walkable_copy.erase(c)
	# Step 3: re-compute dimensions and super_goal_id.
	var grid_cols: int = _grid.get_grid_cols()
	var grid_rows: int = _grid.get_grid_rows()
	var temp_super_goal_id: int = grid_cols * grid_rows
	# Step 4: populate temp_goal_cells (mandatory before A* query).
	var temp_goal_cells: Array[Vector2i] = _grid.get_goal_cells()
	var spawn_cells: Array[Vector2i] = _grid.get_spawn_cells()
	# Step 5: build standalone temporary AStar2D from walkability copy.
	var temp_astar: PathfindingAStar2D = _create_temp_astar()
	temp_astar._super_goal_id = temp_super_goal_id
	temp_astar._grid_cols = grid_cols
	temp_astar.goal_cells = temp_goal_cells
	_populate_astar(temp_astar, walkable_copy, temp_goal_cells, temp_super_goal_id, grid_cols)
	# Step 6: run A* from each SPAWN — return true if any produces an empty path.
	for spawn_cell: Vector2i in spawn_cells:
		var spawn_id: int = spawn_cell.y * grid_cols + spawn_cell.x
		if not temp_astar.has_point(spawn_id):
			return true
		var id_path: PackedInt64Array = temp_astar.get_id_path(spawn_id, temp_super_goal_id)
		if id_path.is_empty():
			return true
	return false


## Returns the first cell in cells that alone blocks all paths, or Vector2i(-1,-1)
## if no single cell is individually load-bearing (multi-cell interaction block).
func _find_primary_blocking_cell(cells: Array[Vector2i]) -> Vector2i:
	for cell: Vector2i in cells:
		if _check_blocks_all_paths([cell]):
			return cell
	return Vector2i(-1, -1)


## Returns true if a deferred template rebuild is queued but not yet executed.
## WaveManager checks this at INTERMISSION → PRE_WAVE to avoid starting a wave
## while a rebuild is still pending.
func is_rebuild_pending() -> bool:
	return _rebuild_queued


# ---------------------------------------------------------------------------
# EventBus handlers
# ---------------------------------------------------------------------------

func _on_mission_phase_changed(previous_phase: String, new_phase: String, _timestamp: float) -> void:
	_current_phase = new_phase
	match new_phase:
		"SCOUT":
			_clear_all_state()
			_build_all_templates()
		"INTERMISSION":
			# BOSS tower-destruction auto-rebuild (GDD Rule 11).
			if _tower_destroyed_during_wave:
				_tower_destroyed_during_wave = false
				for spawn_cell: Vector2i in _templates:
					_dirty_templates[spawn_cell] = true
				if not _rebuild_queued:
					_rebuild_queued = true
					_rebuild_dirty_templates.call_deferred()
		"DEFEAT", "OUTCOME":
			_clear_all_state()


## Amendment 2026-07-19 (Epic 06 Story 008): tower_placed promoted to a
## TowerPlacedEvent Resource payload.
func _on_tower_placed(payload: TowerPlacedEvent) -> void:
	if _current_phase == "WAVE_ACTIVE":
		push_error("PathfindingSystem: tower_placed received during WAVE_ACTIVE — Grid lock failure detected. Setting _tower_destroyed_during_wave for INTERMISSION recovery.")
		_tower_destroyed_during_wave = true
		return
	# Free placement (2026-11-04): a square off the grid covers more cells than
	# its footprint block; the payload lists them. Older payloads (make()) don't.
	var cells: Array[Vector2i] = payload.covered_cells.duplicate() if not payload.covered_cells.is_empty() \
			else _cells_from_footprint(payload.grid_position, payload.footprint)
	_tower_footprint_cache[payload.tower_id] = cells
	_queue_dirty_rebuild(cells)


func _on_tower_removed(tower_id: int, _grid_position: Vector2i, _archetype: String, _constellation_eligibility_tag: String) -> void:
	if _current_phase == "WAVE_ACTIVE":
		push_error("PathfindingSystem: tower_removed received during WAVE_ACTIVE — Grid lock failure detected.")
		_tower_destroyed_during_wave = true
		return
	var cells: Array[Vector2i] = []
	if _tower_footprint_cache.has(tower_id):
		cells = _tower_footprint_cache[tower_id]
		_tower_footprint_cache.erase(tower_id)
	if not cells.is_empty():
		_queue_dirty_rebuild(cells)


func _on_tower_destroyed(tower_id: int, _grid_position: Vector2i, _archetype: String, _footprint: Array, _constellation_eligibility_tag: String) -> void:
	_tower_footprint_cache.erase(tower_id)
	if _current_phase == "WAVE_ACTIVE":
		# Do NOT rebuild now — defer to INTERMISSION entry (GDD EC-11, Rule 11).
		_tower_destroyed_during_wave = true


# ---------------------------------------------------------------------------
# Template build
# ---------------------------------------------------------------------------

func _build_all_templates() -> void:
	var spawn_cells: Array[Vector2i] = _grid.get_spawn_cells()
	var goal_cells: Array[Vector2i] = _grid.get_goal_cells()

	if spawn_cells.is_empty() or goal_cells.is_empty():
		push_error("PathfindingSystem: mission map has no %s cells — templates not built." % ("SPAWN" if spawn_cells.is_empty() else "GOAL"))
		return

	var build_start: int = Time.get_ticks_usec()
	var grid_cols: int = _grid.get_grid_cols()
	var grid_rows: int = _grid.get_grid_rows()
	var super_goal_id: int = grid_cols * grid_rows
	var walkable_map: Dictionary[Vector2i, bool] = _grid.get_walkable_cell_map()

	for spawn_cell: Vector2i in spawn_cells:
		var astar: PathfindingAStar2D = PathfindingAStar2D.new()
		astar._super_goal_id = super_goal_id
		astar._grid_cols = grid_cols
		astar.goal_cells = goal_cells
		_populate_astar(astar, walkable_map, goal_cells, super_goal_id, grid_cols)
		_astar_instances[spawn_cell] = astar

		var spawn_id: int = spawn_cell.y * grid_cols + spawn_cell.x
		var raw_path_ids: PackedInt64Array = []
		if astar.has_point(spawn_id):
			raw_path_ids = astar.get_id_path(spawn_id, super_goal_id)

		var path: Array[Vector2i] = _ids_to_cells(raw_path_ids, super_goal_id, grid_cols)
		var tmpl := RouteTemplate.new()
		tmpl.build_from_path(path)
		_templates[spawn_cell] = tmpl

	# Path-cost spawn assignment for all walkable cells (pathfinding.md Rule 3).
	_build_spawn_assignment(spawn_cells, walkable_map)

	_templates_built = true
	var build_ms: float = float(Time.get_ticks_usec() - build_start) / 1000.0
	_event_bus.templates_ready.emit(spawn_cells.size(), build_ms)


## Assigns every walkable cell to the SPAWN whose route is cheapest to reach
## by walking (reverse-Dijkstra flood fill, 2026-11-04; replaced a Chebyshev
## Voronoi that ignored walls). Every cell of a route template is seeded at
## cost 0 for its own SPAWN, so a cell on a route always maps to a template
## that contains it and find_path() slices instead of falling back to A*.
## Where lanes share cells, the first SPAWN in get_spawn_cells() order wins;
## the shared tail is the same either way. Step costs are the A* cell weights
## (1 path, 10 placeable), small integers, so a bucket queue (Dial) is exact.
func _build_spawn_assignment(spawn_cells: Array[Vector2i], walkable_map: Dictionary) -> void:
	_spawn_assignment.clear()
	var dist: Dictionary[Vector2i, int] = {}
	var buckets: Array[Array] = [[]]
	for spawn_cell: Vector2i in spawn_cells:
		var seeds: Array[Vector2i] = [spawn_cell]
		if _templates.has(spawn_cell):
			seeds.append_array(_templates[spawn_cell].path)
		for cell: Vector2i in seeds:
			if walkable_map.has(cell) and not dist.has(cell):
				dist[cell] = 0
				_spawn_assignment[cell] = spawn_cell
				buckets[0].append(cell)

	var cost: int = 0
	while cost < buckets.size():
		var bucket: Array = buckets[cost]
		var i: int = 0
		while i < bucket.size():
			var cell: Vector2i = bucket[i]
			i += 1
			if dist[cell] != cost:
				continue  # a cheaper entry for this cell was already expanded
			for offset: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
				var next: Vector2i = cell + offset
				if not walkable_map.has(next):
					continue
				var next_cost: int = cost + int(_cell_weight_scale(next))
				if dist.has(next) and dist[next] <= next_cost:
					continue
				dist[next] = next_cost
				_spawn_assignment[next] = _spawn_assignment[cell]
				while buckets.size() <= next_cost:
					buckets.append([])
				buckets[next_cost].append(next)
		cost += 1


# ---------------------------------------------------------------------------
# Dirty rebuild
# ---------------------------------------------------------------------------

func _queue_dirty_rebuild(footprint_cells: Array[Vector2i]) -> void:
	_mark_dirty_from_footprint(footprint_cells)
	# Accumulate affected cells for the path_invalidated union payload.
	for c: Vector2i in footprint_cells:
		_pending_affected_cells_set[c] = true
	if not _rebuild_queued and not _dirty_templates.is_empty():
		_rebuild_queued = true
		_rebuild_dirty_templates.call_deferred()


func _mark_dirty_from_footprint(footprint_cells: Array[Vector2i]) -> void:
	for spawn_cell: Vector2i in _templates:
		var tmpl: RouteTemplate = _templates[spawn_cell]
		for cell: Vector2i in footprint_cells:
			if tmpl.cell_index_map.has(cell):
				_dirty_templates[spawn_cell] = true
				break
	for key: Vector4i in _gate_routes:
		if footprint_cells.any(func(cell: Vector2i) -> bool: return _gate_routes[key].has(cell)):
			_dirty_templates[Vector2i(key.x, key.y)] = true


func _rebuild_dirty_templates() -> void:
	# Empty-dirty guard: stale deferred call after mission restart.
	if _dirty_templates.is_empty():
		_rebuild_queued = false
		return

	# WAVE_ACTIVE guard: deferred call survived a phase transition.
	if _current_phase == "WAVE_ACTIVE":
		push_error("PathfindingSystem._rebuild_dirty_templates: called during WAVE_ACTIVE — clearing without emitting path_invalidated.")
		_rebuild_queued = false
		_dirty_templates.clear()
		_pending_affected_cells_set.clear()
		return

	_rebuild_dirty_now()


## Rebuilds every route at once, in any phase, and emits path_invalidated with
## `affected_cells`. For changes that never touch walkability (a lane switch);
## tower changes go through the deferred rebuild. No-op before templates_ready.
## Example: GPathfindingSystem.rebuild_routes(GGrid.get_fork_lane(0))
func rebuild_routes(affected_cells: Array[Vector2i]) -> void:
	if not _templates_built:
		return
	for spawn_cell: Vector2i in _templates:
		_dirty_templates[spawn_cell] = true
	for cell: Vector2i in affected_cells:
		_pending_affected_cells_set[cell] = true
	_rebuild_dirty_now()


## `route` with everything after `fork` replaced by the way that is open now.
## A route that has passed the fork by step `from_index`, or never comes to it,
## is returned unchanged.
## Example: entity.current_path = GPathfindingSystem.rerouted(entity.current_path, entity.path_step_index, fork)
func rerouted(route: Array[Vector2i], from_index: int, fork: Vector2i) -> Array[Vector2i]:
	var at: int = route.find(fork, from_index)
	if at < 0:
		return route
	var onward: Array[Vector2i] = find_path(fork, STANDARD_TIER)
	if onward.is_empty():
		return route
	var result: Array[Vector2i] = route.slice(0, at + 1)
	result.append_array(onward)
	return result


func _rebuild_dirty_now() -> void:
	_rebuild_queued = false
	_gate_routes.clear()

	var grid_cols: int = _grid.get_grid_cols()
	var grid_rows: int = _grid.get_grid_rows()
	var super_goal_id: int = grid_cols * grid_rows
	var goal_cells: Array[Vector2i] = _grid.get_goal_cells()
	var walkable_map: Dictionary[Vector2i, bool] = _grid.get_walkable_cell_map()

	var dirty_spawns: Array[Vector2i] = []
	for spawn_cell: Vector2i in _dirty_templates:
		dirty_spawns.append(spawn_cell)
	_dirty_templates.clear()

	for spawn_cell: Vector2i in dirty_spawns:
		if not _astar_instances.has(spawn_cell):
			continue
		var astar: PathfindingAStar2D = _astar_instances[spawn_cell]
		astar.clear()
		astar._super_goal_id = super_goal_id
		astar._grid_cols = grid_cols
		astar.goal_cells = goal_cells
		astar._point_positions.clear()
		_populate_astar(astar, walkable_map, goal_cells, super_goal_id, grid_cols)

		var spawn_id: int = spawn_cell.y * grid_cols + spawn_cell.x
		var raw_path_ids: PackedInt64Array = []
		if astar.has_point(spawn_id):
			raw_path_ids = astar.get_id_path(spawn_id, super_goal_id)

		var path: Array[Vector2i] = _ids_to_cells(raw_path_ids, super_goal_id, grid_cols)
		var tmpl: RouteTemplate = _templates[spawn_cell]
		tmpl.build_from_path(path)

	# Routes and walkable cells changed, so the cost-nearest SPAWN can too.
	_build_spawn_assignment(_grid.get_spawn_cells(), walkable_map)

	# Emit path_invalidated with deduplicated union of all affected cells.
	var affected_cells: Array[Vector2i] = []
	for cell: Vector2i in _pending_affected_cells_set:
		affected_cells.append(cell)
	_pending_affected_cells_set.clear()
	_event_bus.path_invalidated.emit(affected_cells)


# ---------------------------------------------------------------------------
# Fallback A*
# ---------------------------------------------------------------------------

func _fallback_get_path(from_cell: Vector2i) -> Array[Vector2i]:
	# Cap check fires BEFORE incrementing (GDD Rule 15e binding).
	if _fallback_count_this_frame >= pathfinding_max_fallbacks_per_frame:
		return []

	var grid_cols: int = _grid.get_grid_cols()
	var grid_rows: int = _grid.get_grid_rows()
	var super_goal_id: int = grid_cols * grid_rows
	var goal_cells: Array[Vector2i] = _grid.get_goal_cells()
	var walkable_map: Dictionary[Vector2i, bool] = _grid.get_walkable_cell_map()

	var temp_astar: PathfindingAStar2D = _create_fallback_astar()
	temp_astar._super_goal_id = super_goal_id
	temp_astar._grid_cols = grid_cols
	temp_astar.goal_cells = goal_cells
	_populate_astar(temp_astar, walkable_map, goal_cells, super_goal_id, grid_cols)

	var from_id: int = from_cell.y * grid_cols + from_cell.x
	var raw_path_ids: PackedInt64Array = []
	if temp_astar.has_point(from_id):
		raw_path_ids = temp_astar.get_id_path(from_id, super_goal_id)

	_fallback_count_this_frame += 1
	last_fallback_warning = "PathfindingSystem.find_path: fallback A* fired for cell %s — possible level design issue or off-template drift." % str(from_cell)
	push_warning(last_fallback_warning)

	if raw_path_ids.is_empty():
		return []
	var result: Array[Vector2i] = _ids_to_cells(raw_path_ids, super_goal_id, grid_cols)
	# Fallback returns the full path including from_cell (index 0); skip it to match template contract.
	if not result.is_empty() and result[0] == from_cell:
		var sliced: Array[Vector2i] = []
		sliced.assign(result.slice(1))
		return sliced
	return result


# ---------------------------------------------------------------------------
# AStar2D population helper
# ---------------------------------------------------------------------------

func _populate_astar(astar: PathfindingAStar2D, walkable_map: Dictionary[Vector2i, bool],
		goal_cells: Array[Vector2i], super_goal_id: int, grid_cols: int) -> void:
	# Add all walkable cells.
	for cell: Vector2i in walkable_map:
		var point_id: int = cell.y * grid_cols + cell.x
		var weight_scale: float = _cell_weight_scale(cell)
		var pos: Vector2 = Vector2(float(cell.x), float(cell.y))
		astar.add_point(point_id, pos, weight_scale)
		astar._point_positions[point_id] = pos

	# Add cardinal edges (right and down only — bidirectional covers the reverse).
	for cell: Vector2i in walkable_map:
		var right: Vector2i = Vector2i(cell.x + 1, cell.y)
		var down: Vector2i = Vector2i(cell.x, cell.y + 1)
		var cell_id: int = cell.y * grid_cols + cell.x
		if walkable_map.has(right):
			astar.connect_points(cell_id, right.y * grid_cols + right.x, true)
		if walkable_map.has(down):
			astar.connect_points(cell_id, down.y * grid_cols + down.x, true)

	# Add super-goal node (zero weight — virtual sink).
	astar.add_point(super_goal_id, Vector2.ZERO, 0.0)
	astar._point_positions[super_goal_id] = Vector2.ZERO

	# Connect each GOAL cell to super-goal (one-directional: GOAL → super-goal).
	for g: Vector2i in goal_cells:
		var g_id: int = g.y * grid_cols + g.x
		if astar.has_point(g_id):
			astar.connect_points(g_id, super_goal_id, false)


func _cell_weight_scale(cell: Vector2i) -> float:
	var ct: int = _grid.get_cell_type(cell)
	match ct:
		Grid.CellType.PLACEABLE:
			return PLACEABLE_COST
		_:
			return CLOSED_LANE_COST if _grid.is_closed_lane(cell) else PATH_COST


# ---------------------------------------------------------------------------
# Utility
# ---------------------------------------------------------------------------

func _ids_to_cells(id_path: PackedInt64Array, super_goal_id: int, grid_cols: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for id: int in id_path:
		if id == super_goal_id:
			continue
		result.append(Vector2i(id % grid_cols, id / grid_cols))
	return result


func _cells_from_footprint(top_left: Vector2i, size: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for col: int in range(size.x):
		for row: int in range(size.y):
			cells.append(top_left + Vector2i(col, row))
	return cells


func _clear_all_state() -> void:
	_templates.clear()
	_gate_routes.clear()
	_astar_instances.clear()
	_spawn_assignment.clear()
	_dirty_templates.clear()
	_pending_affected_cells_set.clear()
	_tower_footprint_cache.clear()
	_rebuild_queued = false
	_templates_built = false
	_tower_destroyed_during_wave = false


# ---------------------------------------------------------------------------
# Test seams (virtual factory methods — override in test subclasses)
# ---------------------------------------------------------------------------

## Factory for the fallback A* instance in get_path() (Rule 15e).
## Override in tests to inject a pre-configured instance with empty goal_cells (AC-22b).
func _create_fallback_astar() -> PathfindingAStar2D:
	return PathfindingAStar2D.new()


## Factory for the temporary A* instance in would_block_all_paths() (Rule 9).
## Override in tests to inject a pre-configured instance with empty goal_cells (AC-22).
func _create_temp_astar() -> PathfindingAStar2D:
	return PathfindingAStar2D.new()
