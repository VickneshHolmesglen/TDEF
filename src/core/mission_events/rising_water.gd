class_name RisingWater
extends Node

## Map hazard, slice 3 (map-hazards spec 2026-12-25): on maps whose MissionEntry
## names the "rising_water" hazard, one of the rivers swells now and then during
## a wave and floods every cell beside it, lane included. While it stands:
##   - walkers and the hero wade there as they do in the river,
##   - burning walkers are put out,
##   - swimming monsters (MonsterResource.swims) speed up,
##   - chain lightning that strikes a monster in it leaps further.
## Towers and flyers are not touched.
##
## This node only decides when and where, and marks the cells on the Grid;
## Hero, MonsterManager and TowerSystem read Grid.is_wading() / is_flooded().
##
## Mission-scoped: MissionScene creates one. Nothing is saved.
##
## Usage:
## [codeblock]
## var water := RisingWater.new()
## water.monster_manager = monster_manager
## add_child(water)  # wires itself to the EventBus and GGrid
## [/codeblock]

const HAZARD_ID: StringName = &"rising_water"
const WATER_PATH: String = "res://assets/data/mission_events/rising_water.tres"
## Seconds before asking again while no monster is on the map yet.
const RETRY_SECONDS: float = 1.0

enum State { IDLE, WAITING, WARNING, FLOODED }

var monster_manager: MonsterManager = null
## The grid the rivers run on; defaults to the GGrid autoload.
var grid: Grid = null
## The hazard's numbers; defaults to WATER_PATH.
var water: RisingWaterResource = null
## True on maps with this hazard. Set on mission_launched.
var hazard_enabled: bool = false

var _state: State = State.IDLE
var _timer: float = 0.0
## What the rising river covers.
var _cells: Array[Vector2i] = []
## Monsters this flood has already put out (one steam puff each).
var _doused_ids: Dictionary[int, bool] = {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	if water == null:
		water = load(WATER_PATH) as RisingWaterResource
	if grid == null:
		grid = GGrid
	_rng.randomize()
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.wave_started.connect(_on_wave_started)
	GEventBus.wave_completed.connect(_on_wave_completed)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)


func _exit_tree() -> void:
	cancel()  # the grid outlives the mission
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.wave_started.disconnect(_on_wave_started)
	GEventBus.wave_completed.disconnect(_on_wave_completed)
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)


## The map's rivers: water cells grouped by touch (corners count).
## Example: RisingWater.find_rivers(GGrid).size() == 2
static func find_rivers(on_grid: Grid) -> Array[Array]:
	var rivers: Array[Array] = []
	var seen: Dictionary[Vector2i, bool] = {}
	for y: int in on_grid.get_grid_rows():
		for x: int in on_grid.get_grid_cols():
			var source := Vector2i(x, y)
			if seen.has(source) or not on_grid.is_water(source):
				continue
			seen[source] = true
			var river: Array[Vector2i] = [source]
			var next: int = 0
			while next < river.size():
				for cell: Vector2i in _around(river[next]):
					if on_grid.is_water(cell) and not seen.has(cell):
						seen[cell] = true
						river.append(cell)
				next += 1
			rivers.append(river)
	return rivers


## The river and every ground-level cell touching it (corners too): what its
## flood covers.
## Example: RisingWater.cells_to_flood(GGrid, RisingWater.find_rivers(GGrid)[0])
static func cells_to_flood(on_grid: Grid, river: Array) -> Array[Vector2i]:
	var cells: Dictionary[Vector2i, bool] = {}
	for source: Vector2i in river:
		cells[source] = true
		for cell: Vector2i in _around(source):
			if _in_bounds(on_grid, cell) and on_grid.get_height_level(cell) == 0:
				cells[cell] = true
	return cells.keys()


static func _around(cell: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if dx != 0 or dy != 0:
				cells.append(cell + Vector2i(dx, dy))
	return cells


static func _in_bounds(on_grid: Grid, cell: Vector2i) -> bool:
	return Rect2i(0, 0, on_grid.get_grid_cols(), on_grid.get_grid_rows()).has_point(cell)


## Current step of the hazard (IDLE between waves).
func get_state() -> State:
	return _state


## Seeds the pauses and which river rises (tests; a mission seeds randomly).
func set_seed(seed_value: int) -> void:
	_rng.seed = seed_value


## One river starts to swell now; its flood stands after the warning. Returns
## false when the map has no river.
func start() -> bool:
	var rivers: Array[Array] = find_rivers(grid)
	if rivers.is_empty():
		return false
	_cells = cells_to_flood(grid, rivers[_rng.randi_range(0, rivers.size() - 1)])
	_doused_ids.clear()
	_state = State.WARNING
	_timer = water.warning_seconds
	GEventBus.flood_warned.emit(_cells, water.warning_seconds)
	return true


## Ends the hazard until the next wave; standing water withdraws at once.
func cancel() -> void:
	var was_up: bool = _state == State.WARNING or _state == State.FLOODED
	_state = State.IDLE
	if was_up:
		_recede()


## Advances the hazard by `delta` s. Runs from _process; tests call it.
func tick(delta: float) -> void:
	if _state == State.IDLE:
		return
	_timer -= delta
	if _state == State.FLOODED:
		_douse_walkers()
	if _timer > 0.0:
		return
	match _state:
		State.WAITING:
			if monster_manager != null and monster_manager.active_monsters.is_empty():
				_timer = RETRY_SECONDS
			elif not start():
				_state = State.IDLE
		State.WARNING:
			_state = State.FLOODED
			_timer = water.flood_seconds
			grid.set_flooded_cells(_cells)
			GEventBus.flood_risen.emit(water.flood_seconds)
		State.FLOODED:
			_state = State.WAITING
			_timer = _rng.randf_range(water.interval_min, water.interval_max)
			_recede()


func _process(delta: float) -> void:
	tick(delta)


func _recede() -> void:
	var dry: Array[Vector2i] = []
	grid.set_flooded_cells(dry)
	GEventBus.flood_receded.emit()


func _douse_walkers() -> void:
	if monster_manager == null:
		return
	for entity: MonsterEntity in monster_manager.active_monsters:
		if not is_instance_valid(entity) or entity.burrowed or entity.resource.is_flying() \
				or not grid.is_flooded(grid.world_to_cell(entity.path_anchor)):
			continue
		if monster_manager.douse(entity.entity_id) and not _doused_ids.has(entity.entity_id):
			_doused_ids[entity.entity_id] = true
			GEventBus.flood_doused.emit(entity.global_position)


func _on_mission_launched(mission_id: String, _modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	cancel()
	var entry: MissionEntry = GGameDataRegistry.get_mission_entry(mission_id)
	hazard_enabled = entry != null and entry.hazard == HAZARD_ID


func _on_wave_started(wave_number: int, _total_waves: int, _wave_difficulty: float) -> void:
	if hazard_enabled and wave_number >= water.first_wave:
		_state = State.WAITING
		_timer = water.first_delay


func _on_wave_completed(_wave_number: int, _enemies_remaining: int, _was_boss_breached: bool) -> void:
	cancel()


func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	if new_phase != "WAVE_ACTIVE":
		cancel()
