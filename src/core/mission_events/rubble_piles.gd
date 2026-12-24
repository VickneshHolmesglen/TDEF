class_name RubblePiles
extends Node

## Destructible scenery (rubble-piles spec 2026-12-25): on some maps the best
## building spots beside the lane start under rubble. The hero hammers a pile
## away during a wave (HeroRepair), or a bomb blows it up. Cleared, the cell is
## an old foundation: towers cost less there (TowerSystem.terrain_cost).
##
## The piles are chosen from the layout alone, so a retry of the same map finds
## them in the same place. Grid holds which cells are blocked and which are
## foundations; this class holds how far the hero got.
##
## Mission-scoped: MissionScene creates one in _ready(). Nothing is saved.
##
## Usage:
## [codeblock]
## var piles := RubblePiles.new()
## add_child(piles)
## piles.strike(piles.nearest(hero.global_position))  # one hammer blow
## [/codeblock]

const RUBBLE_PATH: String = "res://assets/data/mission_events/rubble.tres"
## "No pile" in every cell this class returns or emits.
const NO_CELL: Vector2i = Vector2i(-1, -1)
const SIDES: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

## The piles' numbers; defaults to RUBBLE_PATH.
var rubble: RubbleResource = null
## The grid the piles lie on; defaults to the GGrid autoload.
var grid: Grid = null

## Standing pile -> blows left.
var _blows_left: Dictionary[Vector2i, int] = {}


func _ready() -> void:
	if rubble == null:
		rubble = load(RUBBLE_PATH) as RubbleResource
	if grid == null:
		grid = GGrid
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.hero_bomb_exploded.connect(_on_hero_bomb_exploded)


func _exit_tree() -> void:
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.hero_bomb_exploded.disconnect(_on_hero_bomb_exploded)


## Up to `count` flat, free build cells right beside the lane, those with the
## most lane in reach first, kept apart and clear of gates and portals. The
## same layout always gives the same cells. Fewer when the map has no room.
## Example: RubblePiles.pick_cells(GGrid, 3, load(RubblePiles.RUBBLE_PATH))
static func pick_cells(on_grid: Grid, count: int, numbers: RubbleResource) -> Array[Vector2i]:
	var lane: Array[Vector2i] = []
	var candidates: Array[Vector2i] = []
	for row: int in on_grid.get_grid_rows():
		for col: int in on_grid.get_grid_cols():
			var cell := Vector2i(col, row)
			if on_grid.get_cell_type(cell) == Grid.CellType.PATH:
				lane.append(cell)
			elif on_grid.is_placeable(cell) and on_grid.get_height_level(cell) == 0 \
					and SIDES.any(func(side: Vector2i) -> bool:
						return on_grid.get_cell_type(cell + side) == Grid.CellType.PATH):
				candidates.append(cell)
	var ends: Array[Vector2i] = on_grid.get_spawn_cells()
	ends.append_array(on_grid.get_goal_cells())
	var worth: Dictionary[Vector2i, int] = {}
	for cell: Vector2i in candidates:
		if _is_clear_of(ends, cell, numbers.gate_margin_cells):
			worth[cell] = lane.filter(func(other: Vector2i) -> bool:
				return Vector2(other).distance_to(cell) <= numbers.lane_reach_cells).size()
	var ranked: Array[Vector2i] = []
	ranked.assign(worth.keys())
	ranked.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return worth[a] > worth[b] if worth[a] != worth[b] else a < b)
	var picked: Array[Vector2i] = []
	# Small maps don't have room for every pile at full spacing: the rest squeeze in.
	for spacing: float in [numbers.spacing_cells, numbers.tight_spacing_cells]:
		for cell: Vector2i in ranked:
			if picked.size() < count and _is_clear_of(picked, cell, spacing):
				picked.append(cell)
	return picked


static func _is_clear_of(cells: Array[Vector2i], cell: Vector2i, spacing: float) -> bool:
	return cells.all(func(other: Vector2i) -> bool: return Vector2(other).distance_to(cell) >= spacing)


## Lays `count` piles for a new mission, replacing the last ones (0 = none).
## Example: piles.place(3)
func place(count: int) -> void:
	_blows_left.clear()
	grid.set_rubble_cells([])
	var cells: Array[Vector2i] = pick_cells(grid, count, rubble)
	for cell: Vector2i in cells:
		_blows_left[cell] = rubble.blows
	grid.set_rubble_cells(cells)
	GEventBus.rubble_placed.emit(cells)


## Cells of the piles still standing.
func get_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	cells.assign(_blows_left.keys())
	return cells


## The standing pile nearest to `source` that the hero can reach from there, or NO_CELL.
## Example: piles.nearest(hero.global_position)
func nearest(source: Vector2) -> Vector2i:
	var best: Vector2i = NO_CELL
	for cell: Vector2i in _blows_left:
		if is_in_reach(cell, source) and (best == NO_CELL or source.distance_squared_to(grid.cell_to_world(cell))
				< source.distance_squared_to(grid.cell_to_world(best))):
			best = cell
	return best


## True while a pile stands on `cell` and the hero can reach it from `source`.
func is_in_reach(cell: Vector2i, source: Vector2) -> bool:
	return _blows_left.has(cell) \
			and source.distance_to(grid.cell_to_world(cell)) <= rubble.reach_cells * grid.get_cell_size()


## World centre of `cell`.
func get_center(cell: Vector2i) -> Vector2:
	return grid.cell_to_world(cell)


## One hammer blow on the pile at `cell`; the last one clears it. Returns true
## when it is gone.
func strike(cell: Vector2i) -> bool:
	if not _blows_left.has(cell):
		return false
	_blows_left[cell] -= 1
	if _blows_left[cell] <= 0:
		_clear(cell)
		return true
	GEventBus.rubble_struck.emit(cell, _blows_left[cell], rubble.blows)
	return false


func _clear(cell: Vector2i) -> void:
	_blows_left.erase(cell)
	grid.uncover_foundation(cell)
	GEventBus.rubble_cleared.emit(cell)


func _on_mission_launched(mission_id: String, _modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	var entry: MissionEntry = GGameDataRegistry.get_mission_entry(mission_id)
	place(entry.rubble_piles if entry != null else 0)


## A bomb clears every pile whose centre is in the blast.
func _on_hero_bomb_exploded(at: Vector2, radius: float, _hits: int) -> void:
	for cell: Vector2i in _blows_left.keys():
		if grid.cell_to_world(cell).distance_to(at) <= radius:
			_clear(cell)
