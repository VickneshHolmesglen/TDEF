class_name SceneryBirds
extends Node2D

## Living scenery, slice 1 (2026-12-10): small flocks of birds perched on the
## grass beside the lane. They peck and hop while it is quiet; when a monster
## (or the hero) comes within SCATTER_RADIUS_CELLS they burst up and away from
## it with flapping wings, fly off the map, and a while later glide back in to
## a free perch. Purely cosmetic: no gameplay reads this node.
##
## Positions are flat-map world points (like monsters and towers); drawing
## lifts them by `lift_source` so birds sit on the 3D terrain.
## MissionScene adds one per mission start under its dynamic visuals root.
## Example:
##   var birds := SceneryBirds.new()
##   root.add_child(birds)
##   birds.threat_source = func() -> PackedVector2Array: return points
##   birds.setup(GGrid)

enum FlockState { PERCHED, SCATTERING, AWAY, LANDING }

## A threat inside this many cells of a flock's perch sends it up.
const SCATTER_RADIUS_CELLS: float = 2.0
## Perches sit between these many cells (Chebyshev) from the nearest lane cell.
const PERCH_MIN_LANE_CELLS: int = 1
const PERCH_MAX_LANE_CELLS: int = 3
## Perches of two flocks are at least this many cells apart.
const PERCH_SPACING_CELLS: float = 4.0
## One flock per this many candidate perch cells, clamped to MIN..MAX_FLOCKS.
const CELLS_PER_FLOCK: int = 30
const MIN_FLOCKS: int = 3
const MAX_FLOCKS: int = 6
const MIN_BIRDS: int = 3
const MAX_BIRDS: int = 5
## Birds spread over this fraction of a cell around the perch centre.
const PERCH_SPREAD: float = 0.38
## Seconds between threat checks (cheap, but no need to run every frame).
const CHECK_INTERVAL: float = 0.1
## Take-off: each bird leaves up to this much later than the first.
const TAKEOFF_STAGGER: float = 0.14
const FLY_OFF_SECONDS: float = 1.8
const FLY_SPEED_MIN: float = 150.0
const FLY_SPEED_MAX: float = 220.0
const CLIMB_SPEED_MIN: float = 95.0
const CLIMB_SPEED_MAX: float = 140.0
## Birds start fading this far into the fly-off.
const FADE_FROM: float = 1.1
const RETURN_DELAY_MIN: float = 8.0
const RETURN_DELAY_MAX: float = 14.0
## Re-check delay when no perch is free on return.
const RETRY_DELAY: float = 3.0
const LANDING_SECONDS: float = 1.3
const LANDING_DISTANCE: float = 190.0
const LANDING_HEIGHT: float = 130.0
const FLAP_HZ_FLYING: float = 9.0
const HOP_INTERVAL_MIN: float = 1.2
const HOP_INTERVAL_MAX: float = 3.6
const HOP_SECONDS: float = 0.24
const HOP_HEIGHT: float = 5.0
const HOP_SHIFT: float = 5.0
## Drawing: body length in world px (a cell is 64).
const BODY_LENGTH: float = 20.0
const OUTLINE: Color = Color(0.1, 0.07, 0.06)
## Painted-vector bird tones (ADR-0045): sparrow, crow-grey, finch. Back
## colours and the matching belly colours.
const PLUMAGE_BACKS: Array[Color] = [Color(0.42, 0.3, 0.22), Color(0.22, 0.22, 0.26), Color(0.62, 0.38, 0.2)]
const PLUMAGE_BELLIES: Array[Color] = [Color(0.86, 0.76, 0.6), Color(0.52, 0.52, 0.58), Color(0.95, 0.82, 0.58)]
const BEAK: Color = Color(0.95, 0.72, 0.25)
const SHADOW: Color = Color(0.0, 0.0, 0.0, 0.22)

## Returns the flat-map positions birds flee from (monsters, the hero).
var threat_source: Callable = Callable()
## Returns the screen lift (px) of the terrain at a flat-map point.
var lift_source: Callable = Callable()

var _cell_size: float = 64.0
var _candidates: Array[Vector2i] = []
var _is_free: Callable = Callable()
var _to_world: Callable = Callable()
var _rng := RandomNumberGenerator.new()
var _flocks: Array[Dictionary] = []
var _check_timer: float = 0.0
var _time: float = 0.0


## Picks perches beside the lane and seats the flocks on them.
## grid: anything with get_grid_cols/rows, get_cell_type, is_water,
## is_placeable, cell_to_world and get_cell_size (GGrid in the game).
## rng_seed: 0 picks a random layout.
func setup(grid: Object, rng_seed: int = 0) -> void:
	if rng_seed != 0:
		_rng.seed = rng_seed
	else:
		_rng.randomize()
	_cell_size = grid.call(&"get_cell_size")
	_is_free = Callable(grid, &"is_placeable")
	_to_world = Callable(grid, &"cell_to_world")
	_candidates = perch_candidates(grid)
	_flocks.clear()
	var wanted: int = clampi(int(float(_candidates.size()) / CELLS_PER_FLOCK), MIN_FLOCKS, MAX_FLOCKS)
	var pool: Array[Vector2i] = _candidates.duplicate()
	_shuffle(pool)
	for cell: Vector2i in pool:
		if _flocks.size() >= wanted:
			break
		if _perch_taken(cell, -1):
			continue
		_flocks.append(_new_flock(cell))
	queue_redraw()


## Cells a flock may perch on: open grass (PLACEABLE, dry, no tower) within
## PERCH_MIN..MAX_LANE_CELLS of a lane cell. Sorted by row then column.
static func perch_candidates(grid: Object) -> Array[Vector2i]:
	var cols: int = grid.call(&"get_grid_cols")
	var rows: int = grid.call(&"get_grid_rows")
	var lane: Array[Vector2i] = []
	for row: int in range(rows):
		for col: int in range(cols):
			var type: int = grid.call(&"get_cell_type", Vector2i(col, row))
			if type == Grid.CellType.PATH or type == Grid.CellType.SPAWN or type == Grid.CellType.GOAL:
				lane.append(Vector2i(col, row))
	var out: Array[Vector2i] = []
	for row: int in range(rows):
		for col: int in range(cols):
			var cell := Vector2i(col, row)
			if grid.call(&"get_cell_type", cell) != Grid.CellType.PLACEABLE:
				continue
			if grid.call(&"is_water", cell) or not grid.call(&"is_placeable", cell):
				continue
			var near: int = 1 << 20
			for l: Vector2i in lane:
				near = mini(near, maxi(absi(l.x - col), absi(l.y - row)))
			if near >= PERCH_MIN_LANE_CELLS and near <= PERCH_MAX_LANE_CELLS:
				out.append(cell)
	return out


## Number of flocks on the map.
func flock_count() -> int:
	return _flocks.size()


## State of flock `index` (a FlockState value).
func flock_state(index: int) -> FlockState:
	return _flocks[index]["state"]


## Perch cell of flock `index`.
func flock_perch(index: int) -> Vector2i:
	return _flocks[index]["perch"]


## Birds of flock `index`: each a Dictionary with "pos" (flat-map Vector2),
## "height" (px above the ground) and "alpha".
func flock_birds(index: int) -> Array[Dictionary]:
	return _flocks[index]["birds"]


## Advances every flock by `delta` seconds. Called from _process; tests call
## it directly to step time.
func step(delta: float) -> void:
	_time += delta
	_check_timer -= delta
	var check: bool = _check_timer <= 0.0
	if check:
		_check_timer = CHECK_INTERVAL
	var threats := PackedVector2Array()
	if check and threat_source.is_valid():
		threats = threat_source.call()
	for i: int in range(_flocks.size()):
		_step_flock(i, delta, check, threats)
	queue_redraw()


func _process(delta: float) -> void:
	step(delta)


func _step_flock(index: int, delta: float, check: bool, threats: PackedVector2Array) -> void:
	var flock: Dictionary = _flocks[index]
	flock["timer"] = float(flock["timer"]) - delta
	match flock["state"] as FlockState:
		FlockState.PERCHED:
			for bird: Dictionary in flock["birds"]:
				_step_idle(bird, delta)
			if check:
				var centre: Vector2 = _to_world.call(flock["perch"])
				var threat: Vector2 = _nearest_threat(centre, threats)
				if threat != Vector2.INF:
					_scatter(flock, threat)
				elif not _is_free.call(flock["perch"]):
					_scatter(flock, centre + Vector2(0.0, 1.0))  # a tower went up on the perch
		FlockState.SCATTERING:
			for bird: Dictionary in flock["birds"]:
				_step_flying_off(bird, delta)
			if float(flock["timer"]) <= 0.0:
				flock["state"] = FlockState.AWAY
				flock["timer"] = _rng.randf_range(RETURN_DELAY_MIN, RETURN_DELAY_MAX)
		FlockState.AWAY:
			if float(flock["timer"]) <= 0.0 and check:
				_try_return(index, threats)
		FlockState.LANDING:
			var t: float = clampf(1.0 - float(flock["timer"]) / LANDING_SECONDS, 0.0, 1.0)
			var eased: float = 1.0 - pow(1.0 - t, 3.0)
			for bird: Dictionary in flock["birds"]:
				var home: Vector2 = bird["home"]
				var from: Vector2 = bird["from"]
				bird["pos"] = from.lerp(home, eased)
				bird["height"] = LANDING_HEIGHT * (1.0 - eased)
				bird["alpha"] = clampf(t * 2.5, 0.0, 1.0)
				bird["flap"] = float(bird["flap"]) + delta * FLAP_HZ_FLYING * (1.0 - 0.6 * t)
			if t >= 1.0:
				flock["state"] = FlockState.PERCHED
				for bird: Dictionary in flock["birds"]:
					bird["height"] = 0.0
					bird["alpha"] = 1.0


func _nearest_threat(centre: Vector2, threats: PackedVector2Array) -> Vector2:
	var radius: float = SCATTER_RADIUS_CELLS * _cell_size
	var best: Vector2 = Vector2.INF
	var best_d: float = radius * radius
	for p: Vector2 in threats:
		var d: float = centre.distance_squared_to(p)
		if d <= best_d:
			best_d = d
			best = p
	return best


func _scatter(flock: Dictionary, threat: Vector2) -> void:
	flock["state"] = FlockState.SCATTERING
	flock["timer"] = FLY_OFF_SECONDS + TAKEOFF_STAGGER
	for bird: Dictionary in flock["birds"]:
		var away: Vector2 = (bird["pos"] as Vector2) - threat
		if away.length_squared() < 1.0:
			away = Vector2.UP
		var dir: Vector2 = away.normalized().rotated(_rng.randf_range(-0.6, 0.6))
		bird["vel"] = dir * _rng.randf_range(FLY_SPEED_MIN, FLY_SPEED_MAX)
		bird["climb"] = _rng.randf_range(CLIMB_SPEED_MIN, CLIMB_SPEED_MAX)
		bird["delay"] = _rng.randf_range(0.0, TAKEOFF_STAGGER)
		bird["air"] = 0.0
	if is_inside_tree():
		GEventBus.birds_scattered.emit(_to_world.call(flock["perch"]))


func _try_return(index: int, threats: PackedVector2Array) -> void:
	var flock: Dictionary = _flocks[index]
	var perch: Vector2i = flock["perch"]
	if not _perch_usable(perch, index, threats):
		perch = Vector2i(-1, -1)
		var pool: Array[Vector2i] = _candidates.duplicate()
		_shuffle(pool)
		for cell: Vector2i in pool:
			if _perch_usable(cell, index, threats):
				perch = cell
				break
	if perch == Vector2i(-1, -1):
		flock["timer"] = RETRY_DELAY
		return
	var fresh: Dictionary = _new_flock(perch)
	flock["perch"] = perch
	flock["birds"] = fresh["birds"]
	flock["state"] = FlockState.LANDING
	flock["timer"] = LANDING_SECONDS
	var dir: Vector2 = Vector2.from_angle(_rng.randf_range(0.0, TAU))
	for bird: Dictionary in flock["birds"]:
		bird["from"] = (bird["home"] as Vector2) + dir.rotated(_rng.randf_range(-0.25, 0.25)) * LANDING_DISTANCE
		bird["pos"] = bird["from"]
		bird["height"] = LANDING_HEIGHT
		bird["alpha"] = 0.0
		bird["facing"] = -1.0 if dir.x > 0.0 else 1.0


func _perch_usable(cell: Vector2i, index: int, threats: PackedVector2Array) -> bool:
	if not _is_free.call(cell) or _perch_taken(cell, index):
		return false
	var centre: Vector2 = _to_world.call(cell)
	var radius: float = SCATTER_RADIUS_CELLS * 1.5 * _cell_size
	for p: Vector2 in threats:
		if centre.distance_squared_to(p) <= radius * radius:
			return false
	return true


func _perch_taken(cell: Vector2i, skip_index: int) -> bool:
	for i: int in range(_flocks.size()):
		if i == skip_index:
			continue
		if Vector2(cell).distance_to(Vector2(_flocks[i]["perch"])) < PERCH_SPACING_CELLS:
			return true
	return false


func _new_flock(cell: Vector2i) -> Dictionary:
	var centre: Vector2 = _to_world.call(cell)
	var birds: Array[Dictionary] = []
	var plumage: int = _rng.randi_range(0, PLUMAGE_BACKS.size() - 1)
	for b: int in range(_rng.randi_range(MIN_BIRDS, MAX_BIRDS)):
		var offset := Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.7, 0.7)) * PERCH_SPREAD * _cell_size
		birds.append({
			"home": centre + offset, "pos": centre + offset, "height": 0.0, "alpha": 1.0,
			"vel": Vector2.ZERO, "climb": 0.0, "delay": 0.0, "air": 0.0,
			"flap": _rng.randf() * TAU, "facing": 1.0 if _rng.randf() < 0.5 else -1.0,
			"hop_in": _rng.randf_range(0.2, HOP_INTERVAL_MAX), "hop_t": -1.0,
			"peck": _rng.randf() * TAU, "plumage": plumage if _rng.randf() < 0.75 else _rng.randi_range(0, PLUMAGE_BACKS.size() - 1),
		})
	return {"perch": cell, "state": FlockState.PERCHED, "timer": 0.0, "birds": birds}


func _step_idle(bird: Dictionary, delta: float) -> void:
	bird["peck"] = float(bird["peck"]) + delta * 2.2
	var hop_t: float = bird["hop_t"]
	if hop_t >= 0.0:
		hop_t += delta
		var k: float = clampf(hop_t / HOP_SECONDS, 0.0, 1.0)
		bird["height"] = sin(k * PI) * HOP_HEIGHT
		bird["pos"] = (bird["pos"] as Vector2) + Vector2(float(bird["facing"]) * HOP_SHIFT * delta / HOP_SECONDS, 0.0)
		if k >= 1.0:
			hop_t = -1.0
			bird["height"] = 0.0
			bird["hop_in"] = _rng.randf_range(HOP_INTERVAL_MIN, HOP_INTERVAL_MAX)
			# Drift back toward home so hops never walk a bird off its perch.
			var home: Vector2 = bird["home"]
			if (bird["pos"] as Vector2).distance_to(home) > PERCH_SPREAD * _cell_size * 0.6:
				bird["facing"] = 1.0 if home.x > (bird["pos"] as Vector2).x else -1.0
			elif _rng.randf() < 0.35:
				bird["facing"] = -float(bird["facing"])
		bird["hop_t"] = hop_t
		return
	bird["hop_in"] = float(bird["hop_in"]) - delta
	if float(bird["hop_in"]) <= 0.0:
		bird["hop_t"] = 0.0


func _step_flying_off(bird: Dictionary, delta: float) -> void:
	bird["delay"] = float(bird["delay"]) - delta
	if float(bird["delay"]) > 0.0:
		return
	var air: float = float(bird["air"]) + delta
	bird["air"] = air
	var vel: Vector2 = bird["vel"]
	# Burst off the ground, then settle into a steady climb.
	var burst: float = 1.0 + 0.8 * exp(-air * 4.0)
	bird["pos"] = (bird["pos"] as Vector2) + vel * burst * delta
	bird["height"] = float(bird["height"]) + float(bird["climb"]) * burst * delta
	bird["facing"] = 1.0 if vel.x >= 0.0 else -1.0
	bird["flap"] = float(bird["flap"]) + delta * FLAP_HZ_FLYING * TAU * 0.5
	bird["alpha"] = clampf(1.0 - (air - FADE_FROM) / (FLY_OFF_SECONDS - FADE_FROM), 0.0, 1.0)


func _shuffle(cells: Array[Vector2i]) -> void:
	for i: int in range(cells.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: Vector2i = cells[i]
		cells[i] = cells[j]
		cells[j] = tmp


func _lift(p: Vector2) -> float:
	return float(lift_source.call(p)) if lift_source.is_valid() else 0.0


func _draw() -> void:
	var birds: Array[Dictionary] = []
	for flock: Dictionary in _flocks:
		if flock["state"] == FlockState.AWAY:
			continue
		for bird: Dictionary in flock["birds"]:
			if float(bird["alpha"]) > 0.01:
				birds.append(bird)
	birds.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a["pos"] as Vector2).y < (b["pos"] as Vector2).y)
	for bird: Dictionary in birds:
		_draw_bird(bird)


func _draw_bird(bird: Dictionary) -> void:
	var ground: Vector2 = (bird["pos"] as Vector2) - Vector2(0.0, _lift(bird["pos"]))
	var alpha: float = bird["alpha"]
	var height: float = bird["height"]
	var s: float = BODY_LENGTH
	var f: float = bird["facing"]
	# Ground shadow shrinks as the bird climbs.
	var shade: float = clampf(1.0 - height / 120.0, 0.0, 1.0)
	if shade > 0.0:
		_draw_ellipse(ground, Vector2(0.45 * s, 0.16 * s) * (0.5 + 0.5 * shade), Color(SHADOW, SHADOW.a * shade * alpha))
	var body: Vector2 = ground - Vector2(0.0, height + 0.32 * s)
	var back := Color(PLUMAGE_BACKS[int(bird["plumage"])], alpha)
	var belly := Color(PLUMAGE_BELLIES[int(bird["plumage"])], alpha)
	var line := Color(OUTLINE, alpha)
	var flying: bool = height > 1.0 and float(bird["hop_t"]) < 0.0
	var peck: float = 0.0 if flying else maxf(0.0, sin(float(bird["peck"]))) * 0.22 * s
	# Tail.
	var tail := PackedVector2Array([
		body + Vector2(-f * 0.3 * s, -0.04 * s), body + Vector2(-f * 0.62 * s, -0.16 * s),
		body + Vector2(-f * 0.6 * s, 0.06 * s)])
	draw_colored_polygon(tail, back)
	draw_polyline(_closed(tail), line, 1.2, true)
	# Body.
	_draw_ellipse(body, Vector2(0.36 * s, 0.22 * s), line, 1.3)
	_draw_ellipse(body, Vector2(0.36 * s, 0.22 * s), back)
	_draw_ellipse(body + Vector2(f * 0.06 * s, 0.07 * s), Vector2(0.24 * s, 0.12 * s), belly)
	# Head and beak (dips while pecking).
	var head: Vector2 = body + Vector2(f * 0.32 * s, -0.16 * s + peck)
	draw_circle(head, 0.15 * s + 1.0, line)
	draw_circle(head, 0.15 * s, back)
	var beak := PackedVector2Array([
		head + Vector2(f * 0.12 * s, -0.04 * s), head + Vector2(f * 0.3 * s, 0.02 * s),
		head + Vector2(f * 0.12 * s, 0.06 * s)])
	draw_colored_polygon(beak, Color(BEAK, alpha))
	draw_circle(head + Vector2(f * 0.05 * s, -0.04 * s), 0.035 * s, line)
	# Wings: folded on the back when perched, flapping in flight.
	if flying:
		var lift_y: float = sin(float(bird["flap"])) * 0.5 * s
		for side: float in [-1.0, 1.0]:
			var root: Vector2 = body + Vector2(-f * 0.02 * s, -0.08 * s)
			var tip: Vector2 = root + Vector2(side * 0.18 * s - f * 0.2 * s, -lift_y * (0.8 if side > 0.0 else 1.0))
			var wing := PackedVector2Array([root + Vector2(f * 0.14 * s, 0.0), tip, root - Vector2(f * 0.16 * s, 0.0)])
			draw_colored_polygon(wing, back.darkened(0.15 if side < 0.0 else 0.0))
			draw_polyline(_closed(wing), line, 1.1, true)
	else:
		var wing := PackedVector2Array([
			body + Vector2(f * 0.12 * s, -0.1 * s), body + Vector2(-f * 0.34 * s, -0.08 * s),
			body + Vector2(-f * 0.02 * s, 0.06 * s)])
		draw_colored_polygon(wing, back.darkened(0.18))


func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var out := points.duplicate()
	out.append(points[0])
	return out


func _draw_ellipse(center: Vector2, radii: Vector2, color: Color, grow: float = 0.0) -> void:
	var points := PackedVector2Array()
	for i: int in range(14):
		var a: float = TAU * float(i) / 14.0
		points.append(center + Vector2(cos(a) * (radii.x + grow), sin(a) * (radii.y + grow)))
	draw_colored_polygon(points, color)
