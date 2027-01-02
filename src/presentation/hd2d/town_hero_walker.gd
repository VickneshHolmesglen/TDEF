class_name TownHeroWalker
extends Node

## The hero strolling the Sanctuary town (2026-12-01): the rigged 3D model
## (UnitModel3D, dressed in the equipped gear) placed in the town scenery's
## dynamic root, walking the lanes between buildings (cutting across grass
## only to get round one) and pausing at each stop.
##
## The town buildings are 2D buttons drawn over the scenery picture, so a hero
## walking behind one would be cut off by its art. walkable_cells() keeps only
## the lane cells where the hero's whole on-screen figure clears every blocker
## (TownBuildingView.occupied_rect(): visible art plus name label). Owned by
## Hd2dTownBackdrop, which calls setup() after each scenery (re)build; the
## diorama calls set_blockers() when building tiers (and so art sizes) change.

## Mission grid cell; the model's size is set for it, so the town (smaller
## cells) scales the hero by town_cell / MISSION_CELL to match its buildings.
const MISSION_CELL: float = 64.0
## Walking speed in town pixels per second.
const WALK_SPEED_PX: float = 34.0
const PAUSE_MIN_S: float = 1.5
const PAUSE_MAX_S: float = 4.0
## The hero's on-screen figure around its feet, in mission pixels (scaled
## with the hero): x half-width, y height above the feet.
const FIGURE_HALF_WIDTH: float = 18.0
const FIGURE_HEIGHT: float = 64.0
const LANE_TYPES: Array[int] = [Grid.CellType.PATH, Grid.CellType.GOAL, Grid.CellType.SPAWN]
## Step cost of open grass relative to a lane cell.
const GRASS_COST: float = 4.0
## A log reaching less than this into a cell leaves it free: walkers keep to the middle.
const PROP_OVERLAP_PX: float = 5.0
const NEIGHBOURS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]

var _scenery: Hd2dScenery = null
var _model: UnitModel3D = null
var _walkable: Dictionary[Vector2i, float] = {}
var _cells: Dictionary = {}
var _cell: float = 40.0
var _scale: float = 1.0
var _pos: Vector2 = Vector2.ZERO
var _route: Array[Vector2] = []
var _pause: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	if not GEventBus.equipment_slot_changed.is_connected(_on_equipment_slot_changed):
		GEventBus.equipment_slot_changed.connect(_on_equipment_slot_changed)
	if not GEventBus.item_rune_imbued.is_connected(_on_item_rune_imbued):
		GEventBus.item_rune_imbued.connect(_on_item_rune_imbued)


func _exit_tree() -> void:
	if GEventBus.equipment_slot_changed.is_connected(_on_equipment_slot_changed):
		GEventBus.equipment_slot_changed.disconnect(_on_equipment_slot_changed)
	if GEventBus.item_rune_imbued.is_connected(_on_item_rune_imbued):
		GEventBus.item_rune_imbued.disconnect(_on_item_rune_imbued)


## Places the hero in `scenery` (built from `cells`, Vector2i -> Grid.CellType,
## at `cell` px) at the castle and starts the stroll. Replaces any earlier hero.
## `blockers`: screen rects (town px) the figure must stay clear of. No hero
## when the model file is missing or no lane cell is clear.
func setup(scenery: Hd2dScenery, cells: Dictionary, cell: float, blockers: Array[Rect2]) -> void:
	_free_model()
	_scenery = scenery
	_cell = cell
	_scale = cell / MISSION_CELL
	_cells = cells
	_walkable = walkable_cells(cells, cell, blockers)
	_route.clear()
	if _walkable.is_empty() or not UnitModel3D.has_model(Hero.MODEL_ID):
		return
	var start: Vector2i = _walkable.keys()[0]
	for c: Vector2i in _walkable:
		if _walkable[c] == 1.0:
			start = c
			if cells[c] == Grid.CellType.GOAL:
				break
	_pos = cell_center(start, cell)
	_model = UnitModel3D.new()
	_model.name = "TownHero"
	scenery.get_dynamic_root().add_child(_model)
	_model.build(Hero.MODEL_ID, _scale)
	Hero.dress_model(_model)
	_model.advance(_world(_pos), Vector2(0.0, 1.0), 1.0, scenery.get_z_stretch())  # face the camera
	_pause = _rng.randf_range(PAUSE_MIN_S, PAUSE_MAX_S)


## The hero's model, or null.
func get_model() -> UnitModel3D:
	return _model


## Where the hero stands, in town pixels.
func get_position_px() -> Vector2:
	return _pos


## Replaces the blockers (e.g. a building grew a tier). The current walk
## is dropped; the next one keeps to the new clear cells.
func set_blockers(blockers: Array[Rect2]) -> void:
	_walkable = walkable_cells(_cells, _cell, blockers)
	_route.clear()


## `cells` with the grass under `props` (logs, stumps) BLOCKED, so nobody walks through them.
static func without_props(cells: Dictionary, cell: float, props: Array[Rect2]) -> Dictionary:
	var out: Dictionary = cells.duplicate()
	for prop: Rect2 in props:
		var inset: Vector2 = (prop.size * 0.5).min(Vector2.ONE * PROP_OVERLAP_PX)
		var near := Rect2(prop.position + inset, prop.size - inset * 2.0)
		var last := Vector2i((near.end / cell).floor())
		for y: int in range(floori(near.position.y / cell), last.y + 1):
			for x: int in range(floori(near.position.x / cell), last.x + 1):
				if out.get(Vector2i(x, y), -1) == Grid.CellType.PLACEABLE:
					out[Vector2i(x, y)] = Grid.CellType.BLOCKED
	return out


## Every cell the hero may stand on, with its step cost: lanes (PATH, GOAL,
## SPAWN) cost 1, open grass GRASS_COST, so routes keep to the lanes and cut
## across grass only to get round a building. Border cells and any cell where
## the figure (standing at the cell centre) would overlap a blocker are out.
static func walkable_cells(cells: Dictionary, cell: float, blockers: Array[Rect2]) -> Dictionary[Vector2i, float]:
	var scale: float = cell / MISSION_CELL
	var out: Dictionary[Vector2i, float] = {}
	for c: Vector2i in cells:
		var lane: bool = LANE_TYPES.has(cells[c])
		if not lane and cells[c] != Grid.CellType.PLACEABLE:
			continue
		var feet: Vector2 = cell_center(c, cell)
		var figure := Rect2(feet - Vector2(FIGURE_HALF_WIDTH, FIGURE_HEIGHT) * scale,
				Vector2(FIGURE_HALF_WIDTH * 2.0, FIGURE_HEIGHT) * scale)
		var clear: bool = true
		for r: Rect2 in blockers:
			if r.intersects(figure):
				clear = false
				break
		if clear:
			out[c] = 1.0 if lane else GRASS_COST
	return out


## Lane cells reachable from `from` (4-way): the stroll's destinations.
static func lane_targets(walkable: Dictionary[Vector2i, float], from: Vector2i) -> Array[Vector2i]:
	var seen: Dictionary[Vector2i, bool] = {from: true}
	var queue: Array[Vector2i] = [from]
	var out: Array[Vector2i] = []
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if walkable.get(c, 0.0) == 1.0:
			out.append(c)
		for d: Vector2i in NEIGHBOURS:
			var n: Vector2i = c + d
			if walkable.has(n) and not seen.has(n):
				seen[n] = true
				queue.append(n)
	return out


## Cheapest 4-way route (Dijkstra over the step costs) as cell centres,
## excluding `from`; empty when unreachable.
static func find_route(walkable: Dictionary[Vector2i, float], from: Vector2i, to: Vector2i,
		cell: float) -> Array[Vector2]:
	var came: Dictionary[Vector2i, Vector2i] = {from: from}
	var cost: Dictionary[Vector2i, float] = {from: 0.0}
	var open: Array[Vector2i] = [from]
	while not open.is_empty():
		var best: int = 0
		for i: int in open.size():
			if cost[open[i]] < cost[open[best]]:
				best = i
		var c: Vector2i = open[best]
		open.remove_at(best)
		if c == to:
			break
		for d: Vector2i in NEIGHBOURS:
			var n: Vector2i = c + d
			if not walkable.has(n):
				continue
			var g: float = cost[c] + walkable[n]
			if g < cost.get(n, INF):
				cost[n] = g
				came[n] = c
				if not open.has(n):
					open.append(n)
	var route: Array[Vector2] = []
	if not came.has(to) or from == to:
		return route
	var c: Vector2i = to
	while c != from:
		route.push_front(cell_center(c, cell))
		c = came[c]
	return route


static func cell_center(c: Vector2i, cell: float) -> Vector2:
	return (Vector2(c) + Vector2(0.5, 0.5)) * cell


func _process(delta: float) -> void:
	if _model == null or _scenery == null:
		return
	var z_stretch: float = _scenery.get_z_stretch()
	if _route.is_empty():
		_model.advance(_world(_pos), Vector2.ZERO, delta, z_stretch)
		_pause -= delta
		if _pause <= 0.0:
			_pick_route()
		return
	var target: Vector2 = _route[0]
	var step: Vector2 = _pos.move_toward(target, WALK_SPEED_PX * delta) - _pos
	_pos += step
	# advance() strides per mission pixel; scale the step to the hero's size.
	_model.advance(_world(_pos), step / _scale, delta, z_stretch)
	if _pos.is_equal_approx(target):
		_route.pop_front()
		if _route.is_empty():
			_pause = _rng.randf_range(PAUSE_MIN_S, PAUSE_MAX_S)


func _pick_route() -> void:
	var here := Vector2i((_pos / _cell).floor())
	var targets: Array[Vector2i] = lane_targets(_walkable, here)
	if targets.is_empty():
		_pause = PAUSE_MAX_S
		return
	for attempt: int in 8:
		var to: Vector2i = targets[_rng.randi_range(0, targets.size() - 1)]
		_route = find_route(_walkable, here, to, _cell)
		if _route.size() >= 3:
			return
	_pause = PAUSE_MIN_S


func _world(p: Vector2) -> Vector3:
	return _scenery.to_world(p, _scenery.ground_height(p))


func _on_equipment_slot_changed(_slot: String, _new_item_id: String, _previous_item_id: String) -> void:
	_redress()


## A rune imbued in the Forge shows on the hero outside at once.
func _on_item_rune_imbued(_item_id: String, _rune_id: String, _rune_source: String) -> void:
	_redress()


func _redress() -> void:
	if _model != null:
		Hero.dress_model(_model)


func _free_model() -> void:
	if _model != null and is_instance_valid(_model):
		_model.queue_free()
	_model = null
