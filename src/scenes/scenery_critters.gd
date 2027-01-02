class_name SceneryCritters
extends Node2D

## Living scenery, slice 3 (2026-12-11): a few small critters near the map
## edges and riverbanks. Rabbits on dry ground, frogs next to water. They hop
## about near home, nibbling or puffing their throats. When a monster or the
## hero comes within FLEE_RADIUS_CELLS they dart away from it in quick
## hops and duck out of sight, then pop back up later. Purely cosmetic: no
## gameplay reads this node.
##
## Positions are flat-map world points (like monsters and towers); drawing
## lifts them by `lift_source` so critters sit on the 3D terrain.
## MissionScene adds one per mission start next to SceneryBirds.
## Example:
##   var critters := SceneryCritters.new()
##   root.add_child(critters)
##   critters.threat_source = func() -> PackedVector2Array: return points
##   critters.setup(GGrid)

enum CritterState { WANDER, FLEEING, HIDDEN, EMERGING }
enum Kind { RABBIT, FROG }

## A threat inside this many cells of a critter sends it darting away.
const FLEE_RADIUS_CELLS: float = 2.0
## Homes sit within this many cells of the map border (or of water)...
const EDGE_BAND_CELLS: int = 2
const WATER_BAND_CELLS: int = 2
## ...and at least this many cells (Chebyshev) from the lane.
const MIN_LANE_CELLS: int = 2
## Homes of two critters are at least this many cells apart.
const HOME_SPACING_CELLS: float = 3.0
## One critter per this many candidate cells, clamped to MIN..MAX_CRITTERS.
const CELLS_PER_CRITTER: int = 24
const MIN_CRITTERS: int = 2
const MAX_CRITTERS: int = 5
## Wandering stays within this fraction of a cell around home.
const WANDER_RADIUS: float = 0.45
const IDLE_MIN: float = 1.5
const IDLE_MAX: float = 4.0
const HOP_PAUSE_MIN: float = 0.12
const HOP_PAUSE_MAX: float = 0.35
const CHECK_INTERVAL: float = 0.1
## Fleeing: darting hops away from the threat, fading out at the end.
const DART_SECONDS: float = 1.0
const DART_FADE_FROM: float = 0.55
const HIDE_MIN: float = 9.0
const HIDE_MAX: float = 15.0
const RETRY_DELAY: float = 3.0
const EMERGE_SECONDS: float = 0.6
## Body language (2026-12-31): seconds of crouch before the first hop and of give after
## a landing, and how flat the body goes (share of its height).
const CROUCH_SECONDS: float = 0.14
const LAND_SECONDS: float = 0.14
const HOP_SQUASH: float = 0.26
## How fast ears swing after the body (per second), and how often a rabbit sits up to
## look around: seconds of one round, and the share of it spent upright.
const EAR_FOLLOW: float = 14.0
const SIT_UP_ROUND: float = 5.5
const SIT_UP_SHARE: float = 0.3
## Per kind: [hop seconds, hop length px, hop height px, dart speed px/s, dart hop seconds].
const RABBIT_GAIT: Array[float] = [0.22, 11.0, 7.0, 270.0, 0.16]
const FROG_GAIT: Array[float] = [0.3, 15.0, 9.0, 210.0, 0.24]
## Drawing: body length in world px (a cell is 64).
const BODY_LENGTH: float = 24.0
const OUTLINE: Color = Color(0.1, 0.07, 0.06)
## Painted-vector tones (ADR-0045): rabbit brown / grey-brown, frog green / olive.
const RABBIT_COATS: Array[Color] = [Color(0.58, 0.43, 0.3), Color(0.55, 0.52, 0.47)]
const FROG_SKINS: Array[Color] = [Color(0.38, 0.6, 0.26), Color(0.5, 0.55, 0.24)]
const RABBIT_BELLY: Color = Color(0.93, 0.88, 0.78)
const FROG_BELLY: Color = Color(0.86, 0.85, 0.55)
const EAR_INNER: Color = Color(0.9, 0.62, 0.6)
const SHADOW: Color = Color(0.0, 0.0, 0.0, 0.24)

## Returns the flat-map positions critters flee from (monsters, the hero).
var threat_source: Callable = Callable()
## Returns the screen lift (px) of the terrain at a flat-map point.
var lift_source: Callable = Callable()
## Called with the flat-map point where a fleeing frog dives into water.
var on_dive: Callable = Callable()

var _cell_size: float = 64.0
var _candidates: Array[Vector2i] = []
var _water_near: Dictionary[Vector2i, bool] = {}
var _is_free: Callable = Callable()
## Whether a cell is under water now (a flood); invalid for grids without one.
var _is_wet: Callable = Callable()
## Whether a cell is river.
var _is_river: Callable = Callable()
var _to_world: Callable = Callable()
var _rng := RandomNumberGenerator.new()
var _critters: Array[Dictionary] = []
var _check_timer: float = 0.0


## Picks homes near the map edges and riverbanks and seats the critters.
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
	_is_river = Callable(grid, &"is_water")
	_is_wet = Callable(grid, &"is_wading") if grid.has_method(&"is_wading") else Callable()
	_candidates = home_candidates(grid)
	_water_near.clear()
	for cell: Vector2i in _candidates:
		if _near_water(grid, cell):
			_water_near[cell] = true
	_critters.clear()
	var wanted: int = clampi(int(float(_candidates.size()) / CELLS_PER_CRITTER), MIN_CRITTERS, MAX_CRITTERS)
	var pool: Array[Vector2i] = _candidates.duplicate()
	_shuffle(pool)
	for cell: Vector2i in pool:
		if _critters.size() >= wanted:
			break
		if _home_taken(cell, -1):
			continue
		_critters.append(_new_critter(cell))
	queue_redraw()


## Cells a critter may live on: open grass (PLACEABLE, dry, no tower) within
## EDGE_BAND_CELLS of the map border or WATER_BAND_CELLS of water, and at
## least MIN_LANE_CELLS from the lane. Sorted by row then column.
static func home_candidates(grid: Object) -> Array[Vector2i]:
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
			var edge: int = mini(mini(col, row), mini(cols - 1 - col, rows - 1 - row))
			if edge >= EDGE_BAND_CELLS and not _near_water(grid, cell):
				continue
			var lane_gap: int = 1 << 20
			for l: Vector2i in lane:
				lane_gap = mini(lane_gap, maxi(absi(l.x - col), absi(l.y - row)))
			if lane_gap >= MIN_LANE_CELLS:
				out.append(cell)
	return out


## Number of critters on the map.
func critter_count() -> int:
	return _critters.size()


## State of critter `index` (a CritterState value).
func critter_state(index: int) -> CritterState:
	return _critters[index]["state"]


## Kind of critter `index` (a Kind value): frogs live next to water.
func critter_kind(index: int) -> Kind:
	return _critters[index]["kind"]


## Home cell of critter `index`.
func critter_home(index: int) -> Vector2i:
	return _critters[index]["home"]


## Live data of critter `index`: "pos" (flat-map Vector2), "height" (px above
## the ground) and "alpha".
func critter(index: int) -> Dictionary:
	return _critters[index]


## Advances every critter by `delta` seconds. Called from _process; tests call
## it directly to step time.
func step(delta: float) -> void:
	_check_timer -= delta
	var check: bool = _check_timer <= 0.0
	if check:
		_check_timer = CHECK_INTERVAL
	var threats := PackedVector2Array()
	if check and threat_source.is_valid():
		threats = threat_source.call()
	for i: int in range(_critters.size()):
		_step_critter(i, delta, check, threats)
	queue_redraw()


func _process(delta: float) -> void:
	step(delta)


func _step_critter(index: int, delta: float, check: bool, threats: PackedVector2Array) -> void:
	var c: Dictionary = _critters[index]
	c["timer"] = float(c["timer"]) - delta
	c["anim"] = float(c["anim"]) + delta
	c["land"] = maxf(0.0, float(c["land"]) - delta)
	# Ears trail the body: flat on the way up, flying forward on the way down.
	var rise: float = (float(c["height"]) - float(c["last_height"])) / maxf(delta, 0.0001)
	c["last_height"] = c["height"]
	c["ear"] = lerpf(c["ear"], clampf(rise / 60.0, -0.6, 1.0), minf(1.0, EAR_FOLLOW * delta))
	match c["state"] as CritterState:
		CritterState.WANDER:
			_step_wander(c, delta)
			if check:
				var threat: Vector2 = _nearest_threat(c["pos"], threats, FLEE_RADIUS_CELLS)
				if threat != Vector2.INF:
					_flee(c, threat)
				elif _flooded(c["home"]):
					_flee(c, (c["pos"] as Vector2) + Vector2(0.0, 1.0))  # the river rose over its home
				elif not _is_free.call(c["home"]):
					_flee(c, (c["pos"] as Vector2) + Vector2(0.0, 1.0))  # a tower went up on its home
		CritterState.FLEEING:
			_step_dart(c, delta)
			var dived: bool = _dives(c)
			if dived and on_dive.is_valid():
				on_dive.call(c["pos"])
			if dived or float(c["timer"]) <= 0.0:
				c["state"] = CritterState.HIDDEN
				c["alpha"] = 0.0
				c["height"] = 0.0
				c["timer"] = _rng.randf_range(HIDE_MIN, HIDE_MAX)
		CritterState.HIDDEN:
			if float(c["timer"]) <= 0.0 and check:
				_try_return(index, threats)
		CritterState.EMERGING:
			var t: float = clampf(1.0 - float(c["timer"]) / EMERGE_SECONDS, 0.0, 1.0)
			c["alpha"] = t
			c["pop"] = t
			if t >= 1.0:
				c["state"] = CritterState.WANDER
				c["alpha"] = 1.0
				c["pop"] = 1.0
				c["timer"] = _rng.randf_range(IDLE_MIN * 0.5, IDLE_MAX * 0.5)


func _gait(c: Dictionary) -> Array[float]:
	return FROG_GAIT if c["kind"] == Kind.FROG else RABBIT_GAIT


## Idle, then a few hops toward a fresh spot near home, then idle again.
func _step_wander(c: Dictionary, delta: float) -> void:
	var gait: Array[float] = _gait(c)
	var hop_t: float = c["hop_t"]
	if hop_t >= 0.0:
		hop_t += delta
		var k: float = clampf(hop_t / gait[0], 0.0, 1.0)
		c["height"] = sin(k * PI) * gait[2]
		var to_target: Vector2 = (c["target"] as Vector2) - (c["pos"] as Vector2)
		var stride: float = minf(gait[1] * delta / gait[0], to_target.length())
		c["pos"] = (c["pos"] as Vector2) + to_target.normalized() * stride
		if k >= 1.0:
			hop_t = -1.0
			c["height"] = 0.0
			c["land"] = LAND_SECONDS
			if (c["pos"] as Vector2).distance_to(c["target"]) < 1.0:
				c["timer"] = _rng.randf_range(IDLE_MIN, IDLE_MAX)
			else:
				c["timer"] = _rng.randf_range(HOP_PAUSE_MIN, HOP_PAUSE_MAX)
		c["hop_t"] = hop_t
		return
	if float(c["timer"]) > 0.0:
		return
	if (c["pos"] as Vector2).distance_to(c["target"]) < 1.0:
		var centre: Vector2 = _to_world.call(c["home"])
		var spread: float = WANDER_RADIUS * _cell_size
		c["target"] = centre + Vector2(_rng.randf_range(-spread, spread), _rng.randf_range(-spread, spread) * 0.7)
	var dx: float = (c["target"] as Vector2).x - (c["pos"] as Vector2).x
	if absf(dx) > 0.5:
		c["facing"] = 1.0 if dx > 0.0 else -1.0
	c["hop_t"] = 0.0


func _step_dart(c: Dictionary, delta: float) -> void:
	var gait: Array[float] = _gait(c)
	var air: float = float(c["air"]) + delta
	c["air"] = air
	c["pos"] = (c["pos"] as Vector2) + (c["vel"] as Vector2) * delta
	c["height"] = absf(sin(air / gait[4] * PI)) * gait[2] * 1.3
	c["alpha"] = clampf(1.0 - (air - DART_FADE_FROM) / (DART_SECONDS - DART_FADE_FROM), 0.0, 1.0)


func _nearest_threat(centre: Vector2, threats: PackedVector2Array, radius_cells: float) -> Vector2:
	var radius: float = radius_cells * _cell_size
	var best: Vector2 = Vector2.INF
	var best_d: float = radius * radius
	for p: Vector2 in threats:
		var d: float = centre.distance_squared_to(p)
		if d <= best_d:
			best_d = d
			best = p
	return best


func _flee(c: Dictionary, threat: Vector2) -> void:
	var away: Vector2 = (c["pos"] as Vector2) - threat
	if away.length_squared() < 1.0:
		away = Vector2.UP
	var dir: Vector2 = away.normalized().rotated(_rng.randf_range(-0.4, 0.4))
	c["vel"] = dir * _gait(c)[3]
	c["facing"] = 1.0 if dir.x >= 0.0 else -1.0
	c["air"] = 0.0
	c["hop_t"] = -1.0
	c["state"] = CritterState.FLEEING
	c["timer"] = DART_SECONDS


func _try_return(index: int, threats: PackedVector2Array) -> void:
	var c: Dictionary = _critters[index]
	var home: Vector2i = c["home"]
	if not _home_usable(home, index, threats):
		home = Vector2i(-1, -1)
		var pool: Array[Vector2i] = _candidates.duplicate()
		_shuffle(pool)
		for cell: Vector2i in pool:
			if _home_usable(cell, index, threats):
				home = cell
				break
	if home == Vector2i(-1, -1):
		c["timer"] = RETRY_DELAY
		return
	var fresh: Dictionary = _new_critter(home)
	for key: String in ["home", "kind", "pos", "target", "coat", "height", "hop_t"]:
		c[key] = fresh[key]
	c["state"] = CritterState.EMERGING
	c["timer"] = EMERGE_SECONDS
	c["alpha"] = 0.0
	c["pop"] = 0.0


## True when a fleeing frog comes down in the river: it is gone at once.
func _dives(c: Dictionary) -> bool:
	return c["kind"] == Kind.FROG and float(c["height"]) < 3.0 \
			and _is_river.call(Vector2i(((c["pos"] as Vector2) / _cell_size).floor()))


func _flooded(cell: Vector2i) -> bool:
	return _is_wet.is_valid() and _is_wet.call(cell)


func _home_usable(cell: Vector2i, index: int, threats: PackedVector2Array) -> bool:
	if _flooded(cell) or not _is_free.call(cell) or _home_taken(cell, index):
		return false
	return _nearest_threat(_to_world.call(cell), threats, FLEE_RADIUS_CELLS * 1.5) == Vector2.INF


func _home_taken(cell: Vector2i, skip_index: int) -> bool:
	for i: int in range(_critters.size()):
		if i == skip_index:
			continue
		if Vector2(cell).distance_to(Vector2(_critters[i]["home"])) < HOME_SPACING_CELLS:
			return true
	return false


func _new_critter(cell: Vector2i) -> Dictionary:
	var centre: Vector2 = _to_world.call(cell)
	var kind: Kind = Kind.FROG if _water_near.has(cell) else Kind.RABBIT
	return {
		"home": cell, "kind": kind, "state": CritterState.WANDER,
		"timer": _rng.randf_range(0.2, IDLE_MAX), "pos": centre, "target": centre,
		"height": 0.0, "alpha": 1.0, "pop": 1.0, "vel": Vector2.ZERO, "air": 0.0,
		"hop_t": -1.0, "land": 0.0, "ear": 0.0, "last_height": 0.0, "anim": _rng.randf() * TAU,
		"facing": 1.0 if _rng.randf() < 0.5 else -1.0, "coat": _rng.randi_range(0, 1),
	}


static func _near_water(grid: Object, cell: Vector2i) -> bool:
	var cols: int = grid.call(&"get_grid_cols")
	var rows: int = grid.call(&"get_grid_rows")
	for dy: int in range(-WATER_BAND_CELLS, WATER_BAND_CELLS + 1):
		for dx: int in range(-WATER_BAND_CELLS, WATER_BAND_CELLS + 1):
			var n := Vector2i(cell.x + dx, cell.y + dy)
			if n.x < 0 or n.y < 0 or n.x >= cols or n.y >= rows:
				continue
			if grid.call(&"is_water", n):
				return true
	return false


func _shuffle(cells: Array[Vector2i]) -> void:
	for i: int in range(cells.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: Vector2i = cells[i]
		cells[i] = cells[j]
		cells[j] = tmp


func _lift(p: Vector2) -> float:
	return float(lift_source.call(p)) if lift_source.is_valid() else 0.0


func _draw() -> void:
	var shown: Array[Dictionary] = []
	for c: Dictionary in _critters:
		if c["state"] != CritterState.HIDDEN and float(c["alpha"]) > 0.01:
			shown.append(c)
	shown.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a["pos"] as Vector2).y < (b["pos"] as Vector2).y)
	var batch := ShapeBatch.new()
	for c: Dictionary in shown:
		var ground: Vector2 = (c["pos"] as Vector2) - Vector2(0.0, _lift(c["pos"]))
		var alpha: float = c["alpha"]
		var shade: float = clampf(1.0 - float(c["height"]) / 40.0, 0.3, 1.0)
		batch.pose = Transform2D.IDENTITY
		batch.ellipse(ground, Vector2(0.42, 0.15) * BODY_LENGTH * shade, Color(SHADOW, SHADOW.a * alpha))
		# Emerging critters rise out of the grass from 40 % size.
		var s: float = BODY_LENGTH * lerpf(0.4, 1.0, float(c["pop"]))
		# Drawn around the feet, then leaned along the hop and squashed as one body.
		var held: Vector2 = body_pose(c, _gait(c))
		batch.pose = Transform2D(-float(c["facing"]) * held.x, Vector2(1.0 / sqrt(held.y), held.y), 0.0,
				ground - Vector2(0.0, float(c["height"])))
		if c["kind"] == Kind.FROG:
			_draw_frog(batch, c, s, alpha)
		else:
			_draw_rabbit(batch, c, s, alpha)
	batch.flush(self)


## How a critter holds itself: x = lean (radians, nose up is positive), y = height of
## the body as a share of its normal height. `gait`: RABBIT_GAIT or FROG_GAIT.
static func body_pose(c: Dictionary, gait: Array[float]) -> Vector2:
	var k: float = -1.0  # share of the hop done
	if c["state"] == CritterState.FLEEING:
		k = fposmod(float(c["air"]) / gait[4], 1.0)
	elif float(c["hop_t"]) >= 0.0:
		k = float(c["hop_t"]) / gait[0]
	if k >= 0.0:
		return Vector2(cos(k * PI) * 0.45, 1.0 - 0.1 * sin(k * PI))
	var give: float = 0.0
	if float(c["land"]) > 0.0:
		give = sin(float(c["land"]) / LAND_SECONDS * PI)
	elif c["state"] == CritterState.WANDER and float(c["timer"]) < CROUCH_SECONDS:
		give = 1.0 - clampf(float(c["timer"]) / CROUCH_SECONDS, 0.0, 1.0)
	return Vector2(-0.1 * give, 1.0 - HOP_SQUASH * give)


## 0 on all fours, 1 upright: a resting rabbit rises to look around now and then.
static func sit_up(anim: float) -> float:
	var at: float = fposmod(anim, SIT_UP_ROUND) / SIT_UP_ROUND
	return smoothstep(0.0, 0.06, at) * (1.0 - smoothstep(SIT_UP_SHARE - 0.06, SIT_UP_SHARE, at))


func _draw_rabbit(batch: ShapeBatch, c: Dictionary, s: float, alpha: float) -> void:
	var f: float = c["facing"]
	var line := Color(OUTLINE, alpha)
	var coat := Color(RABBIT_COATS[int(c["coat"])], alpha)
	var moving: bool = float(c["height"]) > 0.5
	var anim: float = c["anim"]
	var resting: bool = c["state"] == CritterState.WANDER and not moving and float(c["timer"]) > CROUCH_SECONDS
	var up: float = sit_up(anim) if resting else 0.0
	var body := Vector2(-f * 0.05 * s * up, -(0.3 + 0.08 * up) * s)
	# Long mid-hop, round when still, tall when it sits up.
	var radii: Vector2 = Vector2(0.42, 0.24) * s if moving else Vector2(0.34, 0.28).lerp(Vector2(0.26, 0.37), up) * s
	# Hind foot kicks out behind in the air; front paws reach ahead, or hang at the chest.
	var foot: Vector2 = Vector2(-f * 0.5 * s, 0.16 * s) if moving else Vector2(-f * 0.12 * s, 0.27 * s + 0.08 * s * up)
	batch.ellipse(body + foot, Vector2(0.17, 0.075) * s + Vector2.ONE * 1.2, line)
	batch.ellipse(body + foot, Vector2(0.17, 0.075) * s, coat.darkened(0.1))
	batch.circle(body + Vector2(-f * radii.x * 0.95, 0.02 * s), 0.11 * s, Color(RABBIT_BELLY, alpha))  # tail puff
	batch.ellipse(body, radii + Vector2.ONE * 1.3, line)
	batch.ellipse(body, radii, coat)
	batch.ellipse(body + Vector2(f * 0.05 * s, 0.1 * s), radii * Vector2(0.6, 0.45), Color(RABBIT_BELLY, alpha))
	var paw: Vector2 = body + (Vector2(f * 0.42 * s, 0.14 * s) if moving else Vector2(f * 0.24 * s, lerpf(0.24, -0.02, up) * s))
	batch.ellipse(paw, Vector2(0.09, 0.06) * s + Vector2.ONE, line)
	batch.ellipse(paw, Vector2(0.09, 0.06) * s, coat)
	# Head: chews in short bouts, looks left and right while upright.
	var chew: float = sin(anim * 16.0) * 0.018 * s * float(resting and up < 0.1 and fposmod(anim, 1.7) < 1.0)
	var g: float = f * (-1.0 if up > 0.9 and fposmod(anim, SIT_UP_ROUND) > SIT_UP_ROUND * SIT_UP_SHARE * 0.55 else 1.0)
	var head: Vector2 = body + Vector2(f * lerpf(0.34, 0.12, up) * s, -lerpf(0.2, 0.42, up) * s + chew)
	# Ears: up and twitching at rest, streaming behind the hop.
	var trail: float = c["ear"]
	for side: float in [-1.0, 1.0]:
		var twitch: float = 0.16 * float(resting and fposmod(anim + side * 0.6, 2.3) < 0.12)
		var angle: float = -g * (0.1 + 0.95 * maxf(trail, 0.0) - 0.35 * maxf(-trail, 0.0)) + side * (0.2 + twitch)
		var root: Vector2 = head + Vector2(-g * 0.03 * s + side * 0.06 * s, -0.1 * s)
		var along: Vector2 = Vector2.UP.rotated(angle)
		var tip: Vector2 = root + along * 0.4 * s
		var across: Vector2 = along.orthogonal() * 0.075 * s
		batch.polygon(PackedVector2Array([root - across, root.lerp(tip, 0.55) - across * 1.1, tip,
			root.lerp(tip, 0.55) + across * 1.1, root + across]), coat.darkened(0.12 if side < 0.0 else 0.0), 1.1, line)
		batch.polygon(PackedVector2Array([root.lerp(tip, 0.12), root.lerp(tip, 0.55) - across * 0.5,
			root.lerp(tip, 0.85), root.lerp(tip, 0.55) + across * 0.5]), Color(EAR_INNER, alpha))
	batch.circle(head, 0.17 * s + 1.2, line)
	batch.circle(head, 0.17 * s, coat)
	batch.circle(head + Vector2(g * 0.07 * s, -0.04 * s), 0.04 * s, line)
	batch.circle(head + Vector2(g * 0.16 * s, 0.03 * s), 0.03 * s, Color(EAR_INNER, alpha))


func _draw_frog(batch: ShapeBatch, c: Dictionary, s: float, alpha: float) -> void:
	var f: float = c["facing"]
	var line := Color(OUTLINE, alpha)
	var skin := Color(FROG_SKINS[int(c["coat"])], alpha)
	var moving: bool = float(c["height"]) > 0.5
	var body := Vector2(0.0, -0.18 * s)
	# Back legs: folded when sitting, kicked straight as it leaves the ground, then drawn in.
	var kick: float = clampf(0.5 + float(c["ear"]) * 0.7, 0.0, 1.0) if moving else 0.0
	var hip: Vector2 = body + Vector2(-f * 0.1 * s, 0.05 * s)
	var knee: Vector2 = body + Vector2(-f * lerpf(0.3, 0.38, kick) * s, lerpf(0.02, 0.08, kick) * s)
	var toe: Vector2 = body + Vector2(-f * lerpf(0.16, 0.68, kick) * s, lerpf(0.16, 0.18, kick) * s)
	for limb: Array in [[hip, knee], [knee, toe]]:
		batch.line(limb[0], limb[1], line, 0.14 * s + 2.0)
	batch.circle(knee, 0.07 * s + 1.0, line)
	for limb: Array in [[hip, knee], [knee, toe]]:
		batch.line(limb[0], limb[1], skin.darkened(0.15), 0.14 * s)
	batch.circle(knee, 0.07 * s, skin.darkened(0.15))
	var sole: Vector2 = toe + Vector2(-f * 0.03 * s, 0.0)  # webbed foot
	batch.ellipse(sole, Vector2(0.11, 0.055) * s + Vector2.ONE, line)
	batch.ellipse(sole, Vector2(0.11, 0.055) * s, skin.darkened(0.15))
	var hand: Vector2 = body + (Vector2(f * 0.36 * s, 0.12 * s) if moving else Vector2(f * 0.2 * s, 0.17 * s))
	batch.line(body + Vector2(f * 0.16 * s, 0.04 * s), hand, line, 0.09 * s + 1.6)
	batch.line(body + Vector2(f * 0.16 * s, 0.04 * s), hand, skin.darkened(0.1), 0.09 * s)
	var radii := Vector2(0.36, 0.2) * s
	batch.ellipse(body, radii + Vector2.ONE * 1.3, line)
	batch.ellipse(body, radii, skin)
	# Throat puffs in runs of croaks while sitting.
	var croak: float = maxf(0.0, sin(float(c["anim"]) * 7.0)) * float(not moving and fposmod(float(c["anim"]), 4.0) < 1.8)
	var puff: float = croak * 0.08 * s
	batch.ellipse(body + Vector2(f * 0.14 * s, 0.08 * s), Vector2(0.14 * s + puff, 0.08 * s + puff * 0.7), Color(FROG_BELLY, alpha))
	for spot: Vector2 in [Vector2(-0.12, -0.06), Vector2(0.02, -0.1)]:
		batch.circle(body + Vector2(f * spot.x, spot.y) * s, 0.04 * s, skin.darkened(0.3))
	# Eye bumps on top of the head; it blinks.
	var open: float = 0.25 if fposmod(float(c["anim"]), 3.1) < 0.12 else 1.0
	for side: float in [0.0, 1.0]:
		var eye: Vector2 = body + Vector2(f * (0.18 + side * 0.1) * s, -0.17 * s)
		batch.circle(eye, 0.08 * s + 1.0, line)
		batch.circle(eye, 0.08 * s, skin)
		batch.ellipse(eye + Vector2(f * 0.02 * s, -0.01 * s), Vector2(0.04, 0.04 * open) * s, line)
