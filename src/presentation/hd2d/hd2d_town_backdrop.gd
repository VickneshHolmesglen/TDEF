class_name Hd2dTownBackdrop
extends SubViewport

## HD-2D Sanctuary town backdrop (ADR-0042, dioramas pass 2026-10-12).
##
## Renders an Hd2dScenery into its own SubViewport (own World3D) so the
## Sanctuary diorama -- a UI Control, not a gameplay scene -- can show it as
## the texture of its Background TextureRect. The town buildings stay the
## diorama's own 2D TownBuildingView buttons on top, untouched: the scenery
## camera frames exactly the diorama's rect, so each building stands on the
## dirt pad laid out for it here.
##
## Layout (town_cells): grass everywhere, a tree-lined blocked border, a dirt
## pad under every building with an L-shaped path to the castle, a flagstone
## plaza at the castle (a GOAL landmark) and a gate road leaving through the
## bottom edge (a SPAWN landmark, so the road runs off-screen).

const PROFILE_PATH: String = "res://assets/data/hd2d/sanctuary_town_scenery.tres"
## Town grid cell in diorama px (smaller than a mission's 64 so paths are
## narrow lanes rather than roads).
const CELL: float = 40.0
## How long the villagers take to lay the next stage of the lanes.
const LAY_S: float = 3.0
const CASTLE_ID: StringName = &"castle"
## No bush or log this close to a street lamp (town px).
const LAMP_CLEARANCE_PX: float = 26.0
const MENAGERIE_ID: StringName = &"menagerie"

var _scenery: Hd2dScenery
## The hero strolling the lanes (2026-12-01).
var _hero_walker: TownHeroWalker
## Habitat creatures wandering near the Menagerie (2026-12-04).
var _creature_roamer: TownCreatureRoamer
## The townsfolk (2026-12-26); the diorama sets how many live here.
var _villagers: TownVillagers
## The time of day (2026-12-28); the diorama sets it.
var _daylight: TownDaylight
## Stage of the lanes on screen, see set_lanes().
var _lanes: float = 1.0
var _laying: Tween = null
var _built_size: Vector2i = Vector2i.ZERO


## (Re)builds for a diorama of `size_px` with these buildings. Cheap to call
## on every resize: it only rebuilds when the pixel size actually changed.
## `hero_blockers`: screen rects the strolling hero keeps clear of
## (TownBuildingView.occupied_rect()); the roaming creatures keep clear of
## them too. `creatures`: the ones roaming near the
## Menagerie (TownCreatureRoamer.habitat_creatures()); none without a Menagerie.
func setup(size_px: Vector2, buildings: Array[SanctuaryBuildingResource],
		hero_blockers: Array[Rect2] = [], creatures: Array[CreatureInstance] = []) -> bool:
	var target := Vector2i(maxi(1, roundi(size_px.x)), maxi(1, roundi(size_px.y)))
	if target == _built_size:
		return false
	var profile: Hd2dSceneryProfile = load(PROFILE_PATH) as Hd2dSceneryProfile
	if profile == null:
		push_warning("[Hd2dTownBackdrop] no profile at %s" % PROFILE_PATH)
		return false
	own_world_3d = true
	transparent_bg = false
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	size = target
	if _scenery == null:
		_scenery = Hd2dScenery.new()
		_scenery.name = "Hd2dScenery"
		add_child(_scenery)
	_scenery.profile = profile
	var cols: int = ceili(target.x / CELL)
	var rows: int = ceili(target.y / CELL)
	_scenery.keep_out = building_keep_out(buildings)
	_scenery.keep_out.append(TownTrophies.AREA)
	var day: TownDayResource = load(TownDayResource.PATH) as TownDayResource
	for spot: Vector2 in day.lamp_spots:
		_scenery.keep_out.append(Rect2(spot, Vector2.ZERO).grow(LAMP_CLEARANCE_PX))
	var cells: Dictionary = town_cells(cols, rows, CELL, buildings)
	_scenery.build(cols, rows, CELL, cells)
	_scenery.set_paving(_lanes)
	_scenery.frame_rect(Rect2(Vector2.ZERO, Vector2(target)))
	# From here on `cells` is only asked where somebody can walk.
	cells = TownHeroWalker.without_props(cells, CELL, _scenery.get_debris_rects())
	if _hero_walker == null:
		_hero_walker = TownHeroWalker.new()
		_hero_walker.name = "TownHeroWalker"
		add_child(_hero_walker)
	_hero_walker.setup(_scenery, cells, CELL, hero_blockers)
	if _creature_roamer == null:
		_creature_roamer = TownCreatureRoamer.new()
		_creature_roamer.name = "TownCreatureRoamer"
		add_child(_creature_roamer)
	var home: Variant = null
	for b: SanctuaryBuildingResource in buildings:
		if b.building_id == MENAGERIE_ID:
			home = b.position
	if home == null:
		_creature_roamer.setup(_scenery, cells, CELL, hero_blockers, Vector2.ZERO, [])
	else:
		_creature_roamer.setup(_scenery, cells, CELL, hero_blockers, home, creatures)
	if _villagers == null:
		_villagers = TownVillagers.new()
		_villagers.name = "TownVillagers"
		add_child(_villagers)
	var doors: Array[Vector2] = []
	for b: SanctuaryBuildingResource in buildings:
		doors.append(b.position)
	_villagers.setup(_scenery, cells, CELL, hero_blockers, doors, _hero_walker)
	if _daylight == null:
		_daylight = TownDaylight.new()
		_daylight.name = "TownDaylight"
		add_child(_daylight)
	_daylight.setup(_scenery, day, doors)
	_built_size = target
	return true


func _process(_delta: float) -> void:
	if _daylight == null:
		return
	var folk: Array[UnitModel3D] = _villagers.get_models()
	folk.append_array(_creature_roamer.get_models())
	if _hero_walker.get_model() != null:
		folk.append(_hero_walker.get_model())
	_daylight.light_folk(folk)


## Brings the lanes to `stage` (1 rough track .. 5 dressed stone). With `animate` the new
## stones are laid one by one; under Reduce Motion they are simply there.
func set_lanes(stage: int, animate: bool) -> void:
	if _laying != null:
		_laying.kill()
	if not animate or ReduceMotion.enabled():
		_lay_lanes(stage)
		return
	_laying = create_tween()
	_laying.tween_method(_lay_lanes, _lanes, float(stage), LAY_S)


## The lanes' stage; between two whole numbers while stones are being laid.
func get_lanes() -> float:
	return _lanes


func _lay_lanes(stage: float) -> void:
	_lanes = stage
	if _scenery != null:
		_scenery.set_paving(stage)


func get_scenery() -> Hd2dScenery:
	return _scenery


## The hero strolling the town, or null before the first setup().
func get_hero_walker() -> TownHeroWalker:
	return _hero_walker


## The creatures roaming near the Menagerie, or null before the first setup().
func get_creature_roamer() -> TownCreatureRoamer:
	return _creature_roamer


## The townsfolk, or null before the first setup().
func get_villagers() -> TownVillagers:
	return _villagers


## The time of day, or null before the first setup().
func get_daylight() -> TownDaylight:
	return _daylight


## Pure layout: Vector2i -> Grid.CellType for a cols x rows town.
static func town_cells(cols: int, rows: int, cell: float, buildings: Array[SanctuaryBuildingResource]) -> Dictionary:
	var cells: Dictionary = {}
	for y in rows:
		for x in cols:
			var border: bool = x == 0 or y == 0 or x == cols - 1 or y == rows - 1
			cells[Vector2i(x, y)] = Grid.CellType.BLOCKED if border else Grid.CellType.PLACEABLE
	var castle: Vector2i = Vector2i(cols / 2, rows / 3)
	for b: SanctuaryBuildingResource in buildings:
		if b.building_id == CASTLE_ID:
			castle = _base_cell(b, cell, cols, rows)
	# Dirt pad under each building and an L-shaped path to the castle.
	for b: SanctuaryBuildingResource in buildings:
		var base: Vector2i = _base_cell(b, cell, cols, rows)
		var half_w: int = maxi(1, floori(b.footprint.x * 0.5 / cell))
		for dx in range(-half_w, half_w + 1):
			_set_path(cells, Vector2i(clampi(base.x + dx, 1, cols - 2), base.y))
		_path_l(cells, base, castle)
	# Gate road: straight down from the castle's column out of the bottom edge.
	var gate := Vector2i(castle.x, rows - 1)
	_path_l(cells, Vector2i(castle.x, rows - 2), castle)
	cells[gate] = Grid.CellType.SPAWN
	cells[castle] = Grid.CellType.GOAL
	return cells


## Each building's art rect (footprint rising from its bottom-centre
## `position`), grown by a cell so debris also clears the edges and the name
## label under it. Fed to Hd2dScenery.keep_out.
static func building_keep_out(buildings: Array[SanctuaryBuildingResource]) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for b: SanctuaryBuildingResource in buildings:
		var r := Rect2(b.position - Vector2(b.footprint.x * 0.5, b.footprint.y), b.footprint)
		rects.append(r.grow(CELL))
	return rects


static func _base_cell(b: SanctuaryBuildingResource, cell: float, cols: int, rows: int) -> Vector2i:
	# `position` is the footprint's bottom centre; the pad sits just above it.
	var p: Vector2 = b.position - Vector2(0.0, cell * 0.4)
	return Vector2i(clampi(floori(p.x / cell), 1, cols - 2), clampi(floori(p.y / cell), 1, rows - 2))


static func _set_path(cells: Dictionary, c: Vector2i) -> void:
	var t: int = cells.get(c, Grid.CellType.PLACEABLE)
	if t != Grid.CellType.SPAWN and t != Grid.CellType.GOAL:
		cells[c] = Grid.CellType.PATH


## Horizontal leg along `from`'s row, then vertical leg along `to`'s column.
static func _path_l(cells: Dictionary, from: Vector2i, to: Vector2i) -> void:
	var x: int = from.x
	var step_x: int = signi(to.x - from.x)
	while x != to.x:
		_set_path(cells, Vector2i(x, from.y))
		x += step_x
	var y: int = from.y
	var step_y: int = signi(to.y - from.y)
	while y != to.y:
		_set_path(cells, Vector2i(to.x, y))
		y += step_y
