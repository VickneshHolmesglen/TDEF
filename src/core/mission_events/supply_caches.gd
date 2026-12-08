class_name SupplyCaches
extends Node

## Mission events, slice 1 (2026-12-08): supply caches. From wave FIRST_WAVE
## on, each wave start may drop a crate on an open build cell a short walk
## from the hero. Walking over it before it expires pays gold (through
## resources_changed, the single gold write path, ADR-0018) and heals the
## hero. Caches are a reason to move the hero off its post mid-wave: the
## crate lands MIN..MAX_DISTANCE_CELLS away, never at its feet.
##
## Drop rule: DROP_CHANCE per eligible wave; after PITY_MISSES misses in a row
## the next eligible wave always drops. Only one cache is out at a time.
##
## Mission-scoped: MissionScene creates one in _ready() and injects the hero
## callables. Nothing is saved: caches are mission-runtime state, cleared on
## mission_launched and at mission end.
##
## Usage:
## [codeblock]
## var caches := SupplyCaches.new()
## caches.hero_position_source = func() -> Vector2: return hero.global_position
## caches.hero_heal_sink = func(amount: int) -> void: hero.apply_heal(amount)
## caches.hero_max_hp_source = hero.get_max_hp
## caches.hero_current_hp_source = hero.get_current_hp
## add_child(caches)
## [/codeblock]

const GROUP_NAME: StringName = &"supply_caches"
const GOLD_SOURCE: StringName = &"supply_cache"
const END_PHASES: Array[String] = ["MISSION_COMPLETE", "DEFEAT", "SANCTUARY"]
## First wave whose start can drop a cache (wave 1 is for setting up).
const FIRST_WAVE: int = 2
const DROP_CHANCE: float = 0.4
## Misses in a row after which the next eligible wave always drops.
const PITY_MISSES: int = 2
## Seconds a cache waits before it vanishes.
const LIFETIME: float = 20.0
## Hero-to-crate distance (in cells) that opens it.
const PICKUP_RADIUS_CELLS: float = 0.7
## The crate lands this far from the hero (in cells), when such a cell exists.
const MIN_DISTANCE_CELLS: float = 3.0
const MAX_DISTANCE_CELLS: float = 7.0
## Gold = GOLD_BASE + GOLD_PER_WAVE x wave number (wave 5 -> 20 gold).
const GOLD_BASE: int = 10
const GOLD_PER_WAVE: int = 2
## Share of the hero's max HP restored on opening.
const HEAL_FRACTION: float = 0.2

## Returns the hero's world position. Unset: caches can drop but never open.
var hero_position_source: Callable
## Called with the HP to restore when a cache opens (Hero.apply_heal).
var hero_heal_sink: Callable
## Returns the hero's max HP (heal size).
var hero_max_hp_source: Callable
## Returns the hero's current HP; when set, the heal is capped at the HP
## missing so the toast never claims HP the hero couldn't take.
var hero_current_hp_source: Callable
## False on maps whose MissionEntry turns mission events off (the_gap):
## roll_drop never drops. Set on mission_launched.
var events_enabled: bool = true
## The grid caches land on; defaults to the GGrid autoload.
var grid: Grid = null

## cache_id -> {"position": Vector2, "time_left": float, "wave": int}
var _caches: Dictionary[int, Dictionary] = {}
var _next_id: int = 1
var _misses: int = 0
var _rng := RandomNumberGenerator.new()


## The mission's SupplyCaches, or null outside a mission.
static func find(tree: SceneTree) -> SupplyCaches:
	return tree.get_first_node_in_group(GROUP_NAME) as SupplyCaches if tree != null else null


## Gold a cache dropped in `wave_number` pays.
## Example: SupplyCaches.gold_for_wave(5) == 20
static func gold_for_wave(wave_number: int) -> int:
	return GOLD_BASE + GOLD_PER_WAVE * maxi(wave_number, 0)


func _ready() -> void:
	add_to_group(GROUP_NAME)
	_rng.randomize()
	if grid == null:
		grid = GGrid
	GEventBus.mission_launched.connect(_on_mission_launched)
	GEventBus.wave_started.connect(_on_wave_started)
	GEventBus.mission_phase_changed.connect(_on_mission_phase_changed)


func _exit_tree() -> void:
	GEventBus.mission_launched.disconnect(_on_mission_launched)
	GEventBus.wave_started.disconnect(_on_wave_started)
	GEventBus.mission_phase_changed.disconnect(_on_mission_phase_changed)


## Seeds the drop roll and cell pick (tests; a mission seeds randomly).
func set_seed(seed_value: int) -> void:
	_rng.seed = seed_value


## Removes every cache (each emits supply_cache_expired) and the pity count.
func reset() -> void:
	clear_caches()
	_misses = 0


## Removes every cache still out; each emits supply_cache_expired.
func clear_caches() -> void:
	for cache_id: int in _caches.keys():
		_caches.erase(cache_id)
		GEventBus.supply_cache_expired.emit(cache_id)


## Rolls the drop for the start of `wave_number`. Returns the new cache's id,
## or -1 when nothing dropped (events off on this map, too early, one already
## out, a missed roll, or no open cell).
func roll_drop(wave_number: int) -> int:
	if not events_enabled or wave_number < FIRST_WAVE or not _caches.is_empty():
		return -1
	if _misses < PITY_MISSES and _rng.randf() >= DROP_CHANCE:
		_misses += 1
		return -1
	var cell: Vector2i = pick_cell()
	if cell == Vector2i(-1, -1):
		return -1
	_misses = 0
	return drop_at(cell, wave_number)


## Drops a cache on `cell` for wave `wave_number`. Returns its id.
func drop_at(cell: Vector2i, wave_number: int) -> int:
	var cache_id: int = _next_id
	_next_id += 1
	var position: Vector2 = grid.cell_to_world(cell)
	_caches[cache_id] = {"position": position, "time_left": LIFETIME, "wave": wave_number}
	GEventBus.supply_cache_dropped.emit(cache_id, position, LIFETIME)
	return cache_id


## A random open build cell MIN..MAX_DISTANCE_CELLS from the hero: flat, dry
## and free of towers (the hero walks over towers, so a tower built there
## later doesn't lock the crate away). Falls back to any open cell at least MIN away, then to
## any open cell. Vector2i(-1, -1) when the map has none.
func pick_cell() -> Vector2i:
	var cell_size: float = grid.get_cell_size()
	var hero_pos: Vector2 = _hero_position()
	var in_band: Array[Vector2i] = []
	var far: Array[Vector2i] = []
	var any: Array[Vector2i] = []
	for row: int in range(grid.get_grid_rows()):
		for col: int in range(grid.get_grid_cols()):
			var cell := Vector2i(col, row)
			if not _is_open(cell):
				continue
			any.append(cell)
			var cells_away: float = grid.cell_to_world(cell).distance_to(hero_pos) / cell_size
			if cells_away >= MIN_DISTANCE_CELLS:
				far.append(cell)
				if cells_away <= MAX_DISTANCE_CELLS:
					in_band.append(cell)
	for pool: Array[Vector2i] in [in_band, far, any]:
		if not pool.is_empty():
			return pool[_rng.randi_range(0, pool.size() - 1)]
	return Vector2i(-1, -1)


## Ids of the caches still out.
func get_active_ids() -> Array[int]:
	var ids: Array[int] = []
	ids.assign(_caches.keys())
	return ids


## World position of cache `cache_id` (Vector2.ZERO when it isn't out).
func get_cache_position(cache_id: int) -> Vector2:
	return _caches[cache_id]["position"] if _caches.has(cache_id) else Vector2.ZERO


## Seconds cache `cache_id` has left (0 when it isn't out).
func get_time_left(cache_id: int) -> float:
	return _caches[cache_id]["time_left"] if _caches.has(cache_id) else 0.0


## Advances every cache by `delta` s: opens the ones the hero stands on and
## removes the expired ones. Runs from _process; tests call it directly.
func tick(delta: float) -> void:
	if _caches.is_empty():
		return
	var hero_pos: Vector2 = _hero_position()
	var reach: float = PICKUP_RADIUS_CELLS * grid.get_cell_size()
	for cache_id: int in _caches.keys():
		var cache: Dictionary = _caches[cache_id]
		if hero_position_source.is_valid() and hero_pos.distance_to(cache["position"]) <= reach:
			_open(cache_id)
			continue
		cache["time_left"] = float(cache["time_left"]) - delta
		if cache["time_left"] <= 0.0:
			_caches.erase(cache_id)
			GEventBus.supply_cache_expired.emit(cache_id)


func _process(delta: float) -> void:
	tick(delta)


func _open(cache_id: int) -> void:
	var cache: Dictionary = _caches[cache_id]
	_caches.erase(cache_id)
	var gold: int = gold_for_wave(int(cache["wave"]))
	var heal: int = 0
	if hero_max_hp_source.is_valid():
		var max_hp: float = float(hero_max_hp_source.call())
		heal = roundi(max_hp * HEAL_FRACTION)
		if hero_current_hp_source.is_valid():
			heal = mini(heal, maxi(roundi(max_hp - float(hero_current_hp_source.call())), 0))
	GEventBus.resources_changed.emit(gold, GOLD_SOURCE)
	if heal > 0 and hero_heal_sink.is_valid():
		hero_heal_sink.call(heal)
	GEventBus.supply_cache_collected.emit(cache_id, cache["position"], gold, heal)


func _is_open(cell: Vector2i) -> bool:
	return grid.is_placeable(cell) \
		and grid.get_height_level(cell) == 0 \
		and not grid.is_water(cell)


func _hero_position() -> Vector2:
	return hero_position_source.call() if hero_position_source.is_valid() else Vector2.ZERO


func _on_mission_launched(mission_id: String, _modifiers: PackedStringArray, _difficulty_tier: int) -> void:
	reset()
	events_enabled = MissionEntry.events_enabled_for(GGameDataRegistry.get_mission_entry(mission_id))


func _on_wave_started(wave_number: int, _total_waves: int, _wave_difficulty: float) -> void:
	roll_drop(wave_number)


func _on_mission_phase_changed(_previous_phase: String, new_phase: String, _timestamp: float) -> void:
	if new_phase in END_PHASES:
		clear_caches()
