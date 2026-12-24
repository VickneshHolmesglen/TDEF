class_name LaneFork
extends RefCounted

## Splits a generated lane in two for a stretch (lane-switch spec 2026-12-25).
## MapGenerator calls it on the maps whose MissionEntry.lane_fork is set.
##
## The side lane leaves the main lane at the fork and comes back to it further
## on. In between it keeps at least one cell of ground to any other lane cell,
## so monsters can't cross over and there is room to build between the two.

## Fewest cells of a lane between fork and meeting point, both ends excluded.
const MIN_CELLS: int = 5
## Lane cells before the fork and after the meeting point.
const END_MARGIN: int = 2
## How much longer one lane may be than the other.
const MAX_LENGTH_RATIO: float = 1.6
const SIDES: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]


## Finds the roomiest fork of `lane` (spawn end first) and writes it to
## `config` (fork_cell, fork_main, fork_side). Returns false, with `config`
## unchanged, when the lane leaves no room or a shortcut would beat it.
## Example: if LaneFork.carve(config, path, rng): ...
static func carve(config: GridConfig, lane: Array[Vector2i], rng: RandomNumberGenerator) -> bool:
	var on_lane: Dictionary[Vector2i, int] = {}
	for i: int in lane.size():
		on_lane[lane[i]] = i
	var forks: Array[Dictionary] = []
	for i: int in range(END_MARGIN, lane.size() - END_MARGIN - MIN_CELLS - 1):
		_find_forks(config, lane, on_lane, i, rng, forks)
	forks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["worth"] > b["worth"])
	for fork: Dictionary in forks.slice(0, 6):
		var side: Array[Vector2i] = fork["side"]
		var main: Array[Vector2i] = lane.slice(int(fork["from"]) + 1, int(fork["to"]))
		var detour: Array[Vector2i] = lane.slice(0, int(fork["from"]) + 1)
		detour.append_array(side)
		detour.append_array(lane.slice(int(fork["to"])))
		if _is_route(config, lane, side) and _is_route(config, detour, main):
			config.fork_cell = lane[int(fork["from"])]
			config.fork_main = main
			config.fork_side = side
			return true
	return false


## Adds to `forks` the best side lane that leaves `lane` at index `from`: a
## flood fill over the free ground, read back from every cell that touches the
## lane again further on.
static func _find_forks(config: GridConfig, lane: Array[Vector2i], on_lane: Dictionary[Vector2i, int], from: int,
		rng: RandomNumberGenerator, forks: Array[Dictionary]) -> void:
	var came_from: Dictionary[Vector2i, Vector2i] = {}
	var steps: Dictionary[Vector2i, int] = {}
	var queue: Array[Vector2i] = []
	for side: Vector2i in SIDES:
		var start: Vector2i = lane[from] + side
		if _is_inside(config, start) and not on_lane.has(start) and _touched(start, on_lane) == [from]:
			came_from[start] = lane[from]
			steps[start] = 1
			queue.append(start)
	var best: Dictionary = {}
	var head: int = 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		for side: Vector2i in SIDES:
			var next: Vector2i = cell + side
			if not _is_inside(config, next) or on_lane.has(next) or steps.has(next):
				continue
			var touched: Array[int] = _touched(next, on_lane)
			if touched.size() > 1 or (touched.size() == 1 and touched[0] <= from):
				continue
			steps[next] = steps[cell] + 1
			came_from[next] = cell
			if touched.is_empty():
				queue.append(next)
				continue
			var main_cells: int = touched[0] - from - 1
			var side_cells: int = steps[next]
			if touched[0] >= lane.size() - END_MARGIN or mini(main_cells, side_cells) < MIN_CELLS \
					or maxi(main_cells, side_cells) > mini(main_cells, side_cells) * MAX_LENGTH_RATIO:
				continue
			# Long lanes of about the same length are the best choice to have.
			var worth: float = main_cells + side_cells - 1.5 * absi(main_cells - side_cells) + rng.randf()
			if best.is_empty() or worth > best["worth"]:
				best = {"worth": worth, "from": from, "to": touched[0], "end": next}
	if best.is_empty():
		return
	var way: Array[Vector2i] = []
	var at: Vector2i = best["end"]
	while at != lane[from]:
		way.push_front(at)
		at = came_from[at]
	best["side"] = way
	forks.append(best)


static func _is_inside(config: GridConfig, cell: Vector2i) -> bool:
	return cell.x >= 1 and cell.y >= 1 and cell.x <= config.cols - 2 and cell.y <= config.rows - 2


## Lane indices `cell` is right beside.
static func _touched(cell: Vector2i, on_lane: Dictionary[Vector2i, int]) -> Array[int]:
	var found: Array[int] = []
	for side: Vector2i in SIDES:
		if on_lane.has(cell + side):
			found.append(on_lane[cell + side])
	return found


## True if monsters really walk `route` while `closed` is closed: with
## PathfindingSystem's costs, crossing open ground is nowhere cheaper.
static func _is_route(config: GridConfig, route: Array[Vector2i], closed: Array[Vector2i]) -> bool:
	var astar := AStarGrid2D.new()
	astar.region = Rect2i(1, 1, config.cols - 2, config.rows - 2)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	astar.update()
	astar.fill_weight_scale_region(astar.region, PathfindingSystem.PLACEABLE_COST)
	for cell: Vector2i in route:
		astar.set_point_weight_scale(cell, PathfindingSystem.PATH_COST)
	for cell: Vector2i in closed:
		astar.set_point_weight_scale(cell, PathfindingSystem.CLOSED_LANE_COST)
	return astar.get_id_path(route[0], route[route.size() - 1]) == route
