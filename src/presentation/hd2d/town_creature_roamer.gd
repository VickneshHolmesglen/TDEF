class_name TownCreatureRoamer
extends Node

## Menagerie creatures wandering the Sanctuary town (2026-12-04, Menagerie 3D
## slice d): each creature living in the habitat gets its rigged 3D model
## (assets/art/units3d/<species>.glb) in the town scenery's dynamic root. They
## amble between random cells near the Menagerie building and pause in between.
##
## Shares TownHeroWalker's cell rules and route finder, so creatures never
## stand where a building's art would cover them. Owned by Hd2dTownBackdrop,
## which calls setup() after each scenery (re)build; the diorama calls
## set_blockers() and set_species() when the town changes.
##
## Example:
##   var roamer := TownCreatureRoamer.new()
##   add_child(roamer)
##   roamer.setup(scenery, cells, 40.0, blockers, Vector2(800, 440),
##           TownCreatureRoamer.habitat_species())

## At most this many creatures roam, so a full habitat doesn't crowd the town.
const MAX_ROAMERS: int = 4
## How far (in cells, each axis) from the Menagerie a creature may wander.
const ROAM_RADIUS: int = 3
## Walking speed in town pixels per second (slower than the hero's 34).
const WALK_SPEED_PX: float = 22.0
const PAUSE_MIN_S: float = 2.0
const PAUSE_MAX_S: float = 6.0
## Size of a creature next to the hero: the models are built at the size of
## a mission monster, which reads too big beside the town's small buildings.
const CREATURE_SCALE: float = 0.8

var _scenery: Hd2dScenery = null
var _cells: Dictionary = {}
var _cell: float = 40.0
var _home: Vector2i = Vector2i.ZERO
var _area: Array[Vector2i] = []
var _walkable: Dictionary[Vector2i, float] = {}
var _species: Array[StringName] = []
## One entry per roaming creature: {model, pos, route, pause}.
var _roamers: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func _exit_tree() -> void:
	_free_models()


## Species of the creatures living in the habitat (HABITAT state), in owned
## order and capped at MAX_ROAMERS. Species without a 3D model are skipped.
static func habitat_species() -> Array[StringName]:
	var out: Array[StringName] = []
	for creature: CreatureInstance in GMenagerie.get_all_creatures():
		if out.size() >= MAX_ROAMERS:
			break
		if creature.state == CreatureInstance.CreatureState.HABITAT and UnitModel3D.has_model(creature.species):
			out.append(creature.species)
	return out


## Places one model per entry of `species` in `scenery` (built from `cells`
## at `cell` px), around the Menagerie whose footprint bottom-centre is
## `home_px`. `blockers`: screen rects the creatures keep clear of.
## Replaces any earlier creatures.
func setup(scenery: Hd2dScenery, cells: Dictionary, cell: float, blockers: Array[Rect2],
		home_px: Vector2, species: Array[StringName]) -> void:
	_scenery = scenery
	_cells = cells
	_cell = cell
	_home = Vector2i((home_px / cell).floor())
	_species = []
	set_blockers(blockers)
	set_species(species)


## Replaces the blockers (e.g. a building grew a tier) and moves any
## creature now standing on a covered cell back into the clear area.
func set_blockers(blockers: Array[Rect2]) -> void:
	_walkable = TownHeroWalker.walkable_cells(_cells, _cell, blockers)
	_area = roam_area(_walkable, _home, ROAM_RADIUS)
	for r: Dictionary in _roamers:
		(r.route as Array).clear()
		if not _area.has(_cell_of(r.pos)) and not _area.is_empty():
			r.pos = TownHeroWalker.cell_center(_area[_rng.randi_range(0, _area.size() - 1)], _cell)


## Shows exactly these species (one creature each entry). Unchanged lists
## keep the creatures where they are.
func set_species(species: Array[StringName]) -> void:
	if species == _species and _roamers.size() == species.size():
		return
	_species = species.duplicate()
	_free_models()
	if _scenery == null or _area.is_empty():
		return
	var scale: float = _cell / TownHeroWalker.MISSION_CELL * CREATURE_SCALE
	for i: int in _species.size():
		var model := UnitModel3D.new()
		model.name = "TownCreature_%d" % i
		_scenery.get_dynamic_root().add_child(model)
		model.build(_species[i], scale)
		var pos: Vector2 = TownHeroWalker.cell_center(_area[_rng.randi_range(0, _area.size() - 1)], _cell)
		model.advance(_world(pos), Vector2(_rng.randf_range(-1.0, 1.0), 1.0), 1.0, _scenery.get_z_stretch())
		_roamers.append({
			"model": model, "pos": pos, "route": [] as Array[Vector2],
			"pause": _rng.randf_range(0.0, PAUSE_MAX_S),
		})


## The roaming creatures' models, in species order.
func get_models() -> Array[UnitModel3D]:
	var out: Array[UnitModel3D] = []
	for r: Dictionary in _roamers:
		out.append(r.model)
	return out


## Where each creature stands, in town pixels.
func get_positions_px() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for r: Dictionary in _roamers:
		out.append(r.pos)
	return out


## The cells a creature may wander: walkable cells within `radius` cells
## (each axis) of `home` that connect to the one nearest `home`, so no
## creature gets stuck on a patch cut off by a building.
static func roam_area(walkable: Dictionary[Vector2i, float], home: Vector2i, radius: int) -> Array[Vector2i]:
	var near: Dictionary[Vector2i, bool] = {}
	var start := Vector2i(-1, -1)
	var best: int = 1 << 30
	for c: Vector2i in walkable:
		var d: Vector2i = (c - home).abs()
		if d.x <= radius and d.y <= radius:
			near[c] = true
			if d.x + d.y < best:
				best = d.x + d.y
				start = c
	var out: Array[Vector2i] = []
	if near.is_empty():
		return out
	var seen: Dictionary[Vector2i, bool] = {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		out.append(c)
		for d: Vector2i in TownHeroWalker.NEIGHBOURS:
			var n: Vector2i = c + d
			if near.has(n) and not seen.has(n):
				seen[n] = true
				queue.append(n)
	return out


func _process(delta: float) -> void:
	if _scenery == null:
		return
	var z_stretch: float = _scenery.get_z_stretch()
	for r: Dictionary in _roamers:
		var model: UnitModel3D = r.model
		var route: Array = r.route
		if route.is_empty():
			model.advance(_world(r.pos), Vector2.ZERO, delta, z_stretch)
			r.pause -= delta
			if r.pause <= 0.0:
				_pick_route(r)
			continue
		var target: Vector2 = route[0]
		var pos: Vector2 = r.pos
		var step: Vector2 = pos.move_toward(target, WALK_SPEED_PX * delta) - pos
		r.pos = pos + step
		model.advance(_world(r.pos), step / (_cell / TownHeroWalker.MISSION_CELL * CREATURE_SCALE), delta, z_stretch)
		if (r.pos as Vector2).is_equal_approx(target):
			route.pop_front()
			if route.is_empty():
				r.pause = _rng.randf_range(PAUSE_MIN_S, PAUSE_MAX_S)


func _pick_route(r: Dictionary) -> void:
	r.pause = PAUSE_MIN_S
	if _area.size() < 2:
		return
	var here: Vector2i = _cell_of(r.pos)
	var to: Vector2i = _area[_rng.randi_range(0, _area.size() - 1)]
	var route: Array[Vector2] = TownHeroWalker.find_route(_area_costs(), here, to, _cell)
	(r.route as Array).assign(route)


## The roam area as a step-cost map for TownHeroWalker.find_route.
func _area_costs() -> Dictionary[Vector2i, float]:
	var out: Dictionary[Vector2i, float] = {}
	for c: Vector2i in _area:
		out[c] = _walkable[c]
	return out


func _cell_of(p: Vector2) -> Vector2i:
	return Vector2i((p / _cell).floor())


func _world(p: Vector2) -> Vector3:
	return _scenery.to_world(p, _scenery.ground_height(p))


func _free_models() -> void:
	for r: Dictionary in _roamers:
		var model: UnitModel3D = r.model
		if is_instance_valid(model):
			model.queue_free()
	_roamers.clear()
